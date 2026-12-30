public enum ComparisonBasis: String, Sendable {
    case time, benchmark, composition
}

public enum BusinessMetric: String, Sendable {
    case absolute, growth, points, share, grossMargin, weightedRate
}

/// For share use part/whole. For margin use revenue/cost. For weighted
/// rates use aligned columns of basis points and unitless weights.
public struct BusinessComparison: Sendable {
    public let measure: String
    public let basis: ComparisonBasis
    public let current, baseline: InputReference
    public let unit: String
    public let metrics: [BusinessMetric]
    public let scale: Int

    public init(_ measure: String, basis: ComparisonBasis, current: InputReference,
                baseline: InputReference, unit: String, metrics: [BusinessMetric], scale: Int = 2) {
        self.measure = measure
        self.basis = basis
        self.current = current
        self.baseline = baseline
        self.unit = unit
        self.metrics = metrics
        self.scale = scale
    }

    public func requirements() throws -> AnalysisPlan {
        guard CalculationRequest.validIdentifier(measure), (1...128).contains(unit.utf8.prefix(129).count),
              !metrics.isEmpty, metrics.count <= 6, Set(metrics).count == metrics.count else {
            throw AnalysisError.invalidPlan
        }
        let weighted = metrics.contains(.weightedRate)
        if weighted {
            guard metrics.count == 1, current.row == nil, baseline.row == nil,
                  current.ref == baseline.ref else { throw CalculationError.alignment }
        } else {
            guard current.row != nil, current.row == baseline.row else { throw CalculationError.alignment }
        }
        if weighted || metrics.contains(.points) {
            guard unit == "bp" else { throw CalculationError.expectedBasisPoints }
        }
        return try AnalysisPlan("comparison.v1", [current, baseline], metrics.map(\.rawValue),
                                ["measure": measure, "basis": basis.rawValue, "unit": unit],
                                cells: weighted ? 128 : 2, work: weighted ? 194 : metrics.count * 3, scale: scale)
    }

    public func evaluate(_ snapshot: CalculationSnapshot) throws -> AnalysisReport {
        let run = try AnalysisRun(requirements())
        let values = try run.read(snapshot, current, unit: unit)
        if metrics == [.weightedRate] {
            let ids = try snapshot.selection(current).rows.map(\.id)
            let weights = try run.read(snapshot, baseline, unit: "1", rows: ids)
            let total = try run.sum(weights)
            guard !total.number.isZero, !weights.contains(where: { $0.number.isNegative }) else {
                throw CalculationError.invalidWeights
            }
            let products = try zip(values, weights).map { try $0 * $1 }
            try run.emit("weightedRate", run.sum(products) / total / run.number("100"), "%")
        } else {
            let a = values[0]
            let b = try run.read(snapshot, baseline, unit: unit)[0]
            for metric in metrics {
                let id = metric.rawValue
                switch metric {
                case .absolute: try run.emit(id, a - b, unit)
                case .growth: try run.growth(id, a, b)
                case .points: try run.emit(id, (a - b) / run.number("100"), "pp")
                case .share, .grossMargin:
                    let denominator = metric == .share ? b : a
                    if denominator.number.isNegative || denominator.number.isZero {
                        try run.emit(id, a.including([b]), "%", undefined:
                            denominator.number.isZero ? .zeroBase : .negativeBase)
                    } else {
                        let numerator = try metric == .share ? a : a - b
                        try run.emit(id, numerator / denominator * run.number("100"), "%")
                    }
                case .weightedRate: throw AnalysisError.invalidPlan
                }
            }
        }
        return run.report
    }
}
