import Calculation
import Testing

private typealias Expr = CalculationExpression
private typealias Cells = [InputReference: CalculationCell]

private func value(_ expr: Expr, scale: Int? = nil, cells: Cells = [:]) throws -> CalculationValue {
    let result = CalculationRequest(expr, halfEvenScale: scale).evaluate(cells: cells)
    switch result {
    case .success(let value): return value
    case .failure(let failure): throw failure.error
    }
}

private func failure(_ expr: Expr, cells: Cells = [:]) throws -> CalculationFailure {
    let result = CalculationRequest(expr).evaluate(cells: cells)
    guard case .failure(let error) = result else {
        Issue.record("Unexpected success")
        throw CalculationError.invalidRequest
    }
    return error
}

private func ratio(_ a: String, _ b: String) -> Expr { .call(.divide, [.decimal(a), .decimal(b)]) }

@Test func exactScalarExamples() throws {
    let sum = try value(.call(.add, [.decimal("0.1"), .decimal("0.2")]))
    #expect(sum.value == "0.3" && sum.precision == .exact && sum.unit == "1")
    #expect(sum.operations == [.add] && sum.inputs.isEmpty && sum.nodes == 3 && sum.cells == 0)
    #expect(try value(.call(.add, [.decimal("9223372036854775808"), .decimal("1")])).value == "9223372036854775809")
    #expect(try value(.decimal("-0.0000")).value == "0")
    #expect(try value(ratio("-3.00", "-2.0")).value == "1.5")
    #expect(try value(ratio("1", "-2")).value == "-0.5")
    #expect(try value(.call(.subtract, [.decimal("-12"), .decimal("-15")])).value == "3")
    #expect(try failure(ratio("0", "-0.00")).error == .divisionByZero)
    #expect(try failure(ratio("1", "3")).error == .roundingRequired)
    let cancel = Expr.call(.multiply, [ratio("1", "3"), .decimal("3")])
    #expect(try value(cancel).value == "1")
    let padded = try value(cancel, scale: 2)
    #expect(padded.value == "1.00" && padded.precision == .exact)
    let max = Expr.decimal("999999999999999999999999.99999999999999")
    let square = Expr.call(.multiply, [max, max])
    #expect(try value(square).value == "999999999999999999999999999999999999980000000000.0000000000000000000000000001")
    #expect(try value(.call(.divide, [square, max])).value == "999999999999999999999999.99999999999999")
}

@Test func halfEvenOnlyAtDisplay() throws {
    for (a, b, scale, expected) in [
        ("1", "8", 2, "0.12"), ("-3", "8", 2, "-0.38"), ("-1", "8", 2, "-0.12"),
        ("-1", "200", 2, "0.00"), ("1", "3", 12, "0.333333333333"),
        ("-1", "2", 0, "0"), ("3", "2", 0, "2"), ("-5", "2", 0, "-2"),
        ("1999", "200", 2, "10.00"), ("-2", "3", 1, "-0.7")
    ] {
        let result = try value(ratio(a, b), scale: scale)
        #expect(result.value == expected && result.precision == .rounded)
    }
    let exact = try value(.decimal("1.20"), scale: 3)
    #expect(exact.value == "1.200" && exact.precision == .exact)
}

@Test func snapshotCountsAndUnits() throws {
    let a = InputReference(ref: "orders@3", column: "price", row: "A")
    let b = InputReference(ref: "orders@3", column: "price", row: "B")
    let column = InputReference(ref: a.ref, column: a.column)
    let cells: Cells = [a: .init(decimal: "10.10", unit: "EUR"), b: .init(decimal: "15.30", unit: "EUR")]
    let difference = Expr.call(.subtract, [.reference(b), .reference(a)])
    let expr = Expr.call(.divide, [difference, .reference(a)])
    let result = try value(expr, scale: 2, cells: cells)
    #expect(result.inputs == ["orders@3/B/price", "orders@3/A/price"])
    #expect(result.cells == 3 && result.nodes == 5 && result.operations == [.subtract, .divide])
    #expect(result.value == "0.51" && result.unit == "1")
    #expect(try value(.call(.multiply, [.decimal("2"), .reference(a)]), cells: cells).unit == "EUR")
    #expect(try value(.call(.divide, [.reference(b), .decimal("2")]), cells: cells).unit == "EUR")
    for op in [CalculationOperation.add, .subtract, .divide] {
        #expect(try failure(.call(op, [.decimal("1"), .reference(a)]), cells: cells).error == .unitMismatch)
    }
    #expect(try failure(.call(.multiply, [.reference(a), .reference(b)]), cells: cells).error == .unitMismatch)
    #expect(try failure(.reference(column), cells: cells).error == .expectedScalar)
    #expect(try failure(.reference(a), cells: [column: .init(decimal: "1")]).error == .inputDenied)
    let missing = try failure(.reference(a))
    #expect(missing.error == .inputDenied && missing.cells == 0 && missing.nodes == 1)
    let null = try failure(.reference(a), cells: [a: .init(decimal: nil)])
    #expect(null.error == .missingValue && null.cells == 1)
    #expect(try value(.reference(a), cells: [a: .init(decimal: "0")]).value == "0")
    #expect(try failure(.reference(a), cells: [a: .init(decimal: "1e2")]).error == .invalidDecimal)
    for count in [0, 1, 127, 128, 129] {
        let unit = String(repeating: "u", count: count)
        let snapshot: Cells = [a: .init(decimal: "1", unit: unit)]
        if count == 0 || count > 128 {
            #expect(try failure(.reference(a), cells: snapshot).error == .invalidUnit)
        } else {
            #expect(try value(.reference(a), cells: snapshot).unit == unit)
        }
    }
}

@Test func combinedBudgetIncludesRepeatedResolvedCells() throws {
    let key = InputReference(ref: "x", column: "y", row: "z")
    let repeats = Expr.call(.add, [.reference(key), .reference(key)])
    let snapshot: Cells = [key: .init(decimal: "0")]
    let full = Expr.vector(Array(repeating: "0", count: 64))
    for total in 127...129 {
        let rest = Expr.vector(Array(repeating: "1", count: total - 66))
        let pair = Expr.call(.add, [.call(.sum, [full]), .call(.sum, [rest])])
        let combined = Expr.call(.add, [pair, repeats])
        let literals = Expr.call(.add, [pair, .call(.sum, [.vector(["1", "2"])])])
        if total > 128 {
            #expect(try failure(combined, cells: snapshot).error == .cellBudget)
            #expect(try failure(literals).error == .cellBudget)
        } else {
            #expect(try value(combined, cells: snapshot).cells == total)
            #expect(try value(literals).cells == total)
        }
    }
    #expect(try failure(full).error == .expectedScalar)
}

private func product(_ factors: [Expr]) -> Expr {
    guard factors.count > 1 else { return factors[0] }
    let middle = factors.count / 2
    return .call(.multiply, [product(Array(factors.prefix(middle))), product(Array(factors.dropFirst(middle)))])
}

@Test func outputLimits() throws {
    for digits in 127...129 {
        let factor = Expr.decimal("1" + String(repeating: "0", count: 23))
        let last = Expr.decimal("1" + String(repeating: "0", count: digits - 1 - 5 * 23))
        let expr = product(Array(repeating: factor, count: 5) + [last])
        if digits > 128 { #expect(try failure(expr).error == .outputLimit) }
        else { #expect(try value(expr).value == "1" + String(repeating: "0", count: digits - 1)) }
    }
    for length in 129...131 {
        // With a sign, point and one decimal place the integral part has length - 3 digits.
        let factor = Expr.decimal("1" + String(repeating: "0", count: 23))
        let last = Expr.decimal("-1" + String(repeating: "0", count: length - 4 - 5 * 23))
        let expr = product(Array(repeating: factor, count: 5) + [last])
        if length > 130 {
            #expect(throws: CalculationError.outputLimit) { try value(expr, scale: 1) }
        } else {
            let result = try value(expr, scale: 1)
            #expect(result.value.count == length && result.value.hasPrefix("-1") && result.value.hasSuffix(".0"))
        }
    }
    for scale in 95...97 {
        let factor = Expr.decimal("0.00000000000001")
        let last = Expr.decimal("0." + String(repeating: "0", count: scale - 85) + "1")
        let expr = product(Array(repeating: factor, count: 6) + [last])
        if scale > 96 { #expect(try failure(expr).error == .outputLimit) }
        else { #expect(try value(expr).value == "0." + String(repeating: "0", count: scale - 1) + "1") }
        #expect(try value(expr, scale: 2).value == "0.00")
    }
}

@Test func numeratorAndDenominatorLimitsBeforeReduction() throws {
    // All coefficients are coprime to ten. The product of 27 such coefficients
    // has exactly the sum of their digit counts, even before reduction.
    let max = Expr.decimal("999999999999999999999999.99999999999999")
    for digits in 1023...1025 {
        let last = Expr.decimal(String(repeating: "9", count: digits - 26 * 38 - 14) + ".99999999999999")
        let left = product(Array(repeating: max, count: 13))
        let right = product(Array(repeating: max, count: 13) + [last])
        let large = Expr.call(.multiply, [left, right])
        let tiny = Expr.call(.multiply, [.call(.divide, [.decimal("1"), left]),
                                         .call(.divide, [.decimal("1"), right])])
        // An oversized display can still be an exact intermediate. A zero
        // factor must not let an oversized intermediate bypass validation.
        let cancelled = Expr.call(.multiply, [large, .decimal("0")])
        if digits > 1024 {
            #expect(try failure(cancelled).error == .numericLimit)
            #expect(try failure(large).error == .numericLimit)
            #expect(try failure(tiny).error == .numericLimit)
        } else {
            #expect(try failure(large).error == .outputLimit)
            let zero = try value(cancelled)
            #expect(zero.value == "0" && zero.precision == .exact)
            let rounded = try value(tiny, scale: 0)
            #expect(rounded.value == "0" && rounded.precision == .rounded)
        }
    }
}

@Test func limitAppliesEvenIfTheNextReductionWouldFit() throws {
    // 26 x 38 + 14 = 1002 numerator digits. Multiplying by 10^23 would
    // cancel against the denominator, but first produces 1025 digits.
    let max = Expr.decimal("999999999999999999999999.99999999999999")
    let fraction = product(Array(repeating: max, count: 26) + [.decimal("0.99999999999999")])
    let expr = Expr.call(.multiply, [fraction, .decimal("100000000000000000000000")])
    #expect(try failure(expr).error == .numericLimit)
}

@Test func exactSignedOutputAtBothDisplayLimits() throws {
    // -(10^31 + 10^-96) uses 128 digits and 130 characters without padding.
    let fraction = product(Array(repeating: Expr.decimal("0.000000000001"), count: 8))
    func negative(_ exponent: Int) -> Expr {
        let factor = Expr.decimal("-1" + String(repeating: "0", count: exponent - 16))
        return .call(.subtract, [product([factor, .decimal("10000000000000000")]), fraction])
    }
    let result = try value(negative(31))
    let expected = "-1" + String(repeating: "0", count: 31) + "." + String(repeating: "0", count: 95) + "1"
    #expect(result.value == expected && result.precision == .exact)
    #expect(result.value.utf8.count == 130)
    #expect(try failure(negative(32)).error == .outputLimit)
}

@Test func roundingCanCarryPastTheLastOutputDigit() throws {
    let power = product(Array(repeating: Expr.decimal("10000000000000000"), count: 8))
    // 10^128 - 0.6 rounds down to 128 nines. The tie carries to 129 digits.
    let below = Expr.call(.subtract, [power, .decimal("0.6")])
    let tie = Expr.call(.subtract, [power, .decimal("0.5")])
    let result = try value(below, scale: 0)
    #expect(result.value == String(repeating: "9", count: 128) && result.precision == .rounded)
    #expect(throws: CalculationError.outputLimit) { try value(tie, scale: 0) }
}
