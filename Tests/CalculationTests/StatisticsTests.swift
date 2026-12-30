import Calculation
import Testing

private func stats(_ x: [String?], _ y: [String?]? = nil) throws -> NumericalReport {
    var columns = ["x":column(x,"EUR")]
    if let y { columns["y"] = column(y,"EUR") }
    return try Statistics(ref("x"),unit:"EUR",paired:y == nil ? nil : ref("y"),
                          pairedUnit:"EUR",roots:.init(scale:6)).evaluate(data(columns))
}

@Test func descriptiveConventionsAndStableTies() throws {
    let report = try stats(["1","2","2","5"])
    let r = report.analysis
    let expected = ["count":"4","mean":"2.50","median":"2.00","minimum":"1.00","maximum":"5.00",
                    "range":"4.00","quantile.0":"1.75","quantile.1":"2.75",
                    "populationVariance":"2.25","sampleVariance":"3.00"]
    for (id, value) in expected { #expect(r[id]?.value == value && r[id]?.cells == 4) }
    #expect(r["median"]?.assumptions["left"] == "r1" && r["median"]?.assumptions["right"] == "r2")
    #expect(r["sampleVariance"]?.unit == "(EUR)²")
    #expect(report.estimates[0].value == "1.500000" && report.estimates[0].precision == .exact)
    #expect(report.estimates[1].value == "1.732051" && report.estimates[1].precision == .approximate)
    let endpoints = try Statistics(ref("x"),unit:"1",probabilities:["0","1"])
        .evaluate(data(["x":column(["2","0","1"])]))
    #expect(endpoints.analysis["quantile.0"]?.value == "0.00")
    #expect(endpoints.analysis["quantile.1"]?.value == "2.00")
}

@Test func pairedConventions() throws {
    let r = try stats(["1","2","3"],["6","4","2"])
    #expect(r.analysis["sampleCovariance"]?.value == "-2.00" && r.analysis["sampleCovariance"]?.cells == 6)
    #expect(r.estimates.last?.value == "-1.000000" && r.estimates.last?.precision == .exact)
    // Centered sums 2, 14/3 and 3 give r² = 27/28.
    let other = try stats(["1","2","3"],["1","2","4"])
    #expect(other.estimates.last?.value == "0.981981" && other.estimates.last?.precision == .approximate)
    let constant = try stats(["0","0"],["3","1"])
    #expect(constant.analysis["pearson"]?.undefined == .zeroVariance)
    let single = try stats(["0"])
    #expect(single.analysis["populationVariance"]?.value == "0.00")
    #expect(single.analysis["sampleVariance"]?.undefined == .insufficientSample)
}

@Test func statisticsLimits() throws {
    #expect(throws: CalculationError.inputDenied) { try stats([]) }
    #expect(throws: CalculationError.missingValue) { try stats(["0",nil]) }
    for p in ["-0.1","1.01"] {
        #expect(throws: AnalysisError.domain) { try Statistics(ref("x"),unit:"1",probabilities:[p]).requirements() }
    }
    #expect(throws: CalculationError.alignment) {
        try Statistics(ref("x"),unit:"1",paired:ref("y")).evaluate(data([
            "x":column(["1","2"]), "y":column(["1","2"],ids:["r1","r0"])]))
    }
    #expect(throws: AnalysisError.workLimit) {
        try Statistics(ref("x"),unit:"1",probabilities:Array(repeating:"0",count:17)).requirements()
    }
    let full = (1...64).reversed().map { String($0) }
    let s = Statistics(ref("x"),unit:"1",paired:ref("y"),probabilities:Array(repeating:"0.5",count:16))
    let max = try s.evaluate(data(["x":column(full),"y":column(full)])).analysis
    #expect(max.cells == 128 && max.operations <= max.plan.maxOperations)
    #expect(throws: CalculationError.vectorSize) { try stats(full + ["1"]) }
}
