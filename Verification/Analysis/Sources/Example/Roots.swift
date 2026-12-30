import Calculation

func roots() throws {
    let input = InputReference(ref:"roots@1",column:"x",row:"A")
    for (x, degree) in [("2",2),("2.25",2),("8",3),("3",2),("1.5",2)] {
        let snapshot = CalculationSnapshot(columns:["roots@1":["x":.init(rows:[.init("A",decimal:x)])]])
        let report = try RootProblem.radical(input,degree:degree).evaluate(snapshot)
        precondition(report.estimates[0].value != nil)
        try printJSON(report)
    }
    let flows = CalculationSnapshot.Column(unit:"EUR",rows:[
        .init("t0",decimal:"-100"), .init("t1",decimal:"230"), .init("t2",decimal:"-132")])
    for bounds in [RateBracket("0.05","0.15"), RateBracket("0.15","0.25")] {
        let problem = RootProblem.periodicIRR(.init(ref:"project@1",column:"cash"),currency:"EUR",bracket:bounds)
        try printJSON(problem.evaluate(.init(columns:["project@1":["cash":flows]])))
    }
}
