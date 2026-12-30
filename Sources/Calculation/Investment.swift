public enum IRRCoverage: String, Sendable, Encodable {
    case notRequested, noAdmissibleRoot, incomplete, nonConverged, multiple, unique, indeterminate
}

public struct InvestmentReport: Sendable, Encodable {
    public let analysis: AnalysisReport
    public let irr: [Estimate]
    public let coverage: IRRCoverage
}

public struct Investment: Sendable {
    public let cash, rate: InputReference
    public let currency: String
    public let terminal: InputReference?
    public let includesTerminal: Bool
    public let scenarios: [String]
    public let brackets: [RateBracket]
    public let policy: SearchPolicy
    public let scale: Int

    public init(cash: InputReference, rate: InputReference, currency: String,
                terminal: InputReference? = nil, includesTerminal: Bool = false,
                scenarios: [String] = [], brackets: [RateBracket] = [],
                policy: SearchPolicy = .init(), scale: Int = 2) {
        self.cash = cash
        self.rate = rate
        self.currency = currency
        self.terminal = terminal
        self.includesTerminal = includesTerminal
        self.scenarios = scenarios
        self.brackets = brackets
        self.policy = policy
        self.scale = scale
    }

    public func requirements() throws -> AnalysisPlan {
        guard cash.row == nil, rate.row != nil, currency.utf8.count == 3,
              currency.utf8.allSatisfy({ (65...90).contains($0) }) else { throw AnalysisError.invalidPlan }
        var references = [cash, rate]
        if let terminal {
            guard !includesTerminal, terminal.row != nil, terminal.ref == cash.ref,
                  terminal.column != cash.column else { throw AnalysisError.invalidPlan }
            references.append(terminal)
        }
        guard scenarios.count <= 8, brackets.count <= 4 else { throw AnalysisError.workLimit }
        var rates = Set<String>()
        for text in scenarios {
            let r = try ExactScalar(text)
            let factor = try ExactScalar("1").adding(r)
            guard !factor.isNegative, !factor.isZero else { throw CalculationError.invalidRate }
            guard rates.insert(try r.display(scale:nil).0).inserted else { throw AnalysisError.invalidPlan }
        }
        var prior: ExactScalar?
        for bracket in brackets {
            try bracket.validate()
            if let prior, try ExactScalar(bracket.lower).adding(prior, subtract:true).isNegative {
                throw AnalysisError.invalidPlan
            }
            prior = try ExactScalar(bracket.upper)
        }
        try policy.validate()
        let notes = ["timing":"period-end from t0", "currency": currency,
                     "terminal": terminal?.row ?? (includesTerminal ? "included at final period" : "none"),
                     "rates": scenarios.joined(separator:","),
                     "brackets": brackets.map { $0.lower + "..." + $0.upper }.joined(separator:",")]
        return try AnalysisPlan("investment.v1", references, ["discount","cumulative","firstRecovery","npv","irr"],
                                notes, cells: (brackets.isEmpty ? 64 : 12) + references.count - 1,
                                work: 2000 + brackets.count * 6000, scale: scale)
    }

    public func evaluate(_ snapshot: CalculationSnapshot) throws -> InvestmentReport {
        let run = try AnalysisRun(requirements())
        let ids = try snapshot.selection(cash).rows.map(\.id)
        guard ids.count >= 2, ids == ids.indices.map({ "t\($0)" }) else { throw CalculationError.cashPeriods }
        guard brackets.isEmpty || ids.count <= 12 else { throw AnalysisError.workLimit }
        var flows = try run.read(snapshot, cash, unit:currency)
        let rateValue = try run.read(snapshot, rate, unit:"1")[0]
        if let terminal {
            guard terminal.row == ids.last else { throw CalculationError.cashPeriods }
            let extra = try run.read(snapshot, terminal, unit:currency)[0]
            let last = flows.count - 1
            flows[last] = try flows[last] + extra
            try run.emit("terminal." + ids[last], extra, currency)
        }

        let factor = try run.number("1") + rateValue
        guard !factor.number.isNegative, !factor.number.isZero else { throw CalculationError.invalidRate }
        var power = try run.number("1")
        var nominal = try run.number("0"), discounted = nominal
        var payback: Amount?, discountedPayback: Amount?
        for (i, flow) in flows.enumerated() {
            if i > 0 { power = try power * factor }
            let pv = try i == 0 ? flow : flow / power
            nominal = try nominal + flow
            discounted = try discounted + pv
            try run.emit("pv." + ids[i], pv, currency)
            try run.emit("nominal." + ids[i], nominal, currency)
            try run.emit("discounted." + ids[i], discounted, currency)
            if payback == nil && !nominal.number.isNegative {
                payback = try run.number(String(i)).including([nominal])
            }
            if discountedPayback == nil && !discounted.number.isNegative {
                discountedPayback = try run.number(String(i)).including([discounted])
            }
        }
        try run.emit("payback", payback ?? nominal, "period", scale:0,
                     undefined: payback == nil ? .unreachable : nil)
        try run.emit("discountedPayback", discountedPayback ?? discounted, "period", scale:0,
                     undefined: discountedPayback == nil ? .unreachable : nil)

        func npv(_ r: Amount) throws -> Amount {
            var balance = try run.number("0")
            let base = try run.number("1") + r
            for flow in flows.reversed() { balance = try flow + balance / base }
            return balance
        }
        let total = try npv(rateValue)
        let residual = try total - discounted
        guard residual.number.isZero else { throw AnalysisError.domain }
        try run.emit("npv", total, currency)
        try run.emit("residual", residual, currency)
        for (i,text) in scenarios.enumerated() {
            let alternative = try npv(run.number(text))
            let notes = [run.plan.coordinates[1]: text]
            try run.emit("scenario.\(i)", alternative, currency, notes:notes)
            try run.emit("delta.\(i)", alternative - total, currency, notes:notes)
        }

        let irr = try brackets.enumerated().map { index, bracket in
            try run.irr("irr.\(index)", flows, bracket, policy)
        }
        let signs = flows.filter { !$0.number.isZero }.map { $0.number.isNegative }
        let changes = zip(signs, signs.dropFirst()).filter { $0 != $1 }.count
        let distinct = Set(irr.filter { $0.value != nil }.map { $0.lower + ":" + $0.upper })
        let coverage: IRRCoverage
        if irr.isEmpty { coverage = .notRequested }
        else if signs.isEmpty { coverage = .indeterminate }
        else if changes == 0 { coverage = .noAdmissibleRoot }
        else if distinct.count > 1 { coverage = .multiple }
        else if irr.contains(where: { $0.termination == .iterationLimit || $0.termination == .resolutionLimit }) {
            coverage = .nonConverged
        } else if changes == 1 && distinct.count == 1 { coverage = .unique }
        else { coverage = .incomplete }
        return InvestmentReport(analysis:run.report, irr:irr, coverage:coverage)
    }
}
