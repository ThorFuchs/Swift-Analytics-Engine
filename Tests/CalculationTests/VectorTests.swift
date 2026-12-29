import Calculation
import Testing

extension CalculationResult {
    func successValue() throws -> CalculationValue {
        switch self {
        case .success(let value): return value
        case .failure(let failure): throw failure.error
        }
    }

    var failureValue: CalculationFailure? {
        guard case .failure(let failure) = self else { return nil }
        return failure
    }
}

private typealias Expr = CalculationExpression
private typealias Column = CalculationSnapshot.Column
private typealias Row = CalculationSnapshot.Row

private let prices = InputReference(ref: "orders@3", column: "price")
private let weights = InputReference(ref: "orders@3", column: "weight")
private let priceA = InputReference(ref: prices.ref, column: prices.column, row: "A")
private let priceColumn = Column(unit: "EUR", rows: [.init("A", decimal: "10.10"), .init("B", decimal: "15.30")])
private let weightColumn = Column(rows: [.init("A", decimal: "3"), .init("B", decimal: "1")])

@Test func orderedReadsKeepOneLineageEntryPerCell() throws {
    var mutable = ["price": priceColumn, "weight": weightColumn]
    let snapshot = CalculationSnapshot(columns: ["orders@3": mutable])
    mutable["price"] = Column(rows: [])
    let request = CalculationRequest(.call(.add, [
        .call(.weightedMean, [.reference(prices), .reference(weights)]),
        .call(.subtract, [.call(.sum, [.reference(prices)]), .reference(priceA)])
    ]))
    let requirements = try request.requirements()
    #expect(requirements.references == [prices, weights, prices, priceA])
    #expect(requirements.literalCells == 0)
    let result = try request.evaluate(snapshot: snapshot).successValue()
    #expect(result.value == "26.7" && result.unit == "EUR" && result.precision == .exact)
    #expect(result.nodes == 8 && result.cells == 7)
    #expect(result.operations == [.weightedMean, .sum, .subtract, .add])
    #expect(result.inputs == ["orders@3/A/price", "orders@3/B/price", "orders@3/A/weight", "orders@3/B/weight"])
    let mean = try CalculationRequest(.call(.mean, [.reference(prices)])).evaluate(snapshot: snapshot).successValue()
    #expect(mean.value == "12.7" && mean.unit == "EUR")
}

@Test func selectedNullAbsentEmptyAndZeroAreDistinct() throws {
    let request = CalculationRequest(.call(.sum, [.reference(prices)]))
    func evaluate(_ rows: [Row], unit: String = "EUR") -> CalculationResult {
        request.evaluate(snapshot: .init(columns: ["orders@3": ["price": .init(unit: unit, rows: rows)]]))
    }
    let missing = request.evaluate(snapshot: .init(columns: [:])).failureValue
    #expect(missing?.error == .inputDenied && missing?.cells == 0)
    let empty = evaluate([]).failureValue
    #expect(empty?.error == .inputDenied && empty?.cells == 0)
    let rows = [Row("A", decimal: "0"), Row("B", decimal: nil), Row("C", decimal: "1e2")]
    let null = evaluate(rows).failureValue
    #expect(null?.error == .missingValue && null?.cells == 2 && null?.nodes == 2)
    let snapshot = CalculationSnapshot(columns: ["orders@3": ["price": .init(unit: "EUR", rows: rows)]])
    let zero = try CalculationRequest(.reference(priceA)).evaluate(snapshot: snapshot).successValue()
    #expect(zero.value == "0" && zero.cells == 1 && zero.inputs == ["orders@3/A/price"])
    let denied = InputReference(ref: prices.ref, column: prices.column, row: "D")
    #expect(CalculationRequest(.reference(denied)).evaluate(snapshot: snapshot).failureValue?.error == .inputDenied)
    #expect(evaluate([rows[2]]).failureValue?.error == .invalidDecimal)
    #expect(evaluate([rows[0]], unit: "").failureValue?.error == .invalidUnit)
    #expect(try evaluate([rows[0]]).successValue().value == "0")
    #expect(evaluate([rows[0], rows[0]]).failureValue?.error == .invalidReference)
    for id in ["", "A/B", "2", String(repeating: "r", count: 49)] {
        #expect(evaluate([Row(id, decimal: "1")]).failureValue?.error == .invalidReference)
    }
}

@Test func vectorsAndScalarsAreNeverInterchangeable() throws {
    let snapshot = CalculationSnapshot(columns: ["orders@3": ["price": .init(rows: [.init("A", decimal: "4")])]])
    let vector = CalculationRequest(.reference(prices)).evaluate(snapshot: snapshot).failureValue
    #expect(vector?.error == .expectedScalar && vector?.cells == 1)
    let scalar = CalculationRequest(.call(.mean, [.reference(priceA)])).evaluate(snapshot: snapshot).failureValue
    #expect(scalar?.error == .expectedVector && scalar?.cells == 1)
    let singleton = CalculationRequest(.call(.mean, [.reference(prices)]))
    #expect(try singleton.evaluate(snapshot: snapshot).successValue().value == "4")
    let wrong = CalculationRequest(.call(.add, [.vector(["1"]), .vector(["2"])]))
    #expect(wrong.evaluate().failureValue?.error == .expectedScalar)
    #expect(wrong.evaluate().failureValue?.cells == 2)
}

@Test func weightedMeanChecksOrderedIdentityAndUnits() throws {
    func run(_ column: Column, ref: String = "orders@3") -> CalculationResult {
        var columns = ["orders@3": ["price": priceColumn]]
        columns[ref, default: [:]]["weight"] = column
        let other = InputReference(ref: ref, column: "weight")
        return CalculationRequest(.call(.weightedMean, [.reference(prices), .reference(other)]))
            .evaluate(snapshot: .init(columns: columns))
    }
    let result = try run(weightColumn).successValue()
    #expect(result.value == "11.4" && result.unit == "EUR" && result.cells == 4)
    #expect(run(.init(rows: weightColumn.rows.reversed())).failureValue?.error == .alignment)
    #expect(run(.init(rows: [.init("A", decimal: "1"), .init("C", decimal: "1")])).failureValue?.error == .alignment)
    #expect(run(weightColumn, ref: "orders@4").failureValue?.error == .alignment)
    #expect(run(.init(unit: "kg", rows: weightColumn.rows)).failureValue?.error == .invalidWeights)
    #expect(run(.init(rows: [.init("A", decimal: "1")])).failureValue?.error == .lengthMismatch)
    let mixed = CalculationRequest(.call(.weightedMean, [.reference(prices), .vector(["1", "2"])]))
    let snapshot = CalculationSnapshot(columns: ["orders@3": ["price": priceColumn]])
    #expect(mixed.evaluate(snapshot: snapshot).failureValue?.error == .alignment)
}

@Test func aggregatePrecisionAndWeights() throws {
    func weighted(_ weights: [String]) -> Expr {
        .call(.weightedMean, [.vector(["0", "1"]), .vector(weights)])
    }
    for weights in [["-0", "0"], ["-1", "2"], ["2", "-0.00000000000001"]] {
        #expect(CalculationRequest(weighted(weights)).evaluate().failureValue?.error == .invalidWeights)
    }
    let one = try CalculationRequest(weighted(["-0.00", "1"])).evaluate().successValue()
    #expect(one.value == "1" && one.precision == .exact)
    let large = CalculationRequest(.call(.sum, [.vector(["9223372036854775809", "0.01", "-0.02"])]))
    #expect(try large.evaluate().successValue().value == "9223372036854775808.99")
    for third in [weighted(["2", "1"]), Expr.call(.mean, [.vector(["0", "0", "1"])])] {
        #expect(CalculationRequest(third).evaluate().failureValue?.error == .roundingRequired)
        let rounded = try CalculationRequest(third, halfEvenScale: 2).evaluate().successValue()
        #expect(rounded.value == "0.33" && rounded.precision == .rounded)
        let cancel = CalculationRequest(.call(.multiply, [third, .decimal("3")]), halfEvenScale: 2)
        let result = try cancel.evaluate().successValue()
        #expect(result.value == "1.00" && result.precision == .exact)
    }
}

@Test func columnAndCombinedBounds() throws {
    func snapshot(_ count: Int) -> CalculationSnapshot {
        let rows = (0..<count).map { Row("r\($0)", decimal: "1") }
        return .init(columns: ["orders@3": ["price": Column(rows: rows)]])
    }
    let sum = Expr.call(.sum, [.reference(prices)])
    let twice = CalculationRequest(.call(.add, [sum, sum]))
    for count in 63...64 {
        let result = try twice.evaluate(snapshot: snapshot(count)).successValue()
        #expect(result.cells == 2 * count && result.inputs.count == count)
        #expect(result.value == String(2 * count))
    }
    #expect(twice.evaluate(snapshot: snapshot(65)).failureValue?.error == .vectorSize)
    let selected = Expr.reference(.init(ref: prices.ref, column: prices.column, row: "r0"))
    for total in 127...129 {
        let literal = Expr.call(.sum, [.vector(Array(repeating: "1", count: total - 65))])
        let combined = CalculationRequest(.call(.add, [sum, .call(.add, [literal, selected])]))
        let result = combined.evaluate(snapshot: snapshot(64))
        if total > 128 {
            let failure = try #require(result.failureValue)
            #expect(failure.error == .cellBudget && failure.cells == 0 && failure.nodes == 0)
        } else {
            let output = try result.successValue()
            #expect(output.cells == total && output.inputs.count == 64 && output.value == String(total))
        }
    }
}

@Test func repeatedColumnAndRowShareLineageButExhaustTheReadBudget() throws {
    let rows = (0..<64).map { Row("r\($0)", decimal: "1") }
    let snapshot = CalculationSnapshot(columns: [prices.ref: [prices.column: Column(rows: rows)]])
    let sum = Expr.call(.sum, [.reference(prices)])
    let twice = Expr.call(.add, [sum, sum])
    let result = try CalculationRequest(twice).evaluate(snapshot: snapshot).successValue()
    #expect(result.cells == 128 && result.value == "128")
    #expect(result.inputs == rows.map { "orders@3/\($0.id)/price" })

    let first = InputReference(ref: prices.ref, column: prices.column, row: "r0")
    let request = CalculationRequest(.call(.add, [twice, .reference(first)]))
    let plan = try request.requirements()
    #expect(plan.literalCells == 0 && plan.references == [prices, prices, first])
    let failure = try #require(request.evaluate(snapshot: snapshot).failureValue)
    #expect(failure.error == .cellBudget && failure.nodes == 0 && failure.cells == 0)
}
