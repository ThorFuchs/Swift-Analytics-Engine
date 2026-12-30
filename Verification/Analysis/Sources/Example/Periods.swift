import Calculation

func periods() throws {
    let input = InputReference(ref:"annual@1", column:"sales")
    let years = (2020...2022).map { Period($0) }
    do {
        _ = try PeriodSeries(input, periods:[years[0],years[2]], unit:"EUR", window:2).requirements()
        throw AnalysisError.invalidPlan
    } catch CalculationError.alignment {
        try printJSON(["gap": "alignment"])
    }
    for last in ["121","150"] {
        let rows = zip(years, ["100","110",last]).map { CalculationSnapshot.Row($0.id, decimal:$1) }
        let series = PeriodSeries(input,periods:years,unit:"EUR",window:2,cagr:.init(scale:6))
        let report = try series.evaluate(.init(columns:["annual@1":["sales":.init(unit:"EUR",rows:rows)]]))
        precondition(report.estimates[0].value == (last == "121" ? "10.000000" : "22.474487"))
        try printJSON(report)
    }
}
