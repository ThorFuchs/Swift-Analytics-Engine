public enum Frequency: Int, Sendable {
    case annual = 1, quarterly = 4, monthly = 12

    var unit: String {
        switch self {
        case .annual: "year"
        case .quarterly: "quarter"
        case .monthly: "month"
        }
    }
}

public struct Period: Sendable {
    public let year, slot: Int
    public let frequency: Frequency

    public init(_ year: Int, _ frequency: Frequency = .annual, slot: Int = 1) {
        self.year = year
        self.frequency = frequency
        self.slot = slot
    }

    public var id: String { "y\(year)\(frequency.unit)\(slot)" }
}

public struct PeriodSeries: Sendable {
    public let column: InputReference
    public let periods: [Period]
    public let unit: String
    public let window: Int
    public let scale: Int
    public let cagr: SearchPolicy?

    public init(_ column: InputReference, periods: [Period], unit: String, window: Int,
                scale: Int = 2, cagr: SearchPolicy? = nil) {
        self.column = column
        self.periods = periods
        self.unit = unit
        self.window = window
        self.scale = scale
        self.cagr = cagr
    }

    public func requirements() throws -> AnalysisPlan {
        guard periods.count <= 64 else { throw AnalysisError.workLimit }
        guard column.row == nil, periods.count >= 2, (1...periods.count).contains(window),
              (1...128).contains(unit.utf8.prefix(129).count) else { throw AnalysisError.invalidPlan }
        let frequency = periods[0].frequency
        var last: Int?
        for period in periods {
            guard period.frequency == frequency, (1...9999).contains(period.year),
                  (1...frequency.rawValue).contains(period.slot) else { throw AnalysisError.invalidPlan }
            let index = period.year * frequency.rawValue + period.slot
            if let last, index != last + 1 { throw CalculationError.alignment }
            last = index
        }
        let count = periods.count - 1
        var methods = ["previous", "yearOverYear", "index100", "movingMean", "leastSquares"]
        if let cagr {
            try cagr.validate()
            guard count % frequency.rawValue == 0, count / frequency.rawValue <= 12 else {
                throw AnalysisError.domain
            }
            methods.append("cagr")
        }
        return try AnalysisPlan("periods.v1", [column], methods,
                                ["period": frequency.unit, "first": periods[0].id, "last": periods[count].id,
                                 "intervals": String(count), "window": String(window), "unit": unit],
                                cells: periods.count, work: cagr == nil ? 2000 : 8000, scale: scale)
    }

    public func evaluate(_ snapshot: CalculationSnapshot) throws -> NumericalReport {
        let run = try AnalysisRun(requirements())
        let values = try run.read(snapshot, column, unit: unit, rows: periods.map(\.id))
        let first = values[0], end = values.count - 1
        let frequency = periods[0].frequency
        let hundred = try run.number("100")
        for i in values.indices {
            let id = periods[i].id
            let current = values[i]
            if i > 0 {
                try run.emit("change." + id, current - values[i-1], unit)
                try run.growth("previous." + id, current, values[i-1])
            }
            if i >= frequency.rawValue {
                let prior = values[i-frequency.rawValue]
                try run.emit("annualChange." + id, current - prior, unit)
                try run.growth("yearOverYear." + id, current, prior)
            } else if i == end {
                try run.emit("yearOverYear." + id, current, "%", undefined: .insufficientHistory)
            }
            if first.number.isNegative || first.number.isZero {
                try run.emit("index." + id, current.including([first]), "index",
                             undefined: first.number.isZero ? .zeroBase : .negativeBase)
            } else {
                try run.emit("index." + id, current / first * hundred, "index")
            }
            if i + 1 >= window {
                let range = (i + 1 - window)...i
                let total = try run.sum(Array(values[range]))
                try run.emit("mean." + id, total / run.number(String(window)), unit,
                             notes: ["window": String(window)])
            }
        }

        // Twice the centered period index keeps the weights integral.
        var numerator = try run.number("0"), denominator = 0
        for (i, y) in values.enumerated() {
            let weight = 2 * i - end
            denominator += weight * weight
            numerator = try numerator + run.number(String(2 * weight)) * y
        }
        try run.emit("slope", numerator / run.number(String(denominator)), unit + "/" + frequency.unit,
                     notes: ["denominator": String(denominator), "weight": "2i-(n-1)"])
        var estimates: [Estimate] = []
        if let cagr {
            if first.number.isNegative || first.number.isZero || values[end].number.isNegative {
                try run.emit("cagr", first.including([values[end]]), "%", undefined: .invalidEndpoints)
            } else {
                let ratio = try values[end] / first
                estimates.append(try run.root("cagr", ratio, end / frequency.rawValue, cagr,
                                              unit: "%", factor: "100", offset: "-100"))
            }
        }
        return NumericalReport(analysis: run.report, estimates: estimates)
    }
}
