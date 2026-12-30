/// Old and new measures must describe the same ordered set of products.
public struct RevenueBridge: Sendable {
    enum Basis { case prices, revenues }
    private let basis: Basis
    let columns: [InputReference]
    let currency: String
    let scale: Int

    public init(oldUnits: InputReference, newUnits: InputReference, oldPrice: InputReference,
                newPrice: InputReference, currency: String, scale: Int = 2) {
        basis = .prices
        columns = [oldUnits, newUnits, oldPrice, newPrice]
        self.currency = currency
        self.scale = scale
    }

    /// Each period pairs two columns in one revision. Row IDs identify matched products.
    public init(oldUnits: InputReference, newUnits: InputReference, oldRevenue: InputReference,
                newRevenue: InputReference, currency: String, scale: Int = 2) {
        basis = .revenues
        columns = [oldUnits, newUnits, oldRevenue, newRevenue]
        self.currency = currency
        self.scale = scale
    }

    public func requirements() throws -> AnalysisPlan {
        guard columns.allSatisfy({ $0.row == nil }),
              currency.utf8.prefix(4).count == 3, currency.utf8.allSatisfy({ (65...90).contains($0) })
        else { throw AnalysisError.incompatibleBasis }
        let method: String
        var assumptions = ["order": "volume,mix,price", "currency": currency,
                           "quantity": "comparable units", "products": "matched only"]
        switch basis {
        case .prices:
            guard columns.allSatisfy({ $0.ref == columns[0].ref }) else { throw AnalysisError.incompatibleBasis }
            method = "volume-mix-price.v1"
        case .revenues:
            guard columns.allSatisfy({ CalculationRequest.validIdentifier($0.ref) &&
                                       CalculationRequest.validIdentifier($0.column) }),
                  columns[0].ref == columns[2].ref, columns[1].ref == columns[3].ref,
                  Set(columns).count == 4 else { throw AnalysisError.incompatibleBasis }
            method = "volume-mix-price.totals.v1"
            assumptions["price"] = "revenue / positive quantity by item and period"
            assumptions["revenue"] = "nonnegative, no returns"
        }
        return try AnalysisPlan(method, columns,
                                ["sum", "weightedMean", "multiply", "subtract", "divide", "reconcile"],
                                assumptions, cells: 128, work: 768, scale: scale)
    }

    public func evaluate(_ snapshot: CalculationSnapshot) throws -> AnalysisReport {
        try calculate(snapshot, exact: false).report
    }

    public func evaluateExact(_ snapshot: CalculationSnapshot) throws -> ExactBridgeReport {
        let run = try calculate(snapshot, exact: true)
        let report = run.report
        return ExactBridgeReport(plan: report.plan, results: run.bridgeResults, inputUnits: report.inputUnits,
                                 cells: report.cells, operations: report.operations)
    }

    private func calculate(_ snapshot: CalculationSnapshot, exact: Bool) throws -> AnalysisRun {
        let run = try AnalysisRun(requirements(), captureBridge: exact)
        let ids = try snapshot.selection(columns[0]).rows.map(\.id)
        guard ids.count <= 32 else { throw AnalysisError.workLimit }
        let q0 = try run.read(snapshot, columns[0], unit: "1", rows: ids)
        let q1 = try run.read(snapshot, columns[1], unit: "1", rows: ids)
        let oldMoney = try run.read(snapshot, columns[2], unit: currency, rows: ids)
        let newMoney = try run.read(snapshot, columns[3], unit: currency, rows: ids)
        _ = try Self.decompose(run, ids, currency, q0, q1, oldMoney, newMoney, basis)
        return run
    }

    // Aligned, nonempty rows only. Share the caller's exact ledger and work budget.
    static func decompose(_ run: AnalysisRun, _ ids: [String], _ currency: String,
                          _ q0: [Amount], _ q1: [Amount], _ oldMoney: [Amount], _ newMoney: [Amount],
                          _ basis: Basis) throws -> [Amount] {
        let n0 = try run.sum(q0), n1 = try run.sum(q1)
        guard !n0.number.isZero, !n1.number.isZero, !(q0 + q1).contains(where: { $0.number.isNegative })
        else { throw CalculationError.invalidWeights }

        let p0, p1: [Amount]
        switch basis {
        case .prices:
            (p0, p1) = (oldMoney, newMoney)
        case .revenues:
            // There is no observed unit price at zero quantity, even for zero revenue.
            guard !(q0 + q1).contains(where: { $0.number.isZero }) else { throw CalculationError.invalidWeights }
            guard !(oldMoney + newMoney).contains(where: { $0.number.isNegative }) else { throw AnalysisError.domain }
            p0 = try zip(oldMoney, q0).map { try $0 / $1 }
            p1 = try zip(newMoney, q1).map { try $0 / $1 }
        }

        func products(_ a: [Amount], _ b: [Amount]) throws -> [Amount] {
            try zip(a, b).map { try $0 * $1 }
        }
        let old = try products(q0, p0), new = try products(q1, p1)
        let start = try run.sum(old), end = try run.sum(new)
        let avg0 = try start / n0, avg1 = try end / n1
        let volumeStage = try n1 * avg0
        let mixStage = try run.sum(products(q1, p0))
        let fixedMix = try run.sum(products(q0, p1)) / n0
        let volume = try volumeStage - start
        let mix = try mixStage - volumeStage
        var priceEffects = [Amount]()
        var productChanges = [Amount]()
        let hundred = try run.number("100")
        for i in ids.indices {
            let change = try p1[i] - p0[i]
            priceEffects.append(try change * q1[i])
            let product = try new[i] - old[i]
            productChanges.append(product)
            try run.emit("unitChange." + ids[i], change, currency)
            try run.emit("product." + ids[i], product, currency)
            try run.emit("oldShare." + ids[i], q0[i] / n0 * hundred, "%")
            try run.emit("newShare." + ids[i], q1[i] / n1 * hundred, "%")
        }
        let price = try run.sum(priceEffects)
        let observed = try end - start
        let residual = try observed - (volume + mix + price)
        let productResidual = try observed - run.sum(productChanges)
        guard residual.number.isZero, productResidual.number.isZero else { throw AnalysisError.incompatibleBasis }

        for (id, value) in [("oldRevenue", start), ("volumeStage", volumeStage), ("mixStage", mixStage),
                            ("newRevenue", end), ("volume", volume), ("mix", mix), ("price", price),
                            ("observedDelta", observed), ("residual", residual), ("productResidual", productResidual),
                            ("oldAverage", avg0), ("newAverage", avg1), ("newAtOldMix", fixedMix)] {
            try run.emit(id, value, currency)
        }
        try run.growth("revenueGrowth", end, start)
        try run.growth("averageGrowth", avg1, avg0)
        if ids.count == 2 {
            let spread = try p1[1] - p1[0]
            if !spread.number.isZero {
                let fraction = try (avg0 - p1[0]) / spread
                if !fraction.number.isNegative, !(try run.number("1") - fraction).number.isNegative {
                    try run.emit("requiredShare." + ids[1], fraction * hundred, "%",
                                 notes: ["target": "oldAverage", "prices": "new"])
                }
            }
        }
        return [volume, mix, price]
    }
}
