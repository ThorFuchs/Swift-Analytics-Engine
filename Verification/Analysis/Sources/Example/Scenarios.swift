import Calculation

let operatingModel: OperatingModel = {
    func input(_ column: String) -> InputReference { .init(ref: "shop@1", column: column, row: "item") }
    return OperatingModel(price: input("price"), cost: input("cost"), units: input("units"),
                          fixed: input("fixed"), currency: "EUR")
}()

func shop(_ fixed: String) -> CalculationSnapshot {
    func eur(_ x: String) -> CalculationSnapshot.Column { .init(unit: "EUR", rows: [.init("item",decimal:x)]) }
    return .init(columns:["shop@1":["price":eur("10"), "cost":eur("6"), "fixed":eur(fixed),
                                   "units":.init(rows:[.init("item",decimal:"100")])]])
}

func scenarios() throws {
    let m = operatingModel
    let prices = ScenarioAxis(m.price, ["9","10","11"].map { .init(decimal:$0, unit:"EUR") })
    let volumes = ScenarioAxis(m.units, [.init(decimal:"80"), .init(decimal:"120")])
    let named = [Scenario("downside", [m.units: volumes.values[0]]),
                 Scenario("upside", [m.units: volumes.values[1]])]
    for table in [ScenarioTable.named(named), .grid(volumes,nil), .grid(prices,volumes)] {
        let request = Scenarios(m, table, editable: [m.price,m.units], scale: 0)
        let report = try request.evaluate(shop("300"))
        precondition(report["base"]?.value == "100")
        if report["downside"] != nil {
            precondition(report["downside"]?.value == "20" && report["upside"]?.value == "180")
        }
        try printJSON(report)
    }
}
