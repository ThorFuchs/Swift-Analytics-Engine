public struct Statistics: Sendable {
    public let values: InputReference
    public let unit: String
    public let paired: InputReference?
    public let pairedUnit: String
    public let probabilities: [String]
    public let scale: Int
    public let roots: SearchPolicy?

    public init(_ values: InputReference, unit: String, paired: InputReference? = nil,
                pairedUnit: String = "1", probabilities: [String] = ["0.25", "0.75"],
                scale: Int = 2, roots: SearchPolicy? = nil) {
        self.values = values
        self.unit = unit
        self.paired = paired
        self.pairedUnit = pairedUnit
        self.probabilities = probabilities
        self.scale = scale
        self.roots = roots
    }

    public func requirements() throws -> AnalysisPlan {
        guard probabilities.count <= 16 else { throw AnalysisError.workLimit }
        guard values.row == nil, paired?.row == nil,
              [unit, pairedUnit].allSatisfy({ (1...128).contains($0.utf8.prefix(129).count) }) else {
            throw AnalysisError.invalidPlan
        }
        var references = [values]
        var methods = ["count","stableOrder","range","linearQuantile","mean","variance"]
        if let paired {
            guard paired.ref == values.ref else { throw CalculationError.alignment }
            references.append(paired)
            methods.append("covariance")
        }
        for text in probabilities {
            let p = try ExactScalar(text)
            guard !p.isNegative, !(try ExactScalar("1").adding(p, subtract:true)).isNegative else {
                throw AnalysisError.domain
            }
        }
        if let roots {
            try roots.validate()
            methods.append("standardDeviation")
            if paired != nil { methods.append("pearson") }
        }
        let notes = ["quantiles": probabilities.joined(separator:","), "index":"(n-1)p",
                     "variance":"population n, sample n-1", "unit":unit, "pairedUnit":pairedUnit]
        return try AnalysisPlan("statistics.v1", references, methods, notes, cells:64 * references.count,
                                work: roots == nil ? 4000 : 22000, scale:scale)
    }

    public func evaluate(_ snapshot: CalculationSnapshot) throws -> NumericalReport {
        let run = try AnalysisRun(requirements())
        let ids = try snapshot.selection(values).rows.map(\.id)
        let x = try run.read(snapshot, values, unit:unit)
        let y = try paired.map { try run.read(snapshot, $0, unit:pairedUnit, rows:ids) }
        let count = try run.number(String(x.count)).including(x)
        try run.emit("count", count, "1", scale:0)
        let mean = try run.sum(x) / count
        try run.emit("mean", mean, unit)

        // Stable insertion sort of indices, bounded by n(n-1)/2 comparisons.
        // Selection depends on every candidate, even when only one wins.
        var order = [Int]()
        let start = run.steps
        for i in x.indices {
            var j = order.count
            while j > 0 {
                guard try (x[i] - x[order[j-1]]).number.isNegative else { break }
                j -= 1
            }
            order.insert(i, at:j)
        }
        var inspected = count
        inspected.steps.formUnion((start + 1)..<(run.steps + 1))
        let minIndex = order[0], maxIndex = order[order.count-1]
        try run.emit("minimum", x[minIndex].including([inspected]), unit, notes:["row":ids[minIndex]])
        try run.emit("maximum", x[maxIndex].including([inspected]), unit, notes:["row":ids[maxIndex]])
        try run.emit("range", (x[maxIndex] - x[minIndex]).including([inspected]), unit)

        func quantile(_ id: String, _ p: String) throws {
            let position = try run.number(p) * run.number(String(x.count - 1))
            var lower = try Amount(run:run, number:position.number.latticeIndex(up:false)).including([position])
            lower.steps.insert(try run.charge())
            guard let index = try Int(lower.number.display(scale:nil).0), order.indices.contains(index) else {
                throw AnalysisError.domain
            }
            let left = order[index], right = order[min(index+1, order.count-1)]
            let value = try x[left] + (x[right] - x[left]) * (position - lower)
            try run.emit(id, value.including([inspected]), unit,
                         notes:["p":p, "left":ids[left], "right":ids[right]])
        }
        try quantile("median","0.5")
        for (i,p) in probabilities.enumerated() { try quantile("quantile.\(i)",p) }

        func dot(_ a: [Amount], _ b: [Amount]) throws -> Amount {
            try run.sum(zip(a,b).map { try $0 * $1 })
        }
        let dx = try x.map { try $0 - mean }
        let xx = try dot(dx,dx)
        let squared = unit == "1" ? "1" : "(" + unit + ")²"
        var estimates: [Estimate] = []
        let conventions = [("population", x.count), ("sample", x.count-1)]
        for (name, divisor) in conventions {
            let notes = ["denominator":String(divisor)]
            if divisor == 0 {
                try run.emit(name + "Variance", xx, squared, undefined:.insufficientSample, notes:notes)
                if roots != nil { try run.emit(name + "SD", xx, unit, undefined:.insufficientSample) }
                continue
            }
            let variance = try xx / run.number(String(divisor))
            try run.emit(name + "Variance", variance, squared, notes:notes)
            if let roots {
                estimates.append(try run.root(name + "SD", variance, 2, roots, unit:unit))
            }
        }
        if let y {
            let avg = try run.sum(y) / run.number(String(y.count))
            let dy = try y.map { try $0 - avg }
            let xy = try dot(dx,dy)
            let productUnit = unit == pairedUnit ? squared :
                (unit == "1" ? pairedUnit : (pairedUnit == "1" ? unit : "(\(unit))·(\(pairedUnit))"))
            for (name, divisor) in conventions {
                let v = try divisor == 0 ? xy : xy / run.number(String(divisor))
                try run.emit(name + "Covariance", v, productUnit,
                             undefined: divisor == 0 ? .insufficientSample : nil,
                             notes:["denominator":String(divisor)])
            }
            if let roots {
                let yy = try dot(dy,dy)
                if xx.number.isZero || yy.number.isZero {
                    try run.emit("pearson", xy, "1", undefined:.zeroVariance)
                } else {
                    let ratio = try xy * xy / (xx * yy)
                    estimates.append(try run.root("pearson", ratio, 2, roots, unit:"1",
                                                  factor:xy.number.isNegative ? "-1" : "1"))
                }
            }
        }
        return NumericalReport(analysis:run.report, estimates:estimates)
    }
}
