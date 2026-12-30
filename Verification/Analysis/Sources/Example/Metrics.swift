import Calculation

func metrics() throws {
    let current = InputReference(ref: "rates@2", column: "bp", row: "A")
    let prior = InputReference(ref: "rates@1", column: "bp", row: "A")
    let comparison = BusinessComparison("retention", basis: .time, current: current, baseline: prior,
                                         unit: "bp", metrics: [.absolute, .points, .growth])
    let plan = try comparison.requirements()
    try printJSON(plan)
    let allowed: Set<InputReference> = [current, prior]
    guard Set(plan.references).isSubset(of: allowed) else { throw CalculationError.inputDenied }
    let snapshot = CalculationSnapshot(columns: [
        "rates@1": ["bp": .init(unit: "bp", rows: [.init("A", decimal: "4500")])],
        "rates@2": ["bp": .init(unit: "bp", rows: [.init("A", decimal: "7000")])]
    ])
    let report = try comparison.evaluate(snapshot)
    precondition(report["growth"]?.value == "55.56" && report["points"]?.value == "25.00")
    try printJSON(report)
    try printJSON(report.affected(by: "rates@1/A/bp"))
}
