public enum OperatingSource: String, Sendable {
    case products, reported
}

let balanceRoles = ["receivables","inventory","payables"]

extension OperatingBook {
    func balances(_ period: OperatingPeriod) throws -> [Amount] {
        let balances = try balanceRoles.map { try scalar(period, $0) }
        guard !balances.contains(where: { $0.number.isNegative }) else { throw AnalysisError.domain }
        return balances
    }

    func net(_ balances: [Amount]) throws -> Amount {
        try balances[0] + balances[1] - balances[2]
    }

    func capital(_ source: OperatingSource, _ purchases: Bool) throws {
        func flows(_ period: OperatingPeriod) throws -> [Amount?] {
            var amounts: [Amount]
            switch source {
            case .reported:
                amounts = try [scalar(period,"creditSales"),scalar(period,"cogs")]
            case .products:
                let rows = try ids(plan.old,"revenue")
                let sales = try column(period,"revenue",rows), costs = try column(period,"variable",rows)
                guard !(sales + costs).contains(where: { $0.number.isNegative }) else { throw AnalysisError.domain }
                amounts = try [run.sum(sales), run.sum(costs)]
            }
            if purchases { amounts.append(try scalar(period,"purchases")) }
            guard !amounts.contains(where: { $0.number.isNegative }) else { throw AnalysisError.domain }
            return amounts.map(Optional.some) + (purchases ? [] : [nil])
        }

        let old = try balances(plan.old), new = try balances(plan.new)
        let opening = try net(old), closing = try net(new)
        let delta = try closing - opening
        try emit("oldCapital",opening)
        try emit("newCapital",closing)
        try emit("capitalDelta",delta)
        try emit("cashEffect", zero - delta)
        let oldFlows = try flows(plan.old), newFlows = try flows(plan.new)
        let labels = ["DSO","DIO","DPO"]
        func days(_ prefix: String, _ balances: [Amount], _ flows: [Amount?], _ length: Int) throws -> [Amount?] {
            var result: [Amount?] = []
            let duration = try run.number(String(length))
            for i in labels.indices {
                let key = prefix + labels[i]
                if let flow = flows[i], !flow.number.isZero {
                    let days = try balances[i] * duration / flow
                    try run.emit(key, days, "days")
                    result.append(days)
                } else {
                    try run.emit(key, balances[i].including(flows[i].map { [$0] } ?? []), "days",
                                 undefined: flows[i] == nil ? .insufficientHistory : .zeroBase,
                                 notes: ["reason":flows[i] == nil ? "purchasesUnavailable" : "zeroFlow"])
                    result.append(nil)
                }
            }
            let valid = result.compactMap { $0 }
            if valid.count == 3 {
                try run.emit(prefix + "Cycle", net(valid), "days")
            } else {
                try run.emit(prefix + "Cycle", zero.including(balances + flows.compactMap { $0 }), "days",
                             undefined: purchases ? .zeroBase : .insufficientHistory)
            }
            return result
        }
        let prior = try days("old",old,oldFlows,plan.old.days)
        let current = try days("new",new,newFlows,plan.new.days)
        let length = try run.number(String(plan.new.days))
        var stages = [Amount](), activity = [Amount](), timing = [Amount](), changes = [Amount]()
        for i in balanceRoles.indices {
            let name = balanceRoles[i]
            func signed(_ amount: Amount) throws -> Amount { try i == 2 ? zero - amount : amount }
            let change = try signed(new[i] - old[i])
            changes.append(change)
            try emit(name + "Delta",change)
            guard let d0 = prior[i], let d1 = current[i], let flow = newFlows[i] else {
                let basis = change.including([oldFlows[i],newFlows[i]].compactMap { $0 })
                for key in ["Stage","Activity","Days"] {
                    try run.emit(name + key,basis,currency,undefined: oldFlows[i] == nil ? .insufficientHistory : .zeroBase)
                }
                continue
            }
            let daily = try flow / length
            let stage = try daily * d0
            let a = try signed(stage - old[i]), b = try signed(daily * (d1 - d0))
            stages.append(stage)
            activity.append(a)
            timing.append(b)
            try emit(name + "Stage",stage)
            try emit(name + "Activity",a)
            try emit(name + "Days",b)
        }
        try reconcile("balanceResidual",delta,changes)
        if stages.count == 3 {
            let a = try run.sum(activity), b = try run.sum(timing)
            try emit("capitalStage",net(stages))
            try emit("activity",a)
            try emit("daysEffect",b)
            try reconcile("capitalResidual",delta,[a,b])
        } else {
            for id in ["capitalStage","activity","daysEffect","capitalResidual"] {
                try run.emit(id,delta.including((oldFlows + newFlows).compactMap { $0 }),currency,
                             undefined:purchases ? .zeroBase : .insufficientHistory)
            }
        }
    }
}
