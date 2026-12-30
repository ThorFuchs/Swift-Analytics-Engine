import Calculation

func probe() throws {
    let third = CalculationExpression.call(.divide, [.decimal("1"), .decimal("3")])
    let exact = CalculationRequest(.call(.multiply, [third, .decimal("3")]))
    let plan = try exact.requirements()
    precondition(plan.operations == [.divide, .multiply])
    for request in [CalculationRequest(third), CalculationRequest(third, halfEvenScale: 2), exact,
                    CalculationRequest(.decimal("9223372036854775809"))] {
        try printJSON(request.evaluate())
    }
    precondition(!CalculationOperation.allCases.map(\.rawValue).contains("sqrt"))
}
