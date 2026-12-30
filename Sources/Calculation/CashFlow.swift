func cashSpecification(_ source: OperatingSource) -> StudySpec {
    let derived = source == .products
    let columns = derived ? ["units","revenue","variable"] : []
    let old = derived ? balanceRoles : ["capital"]
    let new = derived ? columns + ["fixed"] + balanceRoles : ["profit","capital"]
    return StudySpec("cashFlow", old, new + ["depreciation","taxes","capex"], columns:Set(columns),
                     work:256, notes:["source":source.rawValue, "profit":"after depreciation",
                                      "workingCapital":"prior close is current opening",
                                      "outlays":"positive cash taxes and capital expenditure",
                                      "scope":"operating only, no interest or financing"])
}

extension OperatingBook {
    func outlay(_ role: String) throws -> Amount {
        let amount = try scalar(plan.new,role)
        guard !amount.number.isNegative else { throw AnalysisError.domain }
        return amount
    }

    /// The current profit and capital are always computed in this ledger.
    struct Cash {
        let free, opening, beforeCapital, capex: Amount
        let sales: Amount?
    }

    func cash(_ source: OperatingSource, target: Bool = false) throws -> Cash {
        var sales: Amount?
        let profit, opening, closing: Amount
        switch source {
        case .products:
            let current = try trading(plan.new,ids(plan.new,"units"))
            profit = current.profit
            sales = current.revenue
            opening = try net(balances(plan.old))
            closing = try net(balances(plan.new))
        case .reported:
            profit = try scalar(plan.new,"profit")
            opening = try scalar(plan.old,"capital")
            if target {
                closing = try net(balances(plan.new))
                sales = try outlay("creditSales")
            } else {
                closing = try scalar(plan.new,"capital")
            }
        }
        let depreciation = try outlay("depreciation")
        let taxes = try outlay("taxes"), capex = try outlay("capex")
        let movement = try opening - closing
        let taxEffect = try zero - taxes, investment = try zero - capex
        let before = try profit + depreciation - taxes
        let operating = try before - (closing - opening)
        let free = try operating - capex
        for (id, amount) in [("operatingProfit",profit),("depreciation",depreciation),
                             ("cashTaxes",taxEffect),("openingCapital",opening),("closingCapital",closing),
                             ("capitalCash",movement),("operatingCash",operating),("investment",investment),
                             ("freeCash",free)] {
            try emit(id,amount)
        }
        try reconcile("operatingResidual",operating,[profit,depreciation,taxEffect,movement])
        try reconcile("freeResidual",free,[profit,depreciation,taxEffect,movement,investment])
        return Cash(free:free, opening:opening, beforeCapital:before, capex:capex, sales:sales)
    }
}
