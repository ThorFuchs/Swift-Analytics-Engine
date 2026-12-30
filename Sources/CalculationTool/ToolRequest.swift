import Calculation

public enum ToolName: String, Sendable, CaseIterable, Encodable {
    case comparison, bridge, scenarios, target, periods, investment, statistics, root
}

/// An error is safe to encode without echoing untrusted arguments or snapshot data.
public struct ToolFailure: Error, Sendable, Encodable, Equatable {
    public enum Stage: String, Sendable, Encodable {
        case decode, preflight, authorization, evaluation
    }

    public let version = 1
    public let ok = false
    public let stage: Stage
    public let code: String

    static func checking<T>(_ stage: Stage, _ body: () throws -> T) throws(ToolFailure) -> T {
        do { return try body() }
        catch let failure as ToolFailure { throw failure }
        catch let error as CalculationError { throw Self(stage: stage, code: error.rawValue) }
        catch let error as AnalysisError { throw Self(stage: stage, code: error.rawValue) }
        catch let error as RequestError { throw Self(stage: stage, code: CalculationError(error).rawValue) }
        catch { throw Self(stage: stage, code: "invalidRequest") }
    }
}

/// Host policy is never read from tool arguments. A column grant and a row
/// grant are distinct capabilities, both pinned to the exact revision.
public struct ToolPolicy: Sendable {
    public let tools: Set<ToolName>
    public let readable: Set<InputReference>
    public let editable: Set<InputReference>
    public let maxCells: Int
    public let maxOperations: Int

    public init(tools: Set<ToolName>, readable: Set<InputReference>, editable: Set<InputReference> = [],
                maxCells: Int = 128, maxOperations: Int = 50_000) {
        self.tools = tools
        self.readable = readable
        self.editable = editable
        self.maxCells = maxCells
        self.maxOperations = maxOperations
    }
}

extension ToolPolicy {
    func checkReads(_ plan: AnalysisPlan) throws(ToolFailure) {
        guard plan.maxCells <= maxCells, plan.maxOperations <= maxOperations else {
            throw ToolFailure(stage: .authorization, code: "workLimit")
        }
        guard plan.references.allSatisfy(readable.contains) else {
            throw ToolFailure(stage: .authorization, code: "inputDenied")
        }
    }
}

public enum ToolRequest: Sendable {
    case comparison(BusinessComparison)
    case bridge(RevenueBridge)
    case scenarios(Scenarios)
    case target(LinearTarget)
    case periods(PeriodSeries)
    case investment(Investment)
    case statistics(Statistics)
    case root(RootProblem, SearchPolicy)

    public var name: ToolName {
        switch self {
        case .comparison: .comparison
        case .bridge: .bridge
        case .scenarios: .scenarios
        case .target: .target
        case .periods: .periods
        case .investment: .investment
        case .statistics: .statistics
        case .root: .root
        }
    }

    /// Data-free validation. Ordered references retain repeated reads.
    public func requirements() throws(ToolFailure) -> AnalysisPlan {
        try ToolFailure.checking(.preflight) {
            switch self {
            case .comparison(let x): try x.requirements()
            case .bridge(let x): try x.requirements()
            case .scenarios(let x): try x.requirements()
            case .target(let x): try x.requirements()
            case .periods(let x): try x.requirements()
            case .investment(let x): try x.requirements()
            case .statistics(let x): try x.requirements()
            case .root(let x, let policy): try x.requirements(policy)
            }
        }
    }

    public func authorize(_ policy: ToolPolicy) throws(ToolFailure) -> PreparedTool {
        guard policy.tools.contains(name) else { throw ToolFailure(stage: .authorization, code: "toolDenied") }
        let plan = try requirements()
        try policy.checkReads(plan)
        let overrides: Set<InputReference>
        switch self {
        case .scenarios(let x): overrides = x.editable
        case .investment(let x) where !x.scenarios.isEmpty: overrides = [x.rate]
        default: overrides = []
        }
        guard overrides.isSubset(of: policy.editable) else {
            throw ToolFailure(stage: .authorization, code: "overrideDenied")
        }
        return PreparedTool(request: self, plan: plan, overrides: overrides)
    }
}

/// Only authorization can construct this value. Evaluation uses the same
/// immutable request. There is no second payload to substitute after approval.
public struct PreparedTool: Sendable, Encodable {
    public let version = 1
    public let tool: ToolName
    public let plan: AnalysisPlan
    public let overrideCoordinates: [String]
    private let request: ToolRequest

    private enum CodingKeys: CodingKey { case version, tool, plan, overrideCoordinates }

    fileprivate init(request: ToolRequest, plan: AnalysisPlan, overrides: Set<InputReference>) {
        self.request = request
        self.tool = request.name
        self.plan = plan
        self.overrideCoordinates = zip(plan.references, plan.coordinates).compactMap {
            overrides.contains($0) ? $1 : nil
        }
    }

    public func evaluate(_ snapshot: CalculationSnapshot) throws(ToolFailure) -> ToolReport {
        try ToolFailure.checking(.evaluation) {
            func report(_ analysis: AnalysisReport, _ estimates: [Estimate] = [],
                        _ coverage: IRRCoverage? = nil) -> ToolReport {
                ToolReport(tool: tool, analysis: analysis, estimates: estimates, irrCoverage: coverage)
            }
            func numerical(_ value: NumericalReport) -> ToolReport {
                report(value.analysis, value.estimates)
            }
            switch request {
            case .comparison(let x): return try report(x.evaluate(snapshot))
            case .bridge(let x): return try report(x.evaluate(snapshot))
            case .scenarios(let x): return try report(x.evaluate(snapshot))
            case .target(let x): return try report(x.evaluate(snapshot))
            case .periods(let x): return try numerical(x.evaluate(snapshot))
            case .statistics(let x): return try numerical(x.evaluate(snapshot))
            case .root(let x, let policy): return try numerical(x.evaluate(snapshot, policy: policy))
            case .investment(let x):
                let result = try x.evaluate(snapshot)
                return report(result.analysis, result.irr, result.coverage)
            }
        }
    }
}

/// Success means the request ran. Inspect undefined metrics, search
/// termination and IRR coverage before quoting any individual result.
public struct ToolReport: Sendable, Encodable {
    public let version = 1
    public let ok = true
    public let tool: ToolName
    public let analysis: AnalysisReport
    public let estimates: [Estimate]
    public let irrCoverage: IRRCoverage?

    public func affected(by coordinate: String) -> [String] {
        analysis.affected(by: coordinate) + estimates.filter { $0.inputs.contains(coordinate) }.map(\.id)
    }
}
