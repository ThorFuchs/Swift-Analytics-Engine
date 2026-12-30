import Calculation

/// A separate allowlist keeps exhaustive switches and all existing v1 grants unchanged.
public enum OperatingTool: String, Sendable, CaseIterable {
    case workingCapital
    case cashFlow
    case collectionTarget
    case assortment
    case rateMix
    case profit
}

public struct OperatingPolicy: Sendable {
    public let allowed: Set<OperatingTool>
    public let old, new: OperatingPeriod
    public let currency: String
    public let access: ToolPolicy

    public init(allowed: Set<OperatingTool>, old: OperatingPeriod, new: OperatingPeriod,
                currency: String, access: ToolPolicy) {
        self.allowed = allowed
        self.old = old
        self.new = new
        self.currency = currency
        self.access = access
    }
}

public struct OperatingToolRequest: Sendable {
    private let study: OperatingStudy

    public init(_ study: OperatingStudy) { self.study = study }

    public func requirements() throws(ToolFailure) -> OperatingPlan {
        try ToolFailure.checking(.preflight) { try study.requirements() }
    }

    public func authorize(_ policy: OperatingPolicy) throws(ToolFailure) -> PreparedOperatingTool {
        let plan = try requirements()
        guard let tool = OperatingTool(rawValue: plan.tool), policy.allowed.contains(tool) else {
            throw ToolFailure(stage: .authorization, code: "toolDenied")
        }
        guard plan.old == policy.old, plan.new == policy.new, study.currency == policy.currency else {
            throw ToolFailure(stage: .authorization, code: "basisDenied")
        }
        try policy.access.checkReads(plan.analysis)
        guard plan.editable.allSatisfy(policy.access.editable.contains) else {
            throw ToolFailure(stage: .authorization, code: "overrideDenied")
        }
        return PreparedOperatingTool(plan, study)
    }
}

public struct PreparedOperatingTool: Sendable {
    public let plan: OperatingPlan
    private let study: OperatingStudy

    fileprivate init(_ plan: OperatingPlan, _ study: OperatingStudy) {
        self.plan = plan
        self.study = study
    }

    public func evaluate(_ snapshot: CalculationSnapshot) throws(ToolFailure) -> OperatingReport {
        try ToolFailure.checking(.evaluation) { try study.evaluate(snapshot) }
    }
}
