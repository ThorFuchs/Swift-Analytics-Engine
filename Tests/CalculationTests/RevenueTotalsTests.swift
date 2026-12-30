import Calculation
import Testing

private let totals = RevenueBridge(oldUnits: ref("q0"), newUnits: ref("q1"),
                                   oldRevenue: ref("r0"), newRevenue: ref("r1"), currency: "EUR")

private func basket(_ quantity: String?, _ revenue: String?, rows: Int = 1) -> CalculationSnapshot {
    let q = column(Array(repeating: quantity, count: rows))
    let r = column(Array(repeating: revenue, count: rows), "EUR")
    return data(["q0": q, "q1": q, "r0": r, "r1": r])
}

@Test func recoverRepeatingPricesAndReconcileBeforeDisplay() throws {
    let plan = try totals.requirements()
    #expect(plan.method == "volume-mix-price.totals.v1")
    #expect(plan.references == [ref("q0"), ref("q1"), ref("r0"), ref("r1")])
    let report = try totals.evaluateExact(basket("3", "100"))
    #expect(report["oldAverage"]?.fraction?.denominator == "3")
    #expect(report["oldAverage"]?.display.value == "33.33")
    for id in ["oldRevenue", "newRevenue", "volumeStage", "mixStage"] {
        #expect(report[id]?.fraction?.numerator == "100" && report[id]?.fraction?.denominator == "1")
    }
    for id in ["volume", "mix", "price", "observedDelta", "residual", "productResidual"] {
        #expect(report[id]?.fraction?.numerator == "0" && report[id]?.fraction?.denominator == "1")
    }
    #expect(report["oldRevenue"]?.display.inputs == ["case@1/r0/q0", "case@1/r0/r0"])
    #expect(report["price"]?.display.inputs == ["case@1/r0/q0","case@1/r0/q1","case@1/r0/r0","case@1/r0/r1"])
    let zero = try totals.evaluateExact(basket("3", "0"))
    #expect(zero["revenueGrowth"]?.display.undefined == .zeroBase)
}

@Test func equivalentPricesAndTotalsShareTheDecomposition() throws {
    let snapshot = data(["q0": column(["80","20"]), "q1": column(["30","90"]),
                         "p0": column(["10","20"], "EUR"), "p1": column(["9","19"], "EUR"),
                         "r0": column(["800","400"], "EUR"), "r1": column(["270","1710"], "EUR")])
    let prices = RevenueBridge(oldUnits: ref("q0"), newUnits: ref("q1"),
                               oldPrice: ref("p0"), newPrice: ref("p1"), currency: "EUR")
    let a = try prices.evaluateExact(snapshot), b = try totals.evaluateExact(snapshot)
    #expect(a.results.map { $0.display.id } == b.results.map { $0.display.id })
    #expect(a.results.map(\.fraction) == b.results.map(\.fraction))
    #expect(a.results.map { $0.display.value } == b.results.map { $0.display.value })
    #expect(b.cells == a.cells && b.operations == a.operations + 4)
    #expect(b.affected(by: "case@1/r0/p0").isEmpty)
    #expect(b.affected(by: "case@1/r0/r0").contains("price"))
}

@Test func totalsRequireUnambiguousPeriodPairsAndPositiveQuantities() throws {
    for q in ["0", "-1"] {
        for r in ["0", "1"] {
            #expect(throws: CalculationError.invalidWeights) { try totals.evaluateExact(basket(q, r)) }
        }
    }
    #expect(throws: AnalysisError.domain) { try totals.evaluateExact(basket("1", "-1")) }
    #expect(throws: CalculationError.missingValue) { try totals.evaluateExact(basket("1", nil)) }
    #expect(throws: CalculationError.inputDenied) { try totals.evaluateExact(data(["q0": column(["1"])])) }
    for revenue in [ref("r1"), ref("q0"), ref("r0", revision: "case@2"), ref("r0", "A")] {
        #expect(throws: AnalysisError.incompatibleBasis) {
            try RevenueBridge(oldUnits: ref("q0"), newUnits: ref("q1"),
                              oldRevenue: revenue, newRevenue: ref("r1"), currency: "EUR").requirements()
        }
    }
    let q = column(["1","2"]), r = column(["2","4"], "EUR")
    func evaluate(_ other: CalculationSnapshot.Column) throws -> AnalysisReport {
        try totals.evaluate(data(["q0": q, "q1": q, "r0": r, "r1": other]))
    }
    #expect(throws: CalculationError.invalidReference) { try evaluate(column(["1","1"], "EUR", ids: ["A","A"])) }
    #expect(throws: CalculationError.alignment) { try evaluate(column(["1","1"], "EUR", ids: ["r1","r0"])) }
    #expect(throws: CalculationError.alignment) { try evaluate(column(["1"], "EUR")) }
    #expect(throws: CalculationError.unitMismatch) { try evaluate(column(["1","1"], "USD")) }
    #expect(throws: CalculationError.unitMismatch) { try evaluate(q) }
    let full = try totals.evaluateExact(basket("3", "100", rows: 32))
    #expect(full.cells == 128 && full.operations <= full.plan.maxOperations)
    #expect(throws: AnalysisError.workLimit) { try totals.evaluateExact(basket("3", "100", rows: 33)) }
}
