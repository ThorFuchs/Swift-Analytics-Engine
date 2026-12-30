import Calculation
import Testing

let firstQuarter = OperatingPeriod("trial@1", scope: "trial", start: 20250101, days: 90)
let secondQuarter = OperatingPeriod("trial@2", scope: "trial", start: 20250401, days: 90)
typealias OperatingTable = [String:CalculationSnapshot.Column]

func observed(_ text: String?, _ unit: String = "EUR") -> CalculationSnapshot.Column {
    .init(unit: unit, rows: [.init("total", decimal: text)])
}

func study(_ method: OperatingMethod, _ old: OperatingPeriod = firstQuarter,
           _ new: OperatingPeriod = secondQuarter) -> OperatingStudy {
    .init(method, old: old, new: new, currency: "EUR")
}

func periods(_ a: OperatingTable, _ b: OperatingTable) -> CalculationSnapshot {
    .init(columns: ["trial@1":a, "trial@2":b])
}

func value(_ r: OperatingReport, _ id: String) -> String? {
    guard let f = r[id]?.fraction else { return nil }
    return f.numerator + "/" + f.denominator
}

@Test func profitUsesOneFixedCostAndExactUnitCosts() throws {
    let a = ["units":column(["3"]), "revenue":column(["0"],"EUR"),
             "variable":column(["10"],"EUR"), "fixed":observed("5")]
    var b = a
    let s = study(.profit)
    let flat = try s.evaluate(periods(a,a))
    #expect(value(flat,"profitDelta") == "0/1" && value(flat,"newProfit") == "-15/1")
    #expect(flat["oldProfitMargin"]?.display.undefined == .zeroBase)
    b["units"] = column(["2"])
    let changed = try s.evaluate(periods(a,b))
    #expect(value(changed,"variableCost") == "-10/3" && value(changed,"profitResidual") == "0/1")
    b["fixed"] = observed("8")
    let higher = try s.evaluate(periods(a,b))
    #expect(value(higher,"profitDelta") == "-3/1")
    #expect(higher.affected(by:"trial@2/total/fixed").sorted() ==
            ["fixedCost","newFixedCost","newProfit","newProfitMargin","profitDelta","profitResidual"])
    #expect(higher["newContribution"]?.display.inputs == changed["newContribution"]?.display.inputs)
    b["fixed"] = column(["8","8"],"EUR",ids:["total","other"])
    #expect(throws: CalculationError.alignment) { try s.evaluate(periods(a,b)) }
    b["fixed"] = observed("1")
    b["units"] = column(["0"])
    #expect(throws: AnalysisError.domain) { try s.evaluate(periods(a,b)) }
    b["units"] = column(["1","2"])
    #expect(throws: CalculationError.alignment) { try s.evaluate(periods(a,b)) }
}

@Test func periodAndPopulationArePartOfPreflight() {
    for invalid in [OperatingPeriod("trial@2",scope:"other",start:20250401,days:90),
                    OperatingPeriod("trial@2",scope:"trial",start:20250402,days:90),
                    OperatingPeriod("trial@2",scope:"trial",start:20250229,days:90),
                    OperatingPeriod("trial@2",scope:"trial",start:20250401,days:0), firstQuarter] {
        #expect(throws: AnalysisError.self) { try study(.profit,firstQuarter,invalid).requirements() }
    }
}
