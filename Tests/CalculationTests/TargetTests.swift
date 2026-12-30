import Calculation
import Testing

private func goal(_ target: String = "0", _ step: String = "1") -> LinearTarget {
    LinearTarget(.operating(model), target: .init(decimal: target, unit:"EUR"), lower:"0",
                 upper:"200", threshold:.atLeast(step: step))
}

@Test func exactAndWholeTargets() throws {
    #expect(try goal().evaluate(operating())["solution"]?.value == "75.00")
    #expect(try goal("100").evaluate(operating())["solution"]?.value == "100.00")
    let result = try goal().evaluate(operating("301"))
    #expect(result["solution"]?.value == "75.25" && result["residual"]?.value == "0.00")
    #expect(result["threshold"]?.value == "76.00" && result["thresholdAchieved"]?.value == "3.00")
    #expect(result["neighbor"]?.value == "75.00" && result["neighborAchieved"]?.value == "-1.00")
    let sweep = Scenarios(model, .grid(.init(model.units, [units(75),units(76)]),nil), editable:[model.units])
    let forward = try sweep.evaluate(operating("301"))
    #expect(forward["r0"]?.value == result["neighborAchieved"]?.value)
    #expect(forward["r1"]?.value == result["thresholdAchieved"]?.value)
    #expect(try goal().evaluate(operating("0"))["threshold"]?.value == "0.00")
    for p in ["5","6"] {
        #expect(try goal().evaluate(operating(price:p))["threshold"]?.undefined == .unreachable)
    }
    for step in ["0","-1"] {
        #expect(throws: AnalysisError.domain) { try goal("0", step).requirements() }
    }
}

@Test func blendAndDecreasingSlope() throws {
    let a = ref("a","r0"), b = ref("b","r0")
    func inputs(_ x: String, _ y: String) -> CalculationSnapshot {
        data(["a":column([x],"EUR"), "b":column([y],"EUR")])
    }
    let blend = LinearModel.blend(low:a, high:b, unit:"EUR")
    let target = CalculationCell(decimal:"12", unit:"EUR")
    let request = LinearTarget(blend, target:target, lower:"0", upper:"1")
    #expect(try request.evaluate(inputs("9","19"))["solution"]?.value == "0.30")
    #expect(try request.evaluate(inputs("12","12"))["solution"]?.undefined == .infinitelyMany)
    for high in ["9","11"] {
        #expect(try request.evaluate(inputs("9",high))["solution"]?.undefined == .unreachable)
    }
    let decreasing = LinearTarget(.coefficients(slope:a, intercept:b, unit:"EUR"), target:target,
                                  lower:"1", upper:"20", threshold:.atLeast(step:"2"))
    let r = try decreasing.evaluate(inputs("-2","20"))
    #expect(r["solution"]?.value == "4.00" && r["feasibleMax"]?.value == "3.00")
    #expect(r["neighbor"]?.value == "5.00" && r["neighborAchieved"]?.value == "10.00")
    #expect(throws: AnalysisError.domain) {
        try LinearTarget(blend, target:target, lower:"1", upper:"0").requirements()
    }
    #expect(throws: CalculationError.unitMismatch) {
        try LinearTarget(blend, target:.init(decimal:"0"), lower:"0", upper:"1").requirements()
    }
}
