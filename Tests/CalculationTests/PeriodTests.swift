import Calculation
import Testing

private let years = (2020...2022).map { Period($0) }

private func series(_ periods: [Period], _ values: [String?], window: Int = 2,
                    cagr: SearchPolicy? = nil) throws -> NumericalReport {
    let request = PeriodSeries(ref("y"), periods: periods, unit:"EUR", window: window, cagr:cagr)
    return try request.evaluate(data(["y": column(values,"EUR",ids: periods.map(\.id))]))
}

@Test func annualMetricsAndCAGR() throws {
    let r = try series(years,["100","110","121"],cagr:.init(scale:6))
    let v = r.analysis
    #expect(v["previous.y2021year1"]?.value == "10.00" && v["previous.y2022year1"]?.value == "10.00")
    #expect(v["index.y2022year1"]?.value == "121.00" && v["slope"]?.value == "10.50")
    let mean = "mean.y2022year1"
    #expect(v[mean]?.value == "115.50" && v[mean]?.cells == 2)
    #expect(!v.affected(by:"case@1/y2020year1/y").contains(mean))
    #expect(try series(years,["50","110","121"]).analysis[mean]?.value == "115.50")
    #expect(r.estimates[0].value == "10.000000" && r.estimates[0].precision == .exact)
    let growth = try series(years,["100","110","150"],cagr:.init(scale:6)).estimates[0]
    #expect(growth.value == "22.474487" && growth.precision == .approximate && growth.cells == 2)
}

@Test func priorYearUsesComparableSlot() throws {
    for f in [Frequency.monthly,.quarterly] {
        let periods = (1...f.rawValue).map { Period(2020,f,slot:$0) } + [Period(2021,f)]
        var amounts = Array(repeating:"1", count:f.rawValue + 1)
        amounts[0] = "100"
        amounts[f.rawValue] = "120"
        let report = try series(periods,amounts).analysis
        let last = periods[f.rawValue].id
        #expect(report["yearOverYear." + last]?.value == "20.00")
        #expect(report["previous." + last]?.value == "11900.00")
    }
}

@Test func calendarAndWindowFailures() throws {
    for list in [[years[0],years[2]], [years[1],years[1]], [years[2],years[1]]] {
        #expect(throws: CalculationError.alignment) { try series(list,["1","2"]) }
    }
    #expect(throws: AnalysisError.invalidPlan) { try series([years[0],Period(2021,.monthly)],["1","2"]) }
    #expect(throws: AnalysisError.invalidPlan) { try series(years,["1","2","3"],window:4) }
    #expect(throws: CalculationError.missingValue) { try series(years,["1",nil,"3"]) }
    let zero = try series(years,["0","1","2"],cagr:.init()).analysis
    #expect(zero["previous.y2021year1"]?.undefined == .zeroBase && zero["cagr"]?.undefined == .invalidEndpoints)
    let sixtyFour = (1900...1963).map { Period($0) }
    #expect(try series(sixtyFour,Array(repeating:"1",count:64),window:32).analysis.cells == 64)
    #expect(throws: AnalysisError.workLimit) { try series(sixtyFour + [Period(1964)],[]) }
}
