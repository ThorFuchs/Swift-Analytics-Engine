import Calculation

func targets() throws {
    let plan = LinearTarget(.operating(operatingModel), target: .init(decimal: "0", unit: "EUR"),
                            lower: "0", upper: "200", threshold: .atLeast(step: "1"))
    let report = try plan.evaluate(shop("301"))
    precondition(report["solution"]?.value == "75.25" && report["threshold"]?.value == "76.00")
    try printJSON(report)
    let low = InputReference(ref: "sales@1", column: "p1", row: "standard")
    let high = InputReference(ref: "sales@1", column: "p1", row: "premium")
    let mix = LinearTarget(.blend(low: low, high: high, unit: "EUR"),
                           target: .init(decimal: "12", unit: "EUR"), lower: "0", upper: "1")
    try printJSON(mix.evaluate(sales(2)))
}
