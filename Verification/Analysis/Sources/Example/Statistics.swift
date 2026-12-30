import Calculation

func statistics() throws {
    let x = InputReference(ref:"batch@1", column:"duration")
    let y = InputReference(ref:"batch@1", column:"distance")
    func column(_ values: [String], _ unit: String) -> CalculationSnapshot.Column {
        .init(unit:unit, rows:values.enumerated().map { .init("row\($0.offset)",decimal:$0.element) })
    }
    let solo = Statistics(x,unit:"s", roots:.init(scale:6))
    let example = try solo.evaluate(.init(columns:["batch@1":["duration":column(["1","2","2","5"],"s")]]))
    precondition(example.analysis["sampleVariance"]?.value == "3.00")
    precondition(example.analysis["populationVariance"]?.value == "2.25")
    try printJSON(example)
    let pair = Statistics(x,unit:"s",paired:y,pairedUnit:"m",roots:.init(scale:6))
    for values in [["6","4","2"],["1","2","4"]] {
        let report = try pair.evaluate(.init(columns:["batch@1":[
            "duration":column(["1","2","3"],"s"), "distance":column(values,"m")]]))
        precondition(report.estimates.last?.value == (values[0] == "6" ? "-1.000000" : "0.981981"))
        try printJSON(report)
    }
}
