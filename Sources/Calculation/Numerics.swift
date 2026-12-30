public struct SearchPolicy: Sendable {
    public let scale: Int
    public let tolerancePlaces: Int
    public let iterations: Int

    public init(scale: Int = 8, tolerancePlaces: Int = 10, iterations: Int = 96) {
        self.scale = scale
        self.tolerancePlaces = tolerancePlaces
        self.iterations = iterations
    }

    func validate() throws {
        guard (0...12).contains(scale), (1...12).contains(tolerancePlaces),
              (1...96).contains(iterations) else { throw AnalysisError.workLimit }
    }
}

public enum SearchEnd: String, Sendable, Encodable {
    case exactRoot, certified, noSignChange, iterationLimit, resolutionLimit, indeterminate
}

public enum EstimatePrecision: String, Sendable, Encodable {
    case exact, rounded, approximate
}

public struct Estimate: Sendable, Encodable {
    public let id, method, unit: String
    public let value: String?
    public let precision: EstimatePrecision?
    public let termination: SearchEnd
    public let scale: Int
    public let tolerance: String
    public let lower, upper: String
    public let residual: String?
    public let residualAt: String?
    public let iterations, evaluations, operations, cells: Int
    public let inputs: [String]
}

public struct NumericalReport: Sendable, Encodable {
    public let analysis: AnalysisReport
    public let estimates: [Estimate]
}

public struct RateBracket: Sendable {
    public let lower, upper: String
    public init(_ lower: String, _ upper: String) {
        self.lower = lower
        self.upper = upper
    }

    func validate() throws {
        let a = try ExactScalar(lower), b = try ExactScalar(upper)
        let width = try b.adding(a, subtract: true)
        let factor = try ExactScalar("1").adding(a)
        guard !width.isNegative, !width.isZero, !factor.isNegative, !factor.isZero else {
            throw AnalysisError.domain
        }
    }
}

public enum RootProblem: Sendable {
    case radical(InputReference, degree: Int)
    case periodicIRR(InputReference, currency: String, bracket: RateBracket)

    public func requirements(_ policy: SearchPolicy = .init()) throws -> AnalysisPlan {
        try policy.validate()
        let input: InputReference, cells: Int
        var notes = ["iterations": String(policy.iterations), "absoluteTolerance": "1e-\(policy.tolerancePlaces)"]
        switch self {
        case .radical(let ref, let degree):
            guard ref.row != nil, (1...12).contains(degree) else { throw AnalysisError.invalidPlan }
            input = ref
            cells = 1
            notes["degree"] = String(degree)
        case .periodicIRR(let ref, let unit, let bracket):
            try bracket.validate()
            guard ref.row == nil, (1...128).contains(unit.utf8.prefix(129).count) else { throw AnalysisError.invalidPlan }
            input = ref
            cells = 12
            notes["currency"] = unit
            notes["bracket"] = bracket.lower + "..." + bracket.upper
        }
        return try AnalysisPlan("bisection.v1", [input], [cells == 1 ? "integerPower" : "periodicNPV", "bisect"],
                                notes, cells: cells, work: 6000, scale: policy.scale)
    }

    public func evaluate(_ snapshot: CalculationSnapshot, policy: SearchPolicy = .init()) throws -> NumericalReport {
        let run = try AnalysisRun(requirements(policy))
        let estimate: Estimate
        switch self {
        case .radical(let ref, let degree):
            let target = try run.read(snapshot, ref, unit: "1")[0]
            estimate = try run.root("root", target, degree, policy, unit: "1")
        case .periodicIRR(let ref, let currency, let bracket):
            let ids = try snapshot.selection(ref).rows.map(\.id)
            guard (2...12).contains(ids.count), ids == ids.indices.map({ "t\($0)" }) else {
                throw CalculationError.cashPeriods
            }
            let flows = try run.read(snapshot, ref, unit: currency)
            estimate = try run.irr("irr", flows, bracket, policy)
        }
        return NumericalReport(analysis: run.report, estimates: [estimate])
    }
}

extension AnalysisRun {
    func root(_ id: String, _ target: Amount, _ degree: Int, _ policy: SearchPolicy,
              unit: String, factor: String = "1", offset: String = "0") throws -> Estimate {
        guard !target.number.isNegative, (1...12).contains(degree) else { throw AnalysisError.domain }
        let ceiling = try target.number.latticeIndex(up: true)
        _ = try charge()
        let upper = try ceiling.isZero ? number("1") : Amount(run: self, number: ceiling)
        return try bisect(id, [target], number("0"), upper, policy, unit, factor, offset) { x in
            var power = x
            for _ in 1..<degree { power = try power * x }
            return try power - target
        }
    }

    func irr(_ id: String, _ flows: [Amount], _ bracket: RateBracket, _ policy: SearchPolicy) throws -> Estimate {
        try bisect(id, flows, number(bracket.lower), number(bracket.upper), policy, "1", "1", "0") { x in
            let factor = try self.number("1") + x
            var result = try self.number("0")
            for flow in flows.reversed() { result = try flow + result / factor }
            return result
        }
    }

    // Closed internal call sites supply the residual and affine display map.
    private func bisect(_ id: String, _ sources: [Amount], _ lower: Amount, _ upper: Amount,
                        _ policy: SearchPolicy, _ unit: String, _ factor: String, _ offset: String,
                        residual: (Amount) throws -> Amount) throws -> Estimate {
        try policy.validate()
        let start = steps
        let dependencies = lower.including(sources)
        let tolerance = "0." + String(repeating: "0", count: policy.tolerancePlaces - 1) + "1"
        let epsilon = try number(tolerance), multiplier = try number(factor), shift = try number(offset)
        func transform(_ x: Amount) throws -> Amount { try x * multiplier + shift }
        var lo = lower, hi = upper
        var iterations = 0, evaluations = 0
        func sample(_ x: Amount) throws -> Amount {
            evaluations += 1
            return try residual(x)
        }
        func finish(_ end: SearchEnd, _ at: Amount? = nil, _ error: Amount? = nil) throws -> Estimate {
            let success = end == .exactRoot || end == .certified
            let left = try transform(end == .exactRoot ? at ?? lo : lo)
            let right = try transform(end == .exactRoot ? at ?? hi : hi)
            let bounds = multiplier.number.isNegative ? (right, left) : (left, right)
            let display = try success ? left.number.display(scale: policy.scale) : nil
            let precision: EstimatePrecision? = end == .certified ? .approximate :
                (display.map { $0.1 == .exact ? .exact : .rounded })
            var seen = Set<String>()
            return try Estimate(id: id, method: "bisection.v1", unit: unit, value: display?.0,
                                precision: precision, termination: end, scale: policy.scale, tolerance: tolerance,
                                lower: bounds.0.number.display(scale: nil).0, upper: bounds.1.number.display(scale: nil).0,
                                residual: error?.number.fraction, residualAt: at?.number.display(scale: nil).0,
                                iterations: iterations, evaluations: evaluations,
                                operations: steps - start + dependencies.steps.count, cells: dependencies.reads.count,
                                inputs: dependencies.reads.sorted().map { keys[$0] }.filter { seen.insert($0).inserted })
        }
        var low = try sample(lo)
        let high = try sample(hi)
        if low.number.isZero && high.number.isZero { return try finish(.indeterminate) }
        if low.number.isZero { return try finish(.exactRoot, lo, low) }
        if high.number.isZero { return try finish(.exactRoot, hi, high) }
        guard low.number.isNegative != high.number.isNegative else { return try finish(.noSignChange) }
        while iterations < policy.iterations {
            iterations += 1
            let half = try (lo + hi) / number("2")
            _ = try charge()
            let mid = try Amount(run: self, number: half.number.grid(16))
            if try (mid - lo).number.isZero || (hi - mid).number.isZero { return try finish(.resolutionLimit) }
            let test = try sample(mid)
            if test.number.isZero { return try finish(.exactRoot, mid, test) }
            if test.number.isNegative == low.number.isNegative { lo = mid; low = test } else { hi = mid }
            let a = try transform(lo), b = try transform(hi)
            let width = try multiplier.number.isNegative ? a - b : b - a
            if try !(epsilon - width).number.isNegative,
               try a.number.display(scale: policy.scale).0 == b.number.display(scale: policy.scale).0 {
                // A finite decimal root such as 1.10 need not be a binary midpoint.
                _ = try charge()
                let trial = try Amount(run: self, number: mid.number.grid(policy.scale))
                if try !(trial - lo).number.isNegative && !(hi - trial).number.isNegative {
                    let check = try sample(trial)
                    if check.number.isZero { return try finish(.exactRoot, trial, check) }
                }
                return try finish(.certified, mid, test)
            }
        }
        return try finish(.iterationLimit)
    }
}
