extension OperatingBook {
    struct Trading {
        let quantity, price, cost: [Amount]
        let units, revenue, variable, fixed, contribution, profit: Amount
    }

    func trading(_ period: OperatingPeriod, _ rows: [String]) throws -> Trading {
        let q = try column(period, "units", rows)
        let r = try column(period, "revenue", rows)
        let c = try column(period, "variable", rows)
        let fixed = try scalar(period, "fixed")
        guard q.allSatisfy({ !$0.number.isZero && !$0.number.isNegative }),
              (r + c + [fixed]).allSatisfy({ !$0.number.isNegative }) else { throw AnalysisError.domain }
        let revenue = try run.sum(r), variable = try run.sum(c)
        let contribution = try revenue - variable
        return try Trading(quantity: q, price: zip(r,q).map { try $0 / $1 },
                           cost: zip(c,q).map { try $0 / $1 }, units: run.sum(q),
                           revenue: revenue, variable: variable, fixed: fixed,
                           contribution: contribution, profit: contribution - fixed)
    }

    func profit() throws {
        let rows = try ids(plan.old, "units")
        let a = try trading(plan.old, rows), b = try trading(plan.new, rows)
        for (prefix, t) in [("old", a), ("new", b)] {
            try emit(prefix + "Revenue", t.revenue)
            try emit(prefix + "VariableCost", t.variable)
            try emit(prefix + "FixedCost", t.fixed)
            for (name, value) in [("Contribution", t.contribution), ("Profit", t.profit)] {
                try emit(prefix + name, value)
                let missing = t.revenue.number.isZero
                let ratio = try missing ? value.including([t.revenue]) : value / t.revenue * run.number("100")
                try run.emit(prefix + name + "Margin", ratio, "%", undefined: missing ? .zeroBase : nil,
                             notes: ["denominator":prefix + "Revenue"])
            }
        }
        let volumeUnits = try b.units - a.units
        let revenueVolume = try volumeUnits * a.revenue / a.units
        let volume = try volumeUnits * a.contribution / a.units
        var repriced = zero, remixed = zero, price = zero, cost = zero
        for i in rows.indices {
            let q = b.quantity[i]
            repriced = try repriced + q * a.price[i]
            remixed = try remixed + q * (a.price[i] - a.cost[i])
            price = try price + q * (b.price[i] - a.price[i])
            cost = try cost + q * (a.cost[i] - b.cost[i])
        }
        let revenueMix = try repriced - a.revenue - revenueVolume
        let mix = try remixed - a.contribution - volume
        let fixed = try a.fixed - b.fixed
        let revenueDelta = try b.revenue - a.revenue
        let profitDelta = try b.profit - a.profit
        for (name, value) in [("revenueVolume", revenueVolume), ("revenueMix", revenueMix),
                              ("revenuePrice", price), ("revenueDelta", revenueDelta), ("volume", volume),
                              ("mix", mix), ("price", price), ("variableCost", cost), ("fixedCost", fixed),
                              ("profitDelta", profitDelta)] {
            try emit(name, value)
        }
        try reconcile("revenueResidual", revenueDelta, [revenueVolume, revenueMix, price])
        try reconcile("profitResidual", profitDelta, [volume, mix, price, cost, fixed])
    }
}
