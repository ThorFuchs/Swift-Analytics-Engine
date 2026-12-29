import Calculation
import Testing

private typealias Expr = CalculationExpression

@Test func percentagePointsAndRelativeChangeUseDifferentDenominators() throws {
    let current = Expr.reference(.init(ref: "rates@1", column: "currentBP", row: "A"))
    let previous = Expr.reference(.init(ref: "rates@1", column: "previousBP", row: "A"))
    let snapshot = CalculationSnapshot(columns: ["rates@1": [
        "currentBP": .init(unit: "bp", rows: [.init("A", decimal: "7500")]),
        "previousBP": .init(unit: "bp", rows: [.init("A", decimal: "5000")])
    ]])
    let points = CalculationRequest(.call(.deltaPP, [current, previous]))
    let result = try points.evaluate(snapshot: snapshot).successValue()
    #expect(result.unit == "pp" && result.value == "25" && result.precision == .exact)
    #expect(result.cells == 2 && result.inputs == ["rates@1/A/currentBP", "rates@1/A/previousBP"])
    let reverse = CalculationRequest(.call(.deltaPP, [previous, current]))
    #expect(try reverse.evaluate(snapshot: snapshot).successValue().value == "-25")

    let change = Expr.call(.subtract, [current, previous])
    let relative = Expr.call(.divide, [change, previous])
    let percent = CalculationRequest(.call(.multiply, [relative, .decimal("100")]), halfEvenScale: 2)
    let output = try percent.evaluate(snapshot: snapshot).successValue()
    #expect(output.unit == "1" && output.value == "50.00" && output.precision == .exact)
    #expect(output.operations == [.subtract, .divide, .multiply])
    #expect(output.cells == 3 && output.inputs == result.inputs)
    let mixed = CalculationRequest(.call(.deltaPP, [current, .decimal("1")]))
    #expect(mixed.evaluate(snapshot: snapshot).failureValue?.error == .unitMismatch)
    let unitless = CalculationRequest(.call(.deltaPP, [.decimal("1"), .decimal("1")]))
    #expect(unitless.evaluate().failureValue?.error == .expectedBasisPoints)
}

@Test func orderedCashFlowsIncludeTimeZero() throws {
    let request = #"{"version":1,"expr":{"op":"npv","args":[{"decimal":"0.1"},{"ref":"cash@1","column":"flow"}]},"round":{"scale":2,"mode":"halfEven"}}"#
    func evaluate(_ periods: [String]) -> CalculationResult {
        let rows = zip(periods, ["-100", "55", "60.50"]).map { CalculationSnapshot.Row($0, decimal: $1) }
        let snapshot = CalculationSnapshot(columns: ["cash@1": ["flow": .init(unit: "EUR", rows: rows)]])
        return CalculationRequest.evaluate(request.utf8, snapshot: snapshot)
    }

    let result = try evaluate(["t0", "t1", "t2"]).successValue()
    #expect(result.value == "0.00" && result.precision == .exact && result.unit == "EUR")
    #expect(result.inputs == ["cash@1/t0/flow", "cash@1/t1/flow", "cash@1/t2/flow"])
    #expect(result.nodes == 3 && result.cells == 3 && result.operations == [.npv])
    for ids in [["t0"], ["t0", "t2"], ["t1", "t2"], ["t0", "t01"], ["t0", "t2", "t1"]] {
        let failure = try #require(evaluate(ids).failureValue)
        #expect(failure.error == .cashPeriods && failure.cells == ids.count)
    }
}

@Test func ratesAndFinalRounding() throws {
    func npv(_ rate: String, _ flows: [String]) -> Expr {
        .call(.npv, [.decimal(rate), .vector(flows)])
    }
    for rate in ["-1", "-1.00000000000001", "-2"] {
        #expect(CalculationRequest(npv(rate, ["1", "2"])).evaluate().failureValue?.error == .invalidRate)
    }
    let rate = InputReference(ref: "rates@1", column: "currentBP", row: "A")
    let wrongUnit = CalculationRequest(.call(.npv, [.reference(rate), .vector(["0", "1"])]))
    let error = wrongUnit.evaluate(cells: [rate: .init(decimal: "1", unit: "bp")]).failureValue
    #expect(error?.error == .invalidRate && error?.cells == 3)
    #expect(CalculationRequest(npv("0", ["1"])).evaluate().failureValue?.error == .cashPeriods)
    for (rate, flows, expected) in [
        ("-0.99999999999999", ["0", "1"], "100000000000000"),
        ("-0.5", ["1", "2"], "5"),
        ("0", ["-10", "0", "4"], "-6"),
        ("0.1", ["10", "11"], "20"),
        ("1", ["4", "0", "4"], "5")
    ] {
        let result = try CalculationRequest(npv(rate, flows)).evaluate().successValue()
        #expect(result.value == expected && result.precision == .exact && result.unit == "1")
    }
    let third = npv("2", ["0", "1"])
    #expect(CalculationRequest(third).evaluate().failureValue?.error == .roundingRequired)
    let rounded = try CalculationRequest(third, halfEvenScale: 2).evaluate().successValue()
    #expect(rounded.value == "0.33" && rounded.precision == .rounded)
    let cancelled = CalculationRequest(.call(.multiply, [third, .decimal("3")]), halfEvenScale: 2)
    let exact = try cancelled.evaluate().successValue()
    #expect(exact.value == "1.00" && exact.precision == .exact)
}

@Test func fullScheduleUsesTheScalarBounds() throws {
    let flows = Expr.vector(Array(repeating: "1", count: 64))
    let request = CalculationRequest(.call(.npv, [.decimal("0.1"), flows]), halfEvenScale: 2)
    let result = try request.evaluate().successValue()
    #expect(result.cells == 64 && result.value == "10.98" && result.precision == .rounded)
    let maximum = Expr.decimal("999999999999999999999999.99999999999999")
    let oversized = CalculationRequest(.call(.npv, [maximum, flows]), halfEvenScale: 2)
    let failure = try #require(oversized.evaluate().failureValue)
    #expect(failure.error == .numericLimit && failure.cells == 64)
}
