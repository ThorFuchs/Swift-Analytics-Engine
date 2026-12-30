import Calculation
import Testing

private let cash = ref("cash"), rate = ref("rate","r0")
private func project(_ flows: [String?], _ discount: String = "0.1", ids: [String]? = nil,
                     unit: String = "EUR") -> CalculationSnapshot {
    data(["cash": column(flows,unit,ids:ids ?? flows.indices.map { "t\($0)" }),
          "rate": column([discount]), "extra": column(["10"],"EUR",ids:["t2"])])
}

@Test func exactDiscountAndPayback() throws {
    let model = Investment(cash:cash, rate:rate, currency:"EUR", scenarios:["0","0.1"])
    let snapshot = project(["-100","55","60.50"])
    let r = try model.evaluate(snapshot).analysis
    #expect(r["pv.t0"]?.value == "-100.00" && r["pv.t0"]?.cells == 1)
    #expect(r["pv.t1"]?.value == "50.00" && r["pv.t2"]?.value == "50.00")
    #expect(r["npv"]?.value == "0.00" && r["residual"]?.precision == .exact)
    #expect(r["discountedPayback"]?.value == "2" && r["payback"]?.value == "2")
    for (i,s) in ["0","0.1"].enumerated() {
        let v1 = CalculationRequest(.call(.npv,[.decimal(s),.reference(cash)]),halfEvenScale:2)
        guard case .success(let pv) = v1.evaluate(snapshot:snapshot) else {
            Issue.record("Expected periodic NPV")
            return
        }
        #expect(pv.value == r["scenario.\(i)"]?.value)
    }
    let short = try model.evaluate(project(["-100","60","45"])).analysis
    #expect(short["payback"]?.value == "2" && short["discountedPayback"]?.undefined == .unreachable)
    let reversed = try model.evaluate(project(["-100","120","-30"])).analysis
    #expect(reversed["payback"]?.value == "1" && reversed["nominal.t2"]?.value == "-10.00")
    let extra = Investment(cash:cash,rate:rate,currency:"EUR",terminal:ref("extra","t2"))
    #expect(try extra.evaluate(snapshot).analysis["nominal.t2"]?.value == "25.50")
}

@Test func invalidSchedules() throws {
    let model = Investment(cash:cash, rate:rate, currency:"EUR")
    for x in ["-1","-2"] {
        #expect(throws: CalculationError.invalidRate) { try model.evaluate(project(["-1","2"],x)) }
    }
    for ids in [["t1","t0"],["t0","t2"]] {
        #expect(throws: CalculationError.cashPeriods) { try model.evaluate(project(["-1","2"],ids:ids)) }
    }
    #expect(throws: CalculationError.missingValue) { try model.evaluate(project(["-1",nil])) }
    #expect(throws: CalculationError.unitMismatch) { try model.evaluate(project(["1","2"],unit:"USD")) }
    #expect(throws: AnalysisError.invalidPlan) {
        try Investment(cash:cash,rate:rate,currency:"EUR",terminal:ref("extra","t2"),includesTerminal:true).requirements()
    }
    #expect(throws: AnalysisError.workLimit) {
        try Investment(cash:cash,rate:rate,currency:"EUR",scenarios:Array(repeating:"0",count:9)).requirements()
    }
}

@Test func multipleRootsAndIncompleteCoverage() throws {
    let a = RateBracket("0.05","0.15"), b = RateBracket("0.15","0.25")
    let both = Investment(cash:cash,rate:rate,currency:"EUR",brackets:[a,b])
    let snapshot = project(["-100","230","-132"])
    let r = try both.evaluate(snapshot)
    #expect(r.coverage == .multiple && r.irr.compactMap(\.value) == ["0.10000000","0.20000000"])
    #expect(try both.evaluate(project(["-10","-1"])).coverage == .noAdmissibleRoot)
    let one = Investment(cash:cash,rate:rate,currency:"EUR",brackets:[a])
    #expect(try one.evaluate(snapshot).coverage == .incomplete)
    #expect(try one.evaluate(project(["-100","110"])).coverage == .unique)
    let short = Investment(cash:cash,rate:rate,currency:"EUR",brackets:[a],policy:.init(iterations:1))
    #expect(try short.evaluate(project(["-100","111"])).coverage == .nonConverged)
    #expect(throws: AnalysisError.workLimit) { try one.evaluate(project(Array(repeating:"1",count:13))) }
}
