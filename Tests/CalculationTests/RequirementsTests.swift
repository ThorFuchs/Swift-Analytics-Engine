import Calculation
import Testing

@Test func requirementsPreserveRepeatedInputAndOperationOrder() throws {
    let source = InputReference(ref: "rates@1", column: "currentBP", row: "A")
    let request = CalculationRequest(.call(.add, [
        .call(.subtract, [.reference(source), .reference(source)]),
        .call(.mean, [.vector(["0.1", "0.2"])])
    ]), halfEvenScale: 12)
    let plan = try request.requirements()
    #expect(plan.nodes == 6)
    #expect(plan.literalCells == 2)
    #expect(plan.operations == [.subtract, .mean, .add])
    #expect(plan.references == [source, source])
}

@Test func preservesDecimalTextWithoutFloatingPoint() throws {
    let request = CalculationRequest(.vector(["-0.00", "9223372036854775809", "0.00000000000001"]))
    let plan = try request.requirements()
    #expect(plan.literalCells == 3)
    for value in ["", "+1", "01", ".5", "1.", "1e2", "1\n", "0.000000000000001", String(repeating: "1", count: 25)] {
        #expect(throws: RequestError.invalidDecimal) { try CalculationRequest(.decimal(value)).requirements() }
    }
}

@Test func rejectsMalformedAndOversizedRequests() {
    let bad = InputReference(ref: "x", column: "../cost")
    #expect(throws: RequestError.invalidReference) { try CalculationRequest(.reference(bad)).requirements() }
    #expect(throws: RequestError.arity) { try CalculationRequest(.call(.sum, [])).requirements() }
    #expect(throws: RequestError.vectorSize) { try CalculationRequest(.vector([])).requirements() }
    #expect(throws: RequestError.roundingPolicy) { try CalculationRequest(.decimal("1"), halfEvenScale: 13).requirements() }
    let full = CalculationExpression.vector(Array(repeating: "0", count: 64))
    let pair = CalculationExpression.call(.weightedMean, [full, full])
    let large = CalculationRequest(.call(.add, [pair, .call(.sum, [full])]))
    #expect(throws: RequestError.cellBudget) { try large.requirements() }
    var deep = CalculationExpression.decimal("1")
    for _ in 0..<10 { deep = .call(.add, [deep, .decimal("1")]) }
    let request = CalculationRequest(deep)
    #expect(throws: RequestError.treeBudget) { try request.requirements() }
}
