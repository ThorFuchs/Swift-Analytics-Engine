import Calculation
import Testing

private func root(_ text: String, _ degree: Int = 2, _ policy: SearchPolicy = .init()) throws -> Estimate {
    try RootProblem.radical(ref("x","r0"), degree:degree).evaluate(data(["x":column([text])]), policy:policy).estimates[0]
}

@Test func certifiedRoots() throws {
    let a = try root("2")
    #expect(a.precision == .approximate && a.value == "1.41421356")
    #expect(a.termination == .certified && a.evaluations <= 99)
    // 141421356² < 2 × 10^16 < 141421357², independent integer bounds.
    #expect(141421356 * 141421356 < 20000000000000000 && 141421357 * 141421357 > 20000000000000000)
    #expect(a.lower.hasPrefix("1.41421356") && a.upper.hasPrefix("1.41421356"))
    for (x,n,y) in [("0",2,"0"), ("2.25",2,"1.5"), ("8",3,"2"), ("1",12,"1")] {
        let v = try root(x,n)
        #expect(v.precision == .exact && v.lower == y && v.upper == y)
    }
    #expect(throws: AnalysisError.domain) { try root("-1") }
    for n in [0,13] { #expect(throws: AnalysisError.invalidPlan) { try root("1",n) } }
    #expect(throws: CalculationError.invalidDecimal) { try root(String(repeating:"9",count:25)) }
    #expect(throws: AnalysisError.workLimit) { try root("2",2,.init(iterations:97)) }
    let fail = try root("2",2,.init(iterations:1))
    #expect(fail.termination == .iterationLimit && fail.value == nil && fail.precision == nil)
    #expect(try root("2.25",2,.init(scale:0)).precision == .rounded)
}

@Test func isolatedBracketsAndCoverage() throws {
    func solve(_ l: String, _ h: String, _ flows: [String] = ["-100","230","-132"]) throws -> Estimate {
        let request = RootProblem.periodicIRR(ref("cash"),currency:"EUR",bracket:.init(l,h))
        return try request.evaluate(data(["cash":column(flows,"EUR",ids:["t0","t1","t2"])])).estimates[0]
    }
    #expect(try solve("0.05","0.15").value == "0.10000000")
    #expect(try solve("0.15","0.25").value == "0.20000000")
    #expect(try solve("0.1","0.15").termination == .exactRoot)
    #expect(try solve("0.1","0.2").termination == .indeterminate)
    #expect(try solve("0","0.4").termination == .noSignChange)
    let tangent = try solve("-0.1","0.1", ["1","-2","1"])
    #expect(tangent.termination == .noSignChange && tangent.value == nil)
    for (l,h) in [("-1","0"),("0","0"),("1","0")] {
        #expect(throws: AnalysisError.domain) { try solve(l,h) }
    }
}
