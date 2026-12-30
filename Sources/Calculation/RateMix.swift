extension OperatingBook {
    func rateMix() throws {
        let groups = try ids(plan.old,"eligible")
        let hundred = try run.number("100")
        func rates(_ period: OperatingPeriod, _ prefix: String) throws -> (Amount,[Amount],[Amount]) {
            let successes = try column(period,"successes",groups)
            let eligible = try column(period,"eligible",groups)
            guard (successes + eligible).allSatisfy({
                !$0.number.isNegative && $0.number.canonical.denominator == "1"
            }) else { throw AnalysisError.domain }
            let total = try run.sum(eligible)
            var weights = [Amount](), observed = [Amount]()
            for i in groups.indices {
                guard !eligible[i].number.isZero, try !(eligible[i] - successes[i]).number.isNegative
                else { throw AnalysisError.domain }
                let weight = try eligible[i] / total
                let rate = try successes[i] / eligible[i] * hundred
                weights.append(weight)
                observed.append(rate)
                try run.emit(prefix + "Share." + groups[i],weight * hundred,"%")
                try run.emit(prefix + "Rate." + groups[i],rate,"%")
            }
            let pooled = try run.sum(successes) / total * hundred
            try run.emit(prefix + "Rate",pooled,"%")
            return (pooled,weights,observed)
        }
        let (old,w0,r0) = try rates(plan.old,"old")
        let (new,w1,r1) = try rates(plan.new,"new")
        var stage = zero, mix = zero, within = zero
        var signs = Set<Int>()
        func sign(_ value: Amount) -> Int {
            value.number.isZero ? 0 : (value.number.isNegative ? -1 : 1)
        }
        for i in groups.indices {
            let change = try r1[i] - r0[i]
            let composition = try (w1[i] - w0[i]) * r0[i]
            let performance = try w1[i] * change
            try run.emit("change." + groups[i],change,"pp")
            try run.emit("mix." + groups[i],composition,"pp")
            try run.emit("within." + groups[i],performance,"pp")
            stage = try stage + w1[i] * r0[i]
            mix = try mix + composition
            within = try within + performance
            signs.insert(sign(change))
        }
        let delta = try new - old
        try run.emit("newMixOldRates",stage,"%")
        try run.emit("mix",mix,"pp")
        try run.emit("within",within,"pp")
        try run.emit("rateDelta",delta,"pp")
        try reconcile("mixResidual",stage - old,[mix],unit:"pp")
        try reconcile("withinResidual",new - stage,[within],unit:"pp")
        try reconcile("rateResidual",delta,[mix,within],unit:"pp")
        if signs == [0] { status["direction"] = "allGroupsTied" }
        else if signs.contains(1) && signs.contains(-1) { status["direction"] = "mixed" }
        else if signs.contains(0) { status["direction"] = "partialTie" }
        else if delta.number.isZero { status["direction"] = "aggregateTie" }
        else { status["direction"] = signs.contains(sign(delta)) ? "aligned" : "reversal" }
    }
}
