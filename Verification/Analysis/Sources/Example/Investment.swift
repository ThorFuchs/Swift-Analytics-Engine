import Calculation

func investment() throws {
    let cash = InputReference(ref:"project@1",column:"cash")
    let rate = InputReference(ref:"project@1",column:"rate",row:"base")
    for payments in [["-100","55","60.50"],["-100","60","45"],["-100","230","-132"]] {
        let rows = payments.enumerated().map { CalculationSnapshot.Row("t\($0.offset)",decimal:$0.element) }
        let snapshot = CalculationSnapshot(columns:["project@1":[
            "cash":.init(unit:"EUR",rows:rows), "rate":.init(rows:[.init("base",decimal:"0.1")])]])
        let request = Investment(cash:cash,rate:rate,currency:"EUR",scenarios:["0","0.1"],
                                 brackets:[.init("0.05","0.15"),.init("0.15","0.25")])
        let result = try request.evaluate(snapshot)
        for (i,s) in request.scenarios.enumerated() {
            let v1 = CalculationRequest(.call(.npv,[.decimal(s),.reference(cash)]),halfEvenScale:2)
            guard case .success(let value) = v1.evaluate(snapshot:snapshot),
                  value.value == result.analysis["scenario.\(i)"]?.value else { throw AnalysisError.domain }
        }
        try printJSON(result)
    }
}
