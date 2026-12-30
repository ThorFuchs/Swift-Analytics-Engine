import Calculation
import Testing

private let exactBridge = RevenueBridge(oldUnits: ref("q0"), newUnits: ref("q1"),
                                        oldPrice: ref("p0"), newPrice: ref("p1"), currency: "EUR")

@Test func fractionGrammarAndDisplayClaims() throws {
    for (n, d) in [("", "1"), ("-0", "1"), ("0", "3"), ("2", "6"), ("12", "04"), ("01", "1"),
                   ("+1", "3"), ("-1", "-2"), ("1", ""), ("1.5", "2"), ("１", "2"), ("1", "2\n")] {
        #expect(throws: CalculationError.invalidDecimal) { try CanonicalFraction(numerator: n, denominator: d) }
    }
    #expect(throws: CalculationError.divisionByZero) { try CanonicalFraction(numerator: "1", denominator: "0") }
    let f = try CanonicalFraction(numerator: "10", denominator: "3")
    try f.validate(value: "3.33", scale: 2, precision: .rounded)
    #expect(throws: CalculationError.invalidDecimal) { try f.validate(value: "3.33", scale: 2, precision: .exact) }
    #expect(throws: CalculationError.invalidDecimal) { try f.validate(value: "3.34", scale: 2, precision: .rounded) }
    #expect(throws: CalculationError.roundingPolicy) { try f.validate(value: "3.33", scale: 13, precision: .rounded) }
    let large = String(repeating: "9", count: 1024)
    let limit = try CanonicalFraction(numerator: "-" + large, denominator: "1")
    #expect(throws: CalculationError.outputLimit) { try limit.validate(value: "0", scale: 0, precision: .exact) }
    #expect(throws: CalculationError.numericLimit) { try CanonicalFraction(numerator: large + "1", denominator: "1") }
    #expect(throws: CalculationError.numericLimit) { try CanonicalFraction(numerator: "1", denominator: large + "1") }
}

@Test func exactBridgeCapturesTiesAndUndefinedWithoutLeakingDelta() throws {
    let q = column(["1"])
    for (price, n, d, text) in [("0.125","1","8","0.12"), ("-0.375","-3","8","-0.38"),
                                ("-0.001","-1","1000","0.00"), ("-0","0","1","0.00")] {
        let snapshot = data(["q0": q, "q1": q, "p0": column([price], "EUR"), "p1": column(["7"], "EUR")])
        let report = try exactBridge.evaluateExact(snapshot)
        let legacy = try exactBridge.evaluate(snapshot)
        let mean = try #require(report["oldAverage"])
        #expect(mean.kind == .exact)
        #expect(mean.fraction?.numerator == n && mean.fraction?.denominator == d)
        #expect(mean.display.value == text && mean.display.value == legacy["oldAverage"]?.value)
        #expect(report.operations == legacy.operations && report.cells == legacy.cells)
        #expect(report.affected(by: "case@1/r0/q0") == legacy.affected(by: "case@1/r0/q0"))
        if price.hasPrefix("-") {
            let growth = try #require(report["revenueGrowth"])
            #expect(growth.kind == .undefined && growth.fraction == nil)
            #expect(growth.display.value == nil && growth.display.precision == nil)
            #expect(growth.display.undefined == (n == "0" ? .zeroBase : .negativeBase))
        }
    }
}

@Test func exactBridgeRejectsOversizeAndPreservesRepeatedWork() throws {
    let bridge = RevenueBridge(oldUnits: ref("q"), newUnits: ref("q"),
                               oldPrice: ref("p"), newPrice: ref("p"), currency: "EUR")
    func run(_ count: Int, price: String) throws -> ExactBridgeReport {
        try bridge.evaluateExact(data(["q": column(Array(repeating: "1", count: count)),
                                       "p": column(Array(repeating: price, count: count), "EUR")]))
    }
    let report = try run(32, price: "1")
    #expect(report.cells == 128 && report.inputUnits.count == 64 && report.results.count == 143)
    #expect(report["price"]?.display.cells == 96 && report["price"]?.display.inputs.count == 64)
    #expect(throws: AnalysisError.workLimit) { try run(33, price: "1") }
    #expect(throws: CalculationError.invalidDecimal) { try run(1, price: String(repeating: "2", count: 65537)) }
}
