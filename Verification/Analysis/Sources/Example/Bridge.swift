import Calculation

func sales(_ count: Int) -> CalculationSnapshot {
    let ids = ["standard", "premium"] + (2..<count).map { "extra\($0)" }
    func column(_ values: [String], _ unit: String) -> CalculationSnapshot.Column {
        .init(unit: unit, rows: ids.enumerated().map {
            .init($0.element, decimal: $0.offset < 2 ? values[$0.offset] : "1")
        })
    }
    return .init(columns: ["sales@1": [
        "q0": column(["80", "20"], "1"), "q1": column(["30", "90"], "1"),
        "p0": column(["10", "20"], "EUR"), "p1": column(["9", "19"], "EUR")
    ]])
}

func expandedBridge() throws {
    typealias E = CalculationExpression
    func ref(_ name: String) -> E { .reference(.init(ref: "sales@1", column: name)) }
    func stage(_ price: String, _ weights: String, _ units: String) -> E {
        .call(.multiply, [.call(.weightedMean, [ref(price), ref(weights)]), .call(.sum, [ref(units)])])
    }
    func diff(_ a: E, _ b: E) -> E { .call(.subtract, [a, b]) }
    let a = stage("p0", "q0", "q0"), b = stage("p0", "q0", "q1")
    let c = stage("p0", "q1", "q1"), d = stage("p1", "q1", "q1")
    let effects = E.call(.add, [.call(.add, [diff(b, a), diff(c, b)]), diff(d, c)])
    let request = CalculationRequest(diff(diff(d, a), effects))
    let plan = try request.requirements()
    precondition(plan.nodes == 55 && plan.references.count == 24)
    for count in [2, 6] {
        let residual = request.evaluate(snapshot: sales(count))
        switch residual {
        case .success(let value):
            precondition(count == 2 && value.value == "0" && value.cells == 48)
        case .failure(let failure):
            precondition(count == 6 && failure.error == .cellBudget && failure.cells == 0)
        }
        try printJSON(residual)
    }
    for (expression, expected) in zip([a,b,c,d], ["1200","1440","2100","1980"]) {
        guard case .success(let result) = CalculationRequest(expression).evaluate(snapshot: sales(2)),
              result.value == expected else { throw CalculationError.invalidRequest }
        try printJSON(result)
    }
}

func bridge() throws {
    func ref(_ name: String) -> InputReference { .init(ref: "sales@1", column: name) }
    let request = RevenueBridge(oldUnits: ref("q0"), newUnits: ref("q1"), oldPrice: ref("p0"),
                                newPrice: ref("p1"), currency: "EUR")
    try printJSON(request.requirements())
    for count in [2, 6] {
        let report = try request.evaluate(sales(count))
        precondition(report["residual"]?.value == "0.00" && report.cells == count * 4)
        if count == 2 {
            precondition(report["price"]?.value == "-120.00" && report["newAtOldMix"]?.value == "11.00")
            try printJSON(report)
        } else {
            try printJSON(report["residual"])
        }
    }
}
