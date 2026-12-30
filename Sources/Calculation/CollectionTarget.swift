func targetSpecification(_ source: OperatingSource, _ minimum: String, _ lower: Int, _ upper: Int) -> StudySpec {
    let base = cashSpecification(source)
    var notes = base.notes
    notes["minimumFreeCash"] = minimum
    notes["wholeDays"] = "\(lower)...\(upper)"
    notes["driver"] = "replace closing receivables only, all product revenue on credit"
    let current = source == .products ? base.new : base.new.filter { $0 != "capital" } + balanceRoles + ["creditSales"]
    return StudySpec("collectionTarget", base.old, current, columns:base.columns, work:320, notes:notes,
                     edit:"receivables", operations:base.operations + ["floor","compare"])
}

extension OperatingBook {
    func target(_ source: OperatingSource, _ minimum: String, _ lower: Int, _ upper: Int) throws {
        let cash = try cash(source,target:true)
        guard let sales = cash.sales else { throw AnalysisError.invalidPlan }
        let balances = try balances(plan.new)
        let duration = try run.number(String(plan.new.days))
        let goal = try run.number(minimum)
        try emit("minimumFreeCash",goal)
        try emit("observedReceivables",balances[0])
        if sales.number.isZero {
            status["feasibility"] = "zeroDriver"
            for id in ["observedDSO","continuousLimit","lastDay"] {
                try run.emit(id, cash.free.including([sales]), "days", undefined:.zeroBase)
            }
            return
        }
        let daily = try sales / duration
        let observed = try balances[0] / daily
        // Undo the single observed contribution before solving the inequality.
        let limit = try (cash.free + balances[0] - goal) / daily
        try run.emit("observedDSO",observed,"days")
        try run.emit("continuousLimit",limit,"days")

        func forward(_ day: Amount, _ key: String) throws -> Bool {
            let ar = try daily * day
            let closing = try net([ar,balances[1],balances[2]])
            let amount = try cash.beforeCapital - (closing - cash.opening) - cash.capex
            try run.emit(key + "Day",day,"days",scale:0)
            try emit(key + "Receivables",ar)
            try emit(key + "Cash",amount)
            let slack = try amount - goal
            try emit(key + "Slack",slack)
            return !slack.number.isNegative
        }

        let low = try run.number(String(lower)), high = try run.number(String(upper))
        if try (limit - low).number.isNegative {
            status["feasibility"] = "none"
            try run.emit("lastDay",limit,"days",undefined:.unreachable)
            guard try !forward(low.including([limit]),"lower") else { throw AnalysisError.domain }
            return
        }
        let all = try !(limit - high).number.isNegative
        status["feasibility"] = all ? "all" : "bounded"
        var day = all ? high.including([limit]) : limit
        if !all {
            day = Amount(run:run, number:try limit.number.latticeIndex(up:false), reads:limit.reads, steps:limit.steps)
            day.steps.insert(try run.charge())
        }
        guard try forward(day,"last") else { throw AnalysisError.domain }
        if !all {
            guard try !forward(day + run.number("1"),"next") else { throw AnalysisError.domain }
        } else if upper > lower {
            guard try forward(day - run.number("1"),"previous") else { throw AnalysisError.domain }
        }
    }
}
