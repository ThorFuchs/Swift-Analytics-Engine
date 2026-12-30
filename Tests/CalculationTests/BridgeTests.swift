import Calculation
import Testing

private let bridge = RevenueBridge(oldUnits: ref("q0"), newUnits: ref("q1"),
                                   oldPrice: ref("p0"), newPrice: ref("p1"), currency: "EUR")

@Test func risingRevenueDespiteFallingPrices() throws {
    let report = try bridge.evaluate(data([
        "q0": column(["80","20"]), "q1": column(["30","90"]),
        "p0": column(["10","20"], "EUR"), "p1": column(["9","19"], "EUR")
    ]))
    let expected = ["oldRevenue":"1200", "volumeStage":"1440", "mixStage":"2100", "newRevenue":"1980",
                    "volume":"240", "mix":"660", "price":"-120", "observedDelta":"780",
                    "product.r0":"-530", "product.r1":"1310", "residual":"0", "productResidual":"0",
                    "unitChange.r0":"-1", "unitChange.r1":"-1", "oldAverage":"12", "newAtOldMix":"11",
                    "revenueGrowth":"65", "oldShare.r1":"20", "newShare.r1":"75", "requiredShare.r1":"30"]
    for (id, value) in expected { #expect(report[id]?.value == value + ".00") }
    #expect(report["averageGrowth"]?.value == "37.50" && report["newAverage"]?.value == "16.50")
    #expect(report["price"]?.inputs == ["case@1/r0/q1","case@1/r1/q1","case@1/r0/p0",
                                        "case@1/r1/p0","case@1/r0/p1","case@1/r1/p1"])
}

@Test func bridgeBudgetAndExactResidual() throws {
    for count in [6, 32, 33] {
        let q = Array(repeating: "1", count: count)
        var prices = q
        prices[0] = "2"
        let snapshot = data(["q0": column(q), "q1": column(q), "p0": column(prices, "EUR"), "p1": column(q,"EUR")])
        if count == 33 {
            #expect(throws: AnalysisError.workLimit) { try bridge.evaluate(snapshot) }
        } else {
            let r = try bridge.evaluate(snapshot)
            #expect(r.cells == count * 4 && r["residual"]?.precision == .exact)
            if count == 6 { #expect(r["oldAverage"]?.precision == .rounded) }
        }
    }
}

@Test func bridgeRejectsUnpairedProductsAndUnits() throws {
    let q = column(["1","2"]), p = column(["3","4"],"EUR")
    func check(_ units: CalculationSnapshot.Column, _ price: CalculationSnapshot.Column) throws -> AnalysisReport {
        try bridge.evaluate(data(["q0": q, "q1": units, "p0": p, "p1": price]))
    }
    #expect(throws: CalculationError.invalidWeights) { try check(column(["0","0"]), p) }
    #expect(throws: CalculationError.invalidWeights) { try check(column(["-1","2"]), p) }
    #expect(throws: CalculationError.alignment) { try check(column(["1"]), p) }
    #expect(throws: CalculationError.alignment) { try check(q, column(["3","4"], "EUR", ids: ["r1","new"])) }
    #expect(throws: CalculationError.invalidReference) { try check(column(["1","2"], ids: ["A","A"]), p) }
    #expect(throws: CalculationError.unitMismatch) { try check(p, p) }
    #expect(throws: CalculationError.unitMismatch) { try check(q, q) }
    #expect(throws: CalculationError.missingValue) { try check(q, column(["1",nil], "EUR")) }
    #expect(throws: AnalysisError.incompatibleBasis) {
        try RevenueBridge(oldUnits: ref("a"), newUnits: ref("b"), oldPrice: ref("p"),
                          newPrice: ref("other", revision: "case@2"), currency: "EUR").requirements()
    }
}
