@testable import Calculation
import Testing

let model = OperatingModel(price: ref("p","r0"), cost: ref("c","r0"), units: ref("u","r0"),
                           fixed: ref("f","r0"), currency: "EUR")
func operating(_ fixed: String = "300", price: String = "10") -> CalculationSnapshot {
    data(["p": column([price],"EUR"), "c": column(["6"],"EUR"),
          "u": column(["100"]), "f": column([fixed],"EUR")])
}
func units(_ n: Int) -> CalculationCell { .init(decimal: String(n)) }

@Test func stableScenarioTable() throws {
    let prices = ScenarioAxis(model.price, ["9","10","11"].map { .init(decimal: $0, unit: "EUR") })
    let amounts = ScenarioAxis(model.units, [units(80),units(120)])
    let grid = Scenarios(model, .grid(prices, amounts), editable: [model.units,model.price], scale: 0)
    let snapshot = operating()
    let r = try grid.evaluate(snapshot)
    // Issue #8 lists zero at 120 units. The stated model instead breaks even at 100.
    #expect(r["r0c1"]?.value == String((9 - 6) * 120 - 300))
    let zero = try Scenarios(model, .named([]), editable: [], scale: 0).evaluate(operating(price: "9"))
    #expect(zero["base"]?.value == "0")
    #expect(r.results.compactMap(\.value) == ["100","-60","-160","60","-40","20","-80","180","80","100","0","300","200"])
    #expect(r["r0c0"]?.inputs == ["case@1/r0/c","case@1/r0/f"])
    #expect(r["r0c0.delta"]?.cells == 4 && r["r0c0"]?.assumptions.count == 2)
    let standalone = try Scenarios(model, .named([]), editable: [], scale: 0).evaluate(snapshot)
    #expect(try grid.evaluate(snapshot)["base"]?.value == standalone["base"]?.value)
    let sweep = try Scenarios(model, .grid(amounts,nil), editable: [model.units], scale: 0).evaluate(snapshot)
    #expect(sweep["r0"]?.value == "20" && sweep["r1"]?.value == "180")
}

@Test func gridValidation() throws {
    #expect(throws: AnalysisError.workLimit) { try Scenarios.cardinality(Int.max, 2) }
    let axis = ScenarioAxis(model.units, [units(1)])
    func sweep(_ values: [CalculationCell]) -> Scenarios {
        Scenarios(model, .grid(.init(model.units, values),nil), editable: [model.units])
    }
    let full = try sweep((1...64).map(units)).evaluate(operating())
    #expect(full.operations == 259 && full.operations == full.plan.maxOperations)
    #expect(throws: AnalysisError.workLimit) { try sweep((1...65).map(units)).requirements() }
    #expect(throws: AnalysisError.invalidPlan) { try sweep([units(1), .init(decimal: "1.0")]).requirements() }
    #expect(throws: AnalysisError.invalidPlan) {
        try Scenarios(model, .grid(axis,axis), editable: [model.units]).requirements()
    }
    #expect(throws: CalculationError.unitMismatch) { try sweep([.init(decimal: "1", unit:"EUR")]).requirements() }
    #expect(throws: CalculationError.inputDenied) { try sweep([units(1)]).evaluate(data([:])) }
    for key in [model.fixed, ref("unknown")] {
        #expect(throws: CalculationError.inputDenied) {
            try Scenarios(model, .named([Scenario("case", [key: units(1)])]), editable: [model.units]).requirements()
        }
    }
}
