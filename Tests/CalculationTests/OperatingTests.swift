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

@Test func balancesSurviveUnavailableTurnover() throws {
    var a = ["creditSales":observed("0"),"cogs":observed("60"),"receivables":observed("1"),
             "inventory":observed("2"),"payables":observed("8")]
    let s = study(.workingCapital(.reported,purchases:false))
    let r = try s.evaluate(periods(a,a))
    #expect(value(r,"oldCapital") == "-5/1" && value(r,"capitalDelta") == "0/1")
    #expect(r["newDSO"]?.display.undefined == .zeroBase)
    #expect(r["newDPO"]?.display.undefined == .insufficientHistory)
    #expect(r["capitalStage"]?.fraction == nil && value(r,"cashEffect") == "0/1")
    #expect(throws: CalculationError.inputDenied) {
        try study(.workingCapital(.reported,purchases:true)).evaluate(periods(a,a))
    }
    a["inventory"] = observed("-2")
    #expect(throws: AnalysisError.domain) { try s.evaluate(periods(a,a)) }
    a["inventory"] = observed("2","USD")
    #expect(throws: CalculationError.unitMismatch) { try s.evaluate(periods(a,a)) }
}

@Test func capitalNormalizesDailyActivity() throws {
    func table(_ flow: String) -> OperatingTable {
        ["creditSales":observed(flow),"purchases":observed(flow),"cogs":observed(flow),
         "receivables":observed("30"),"inventory":observed("20"),"payables":observed("10")]
    }
    let short = OperatingPeriod("trial@2",scope:"trial",start:20250401,days:30)
    let s = study(.workingCapital(.reported,purchases:true),firstQuarter,short)
    let r = try s.evaluate(periods(table("90"),table("30")))
    #expect(r.cells == 12 && r.cells == r.plan.analysis.maxCells)
    #expect(value(r,"activity") == "0/1" && value(r,"daysEffect") == "0/1")
    #expect(value(r,"newCycle") == "40/1")
    var b = table("30")
    b["payables"] = observed("15")
    let increased = try s.evaluate(periods(table("90"),b))
    #expect(value(increased,"payablesDays") == "-5/1" && value(increased,"cashEffect") == "5/1")
}
