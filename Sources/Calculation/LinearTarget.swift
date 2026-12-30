public enum LinearModel: Sendable {
    case operating(OperatingModel)
    case blend(low: InputReference, high: InputReference, unit: String)
    case coefficients(slope: InputReference, intercept: InputReference, unit: String)
}

public enum Threshold: Sendable {
    case atLeast(step: String)
    case atMost(step: String)
}

public struct LinearTarget: Sendable {
    public let model: LinearModel
    public let target: CalculationCell
    public let lower, upper: String
    public let threshold: Threshold?
    public let scale: Int

    public init(_ model: LinearModel, target: CalculationCell, lower: String, upper: String,
                threshold: Threshold? = nil, scale: Int = 2) {
        self.model = model
        self.target = target
        self.lower = lower
        self.upper = upper
        self.threshold = threshold
        self.scale = scale
    }

    public func requirements() throws -> AnalysisPlan {
        let refs: [InputReference], unit: String, name: String
        let lo = try ExactScalar(lower), hi = try ExactScalar(upper)
        guard !(try hi.adding(lo, subtract: true)).isNegative else { throw AnalysisError.domain }
        switch model {
        case .operating(let m):
            try m.validate()
            guard !lo.isNegative else { throw AnalysisError.domain }
            refs = [m.price, m.cost, m.fixed]
            unit = m.currency
            name = "operating"
        case .blend(let a, let b, let u):
            guard !lo.isNegative, !(try ExactScalar("1").adding(hi, subtract: true)).isNegative else {
                throw AnalysisError.domain
            }
            refs = [a,b]
            unit = u
            name = "blend"
        case .coefficients(let a, let b, let u):
            refs = [a,b]
            unit = u
            name = "linear"
        }
        guard refs.allSatisfy({ $0.row != nil }), let value = target.decimal else { throw AnalysisError.invalidPlan }
        guard target.unit == unit, (1...128).contains(unit.utf8.prefix(129).count) else {
            throw CalculationError.unitMismatch
        }
        _ = try ExactScalar(value)
        var notes = ["model": name, "target": value, "unit": unit, "lower": lower, "upper": upper]
        if let threshold {
            let step: String
            switch threshold {
            case .atLeast(let s): notes["threshold"] = ">="; step = s
            case .atMost(let s): notes["threshold"] = "<="; step = s
            }
            let size = try ExactScalar(step)
            guard !size.isNegative, !size.isZero else { throw AnalysisError.domain }
            notes["step"] = step
        }
        return try AnalysisPlan("linear.v1", refs, ["solve", "substitute", "lattice"], notes,
                                cells: refs.count, work: 80, scale: scale)
    }

    public func evaluate(_ snapshot: CalculationSnapshot) throws -> AnalysisReport {
        let run = try AnalysisRun(requirements())
        let values = try run.plan.references.map { try run.read(snapshot, $0, unit: target.unit)[0] }
        guard let text = target.decimal else { throw CalculationError.missingValue }
        let goal = try run.number(text), lo = try run.number(lower), hi = try run.number(upper)
        let a: Amount, b: Amount
        switch model {
        case .operating:
            a = try values[0] - values[1]
            b = try run.number("0") - values[2]
        case .blend:
            a = try values[1] - values[0]
            b = values[0]
        case .coefficients:
            a = values[0]
            b = values[1]
        }
        func forward(_ x: Amount) throws -> Amount {
            if case .operating(let m) = model { return try m.profit(values[0], values[1], x, values[2]) }
            return try a * x + b
        }
        let direction = a.number.isZero ? "constant" : (a.number.isNegative ? "decreasing" : "increasing")
        let notes = ["direction": direction]
        let delta = try goal - b
        let span = try hi - lo
        let candidate = try a.number.isZero ? lo.including(values) : delta / a
        let below = try candidate - lo
        let above = try hi - candidate
        let constant = a.number.isZero
        if constant && !delta.number.isZero || below.number.isNegative || above.number.isNegative {
            try run.emit("solution", candidate, "1", undefined: .unreachable, notes: notes)
        } else if constant && !span.number.isZero {
            try run.emit("solution", candidate, "1", undefined: .infinitelyMany, notes: notes)
        } else {
            let achieved = try forward(candidate)
            let residual = try achieved - goal
            guard residual.number.isZero else { throw AnalysisError.domain }
            try run.emit("solution", candidate, "1", notes: notes)
            try run.emit("achieved", achieved, target.unit)
            try run.emit("residual", residual, target.unit)
        }
        guard let threshold else { return run.report }
        let step: Amount, atLeast: Bool
        switch threshold {
        case .atLeast(let s): step = try run.number(s); atLeast = true
        case .atMost(let s): step = try run.number(s); atLeast = false
        }
        func snap(_ offset: Amount, up: Bool) throws -> Amount {
            let ratio = try offset / step
            var index = try Amount(run: run, number: ratio.number.latticeIndex(up: up)).including([ratio])
            index.steps.insert(try run.charge())
            return try lo + index * step
        }
        func meets(_ y: Amount) throws -> Bool {
            let difference = try atLeast ? y - goal : goal - y
            return !difference.number.isNegative
        }

        let last = try snap(span, up: false)
        let ascending = atLeast != a.number.isNegative
        let best = ascending ? last : lo
        let worst = ascending ? lo : last
        guard try meets(forward(best)) else {
            try run.emit("threshold", candidate, "1", undefined: .unreachable, notes: notes)
            return run.report
        }
        let all = try meets(forward(worst))
        let boundary = try (all ? worst : snap(below, up: ascending)).including(values)
        let achieved = try forward(boundary)
        guard try meets(achieved) else { throw AnalysisError.domain }
        try run.emit("threshold", boundary, "1", notes: notes)
        try run.emit("feasibleMin", (ascending ? boundary : lo).including(values), "1")
        try run.emit("feasibleMax", (ascending ? last : boundary).including(values), "1")
        try run.emit("thresholdAchieved", achieved, target.unit)
        try run.emit("thresholdResidual", achieved - goal, target.unit)
        if !all {
            let neighbor = try ascending ? boundary - step : boundary + step
            let check = try forward(neighbor)
            guard try !meets(check) else { throw AnalysisError.domain }
            try run.emit("neighbor", neighbor, "1")
            try run.emit("neighborAchieved", check, target.unit)
        }
        return run.report
    }
}
