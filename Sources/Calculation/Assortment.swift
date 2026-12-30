extension OperatingBook {
    func assortment(_ old: [String], _ new: [String]) throws {
        // Only this operation accepts a join. Each column must prove the entire declared set.
        func aligned(_ period: OperatingPeriod, _ role: String, _ expected: [String]) throws -> [Amount] {
            let actual = try ids(period,role)
            let amounts = try column(period,role,actual)
            guard actual.count == expected.count else { throw CalculationError.alignment }
            return try expected.map { id in
                guard let i = actual.firstIndex(of:id) else { throw CalculationError.alignment }
                return amounts[i]
            }
        }
        let q0 = try aligned(plan.old,"units",old), q1 = try aligned(plan.new,"units",new)
        let r0 = try aligned(plan.old,"revenue",old), r1 = try aligned(plan.new,"revenue",new)
        guard !(q0 + q1).contains(where: { $0.number.isZero || $0.number.isNegative }),
              !(r0 + r1).contains(where: { $0.number.isNegative }) else { throw AnalysisError.domain }

        var matched = [String](), before = [Int](), after = [Int]()
        var entries = [Amount](), exits = [Amount]()
        for (i,id) in old.enumerated() {
            if let j = new.firstIndex(of:id) {
                matched.append(id)
                before.append(i)
                after.append(j)
                try run.emit("membership." + id, (r1[j] - r0[i]).including([q0[i],q1[j]]), currency,
                             notes:["membership":"comparable"])
            } else {
                let exit = try zero - r0[i].including([q0[i]])
                exits.append(exit)
                try run.emit("membership." + id, exit, currency, notes:["membership":"exit"])
            }
        }
        for (j,id) in new.enumerated() where !old.contains(id) {
            let entry = r1[j].including([q1[j]])
            entries.append(entry)
            try run.emit("membership." + id, entry, currency, notes:["membership":"entry"])
        }
        let prior = try run.sum(r0), current = try run.sum(r1)
        let change = try current - prior
        var effects = [Amount]()
        if matched.isEmpty {
            status["comparability"] = "noOverlap"
            for id in ["volume","mix","price","residual"] {
                try run.emit(id, change.including(q0 + q1), currency, undefined:.insufficientSample,
                             notes:["reason":"no comparable products"])
            }
        } else {
            effects = try RevenueBridge.decompose(run,matched,currency,before.map { q0[$0] },after.map { q1[$0] },
                                                  before.map { r0[$0] },after.map { r1[$0] },.revenues)
        }
        let entry = try run.sum(entries), exit = try run.sum(exits)
        try emit("oldTotal",prior)
        try emit("newTotal",current)
        try emit("entry",entry)
        try emit("exit",exit)
        try emit("populationDelta",change)
        try reconcile("populationResidual",change,effects + [entry,exit])
    }
}
