import Calculation

private typealias Object = [String: RequestField]
private let invalid = CalculationError.invalidRequest

private extension RequestField {
    func fields(_ allowed: Set<String>) throws -> Object {
        guard case .object(let values) = self, values.keys.allSatisfy(allowed.contains) else { throw invalid }
        return values
    }

    func items() throws -> [RequestField] {
        guard case .array(let array) = self else { throw invalid }
        return array
    }

    func string() throws -> String {
        guard case .text(let s) = self, s.utf8.allSatisfy({ (32...126).contains($0) }) else { throw invalid }
        return s
    }

    func integer() throws -> Int {
        guard case .number(let token) = self, let n = Int(token) else { throw invalid }
        return n
    }

    func reference() throws -> InputReference {
        let f = try fields(["ref", "column", "row"])
        let ref = try InputReference(ref: f.text("ref"), column: f.text("column"), row: f["row"]?.string())
        _ = try CalculationRequest(.reference(ref)).requirements()
        return ref
    }

    func search() throws -> SearchPolicy {
        let f = try fields(["scale", "tolerancePlaces", "iterations"])
        return try SearchPolicy(scale: f["scale"]?.integer() ?? 8,
                                tolerancePlaces: f["tolerancePlaces"]?.integer() ?? 10,
                                iterations: f["iterations"]?.integer() ?? 96)
    }

    func bracket() throws -> RateBracket {
        let f = try fields(["lower", "upper"])
        return try RateBracket(f.text("lower"), f.text("upper"))
    }

    func operatingModel() throws -> OperatingModel {
        let m = try fields(["price", "cost", "units", "fixed", "currency"])
        return try OperatingModel(price: m.ref("price"), cost: m.ref("cost"), units: m.ref("units"),
                                  fixed: m.ref("fixed"), currency: m.text("currency"))
    }
}

private extension Dictionary where Key == String, Value == RequestField {
    func required(_ name: String) throws -> RequestField {
        guard let value = self[name] else { throw invalid }
        return value
    }

    func text(_ name: String) throws -> String { try required(name).string() }
    func ref(_ name: String) throws -> InputReference { try required(name).reference() }
    func scale() throws -> Int { try self["scale"]?.integer() ?? 2 }
}

extension ToolRequest {
    /// Pass original bytes. Decoding a dictionary first would lose duplicate
    /// keys, including duplicates spelled with JSON escapes.
    public static func decode(_ bytes: some Collection<UInt8>) throws(ToolFailure) -> Self {
        try ToolFailure.checking(.decode) {
            let envelope = try RequestField.parse(bytes, maxMembers: 8).fields(["version", "tool", "arguments"])
            guard try envelope.required("version").integer() == 1 else { throw CalculationError.unsupportedVersion }
            guard let name = try ToolName(rawValue: envelope.text("tool")) else {
                throw ToolFailure(stage: .decode, code: "unknownTool")
            }
            return try decode(name, envelope.required("arguments"))
        }
    }

    private static func decode(_ name: ToolName, _ args: RequestField) throws -> Self {
        switch name {
        case .comparison:
            let f = try args.fields(["measure", "basis", "current", "baseline", "unit", "metrics", "scale"])
            guard let basis = try ComparisonBasis(rawValue: f.text("basis")) else { throw invalid }
            let metrics = try f.required("metrics").items().map {
                guard let metric = try BusinessMetric(rawValue: $0.string()) else { throw invalid }
                return metric
            }
            return try .comparison(.init(f.text("measure"), basis: basis, current: f.ref("current"),
                                         baseline: f.ref("baseline"), unit: f.text("unit"),
                                         metrics: metrics, scale: f.scale()))
        case .bridge:
            let f = try args.fields(["oldUnits", "newUnits", "oldPrice", "newPrice", "currency", "scale"])
            return try .bridge(.init(oldUnits: f.ref("oldUnits"), newUnits: f.ref("newUnits"),
                                     oldPrice: f.ref("oldPrice"), newPrice: f.ref("newPrice"),
                                     currency: f.text("currency"), scale: f.scale()))
        case .scenarios:
            return try scenarioRequest(args)
        case .target:
            return try targetRequest(args)
        case .periods:
            let f = try args.fields(["column", "frequency", "periods", "unit", "window", "scale", "cagr"])
            let frequency: Frequency
            switch try f.text("frequency") {
            case "annual": frequency = .annual
            case "quarterly": frequency = .quarterly
            case "monthly": frequency = .monthly
            default: throw invalid
            }
            let periods = try f.required("periods").items().map { item in
                let p = try item.fields(["year", "slot"])
                return try Period(p.required("year").integer(), frequency, slot: p["slot"]?.integer() ?? 1)
            }
            return try .periods(.init(f.ref("column"), periods: periods, unit: f.text("unit"),
                                      window: f.required("window").integer(), scale: f.scale(), cagr: f["cagr"]?.search()))
        case .investment:
            let f = try args.fields(["cash", "rate", "currency", "terminal", "scenarios", "brackets", "search", "scale"])
            let included: Bool
            if case .text("included") = f["terminal"] { included = true } else { included = false }
            let brackets = try f["brackets"]?.items().map { try $0.bracket() } ?? []
            guard f["search"] == nil || !brackets.isEmpty else { throw invalid }
            return try .investment(.init(cash: f.ref("cash"), rate: f.ref("rate"), currency: f.text("currency"),
                                         terminal: included ? nil : f["terminal"]?.reference(), includesTerminal: included,
                                         scenarios: f["scenarios"]?.items().map { try $0.string() } ?? [],
                                         brackets: brackets, policy: f["search"]?.search() ?? .init(), scale: f.scale()))
        case .statistics:
            let f = try args.fields(["values", "unit", "paired", "pairedUnit", "probabilities", "scale", "roots"])
            guard f["pairedUnit"] == nil || f["paired"] != nil else { throw invalid }
            return try .statistics(.init(f.ref("values"), unit: f.text("unit"), paired: f["paired"]?.reference(),
                                         pairedUnit: f["pairedUnit"]?.string() ?? "1",
                                         probabilities: f["probabilities"]?.items().map { try $0.string() } ?? ["0.25", "0.75"],
                                         scale: f.scale(), roots: f["roots"]?.search()))
        case .root:
            if case .object(let fields) = args, fields["radicand"] != nil {
                let f = try args.fields(["radicand", "degree", "search"])
                return try .root(.radical(f.ref("radicand"), degree: f.required("degree").integer()),
                                 f["search"]?.search() ?? .init())
            }
            let f = try args.fields(["cash", "currency", "bracket", "search"])
            return try .root(.periodicIRR(f.ref("cash"), currency: f.text("currency"),
                                          bracket: f.required("bracket").bracket()),
                             f["search"]?.search() ?? .init())
        }
    }

    private static func scenarioRequest(_ args: RequestField) throws -> Self {
        let f = try args.fields(["model", "cases", "axes", "scale"])
        let model = try f.required("model").operatingModel()
        let roles = ["price": model.price, "cost": model.cost, "units": model.units, "fixed": model.fixed]
        var requested = Set<InputReference>()
        func input(_ role: String) throws -> InputReference {
            guard let key = roles[role] else { throw invalid }
            requested.insert(key)
            return key
        }
        func cell(_ value: RequestField, _ role: String) throws -> CalculationCell {
            try CalculationCell(decimal: value.string(), unit: role == "units" ? "1" : model.currency)
        }
        let table: ScenarioTable
        switch (f["cases"], f["axes"]) {
        case (let cases?, nil):
            table = .named(try cases.items().map { item in
                let fields = try item.fields(["id", "changes"])
                let changes = try fields.required("changes").fields(Set(roles.keys))
                var cells: [InputReference: CalculationCell] = [:]
                for (role, value) in changes { cells[try input(role)] = try cell(value, role) }
                return try Scenario(fields.text("id"), cells)
            })
        case (nil, let axes?):
            let items = try axes.items()
            guard (1...2).contains(items.count) else { throw invalid }
            let decoded = try items.map { item in
                let fields = try item.fields(["role", "values"])
                let role = try fields.text("role")
                return try ScenarioAxis(input(role), fields.required("values").items().map { try cell($0, role) })
            }
            table = .grid(decoded[0], decoded.count == 2 ? decoded[1] : nil)
        default: throw invalid
        }
        // These are requested changes. Only the host can grant edit rights.
        return try .scenarios(.init(model, table, editable: requested, scale: f.scale()))
    }

    private static func targetRequest(_ args: RequestField) throws -> Self {
        let f = try args.fields(["model", "target", "lower", "upper", "threshold", "scale"])
        let raw = try f.required("model")
        let model: LinearModel
        if case .object(let fields) = raw, fields["low"] != nil {
            let m = try raw.fields(["low", "high", "unit"])
            model = try .blend(low: m.ref("low"), high: m.ref("high"), unit: m.text("unit"))
        } else if case .object(let fields) = raw, fields["slope"] != nil {
            let m = try raw.fields(["slope", "intercept", "unit"])
            model = try .coefficients(slope: m.ref("slope"), intercept: m.ref("intercept"), unit: m.text("unit"))
        } else {
            model = try .operating(raw.operatingModel())
        }
        let goal = try f.required("target").fields(["decimal", "unit"])
        let threshold: Threshold? = try f["threshold"].map { item in
            let t = try item.fields(["direction", "step"])
            switch try t.text("direction") {
            case "atLeast": return try .atLeast(step: t.text("step"))
            case "atMost": return try .atMost(step: t.text("step"))
            default: throw invalid
            }
        }
        return try .target(.init(model, target: .init(decimal: goal.text("decimal"), unit: goal.text("unit")),
                                 lower: f.text("lower"), upper: f.text("upper"),
                                 threshold: threshold, scale: f.scale()))
    }
}

extension OperatingToolRequest {
    /// Version 2 uses an isolated allowlist. No tool-v1 decoder accepts this frame.
    public static func decode(_ bytes: some Collection<UInt8>) throws(ToolFailure) -> Self {
        try ToolFailure.checking(.decode) {
            let frame = try RequestField.parse(bytes, maxMembers: 8).fields(["version","tool","arguments"])
            guard try frame.required("version").integer() == 2 else { throw CalculationError.unsupportedVersion }
            guard let name = try OperatingTool(rawValue: frame.text("tool")) else {
                throw ToolFailure(stage: .decode, code: "unknownTool")
            }
            let args = try frame.required("arguments").fields(["old","new","currency","scale","options"])
            func period(_ key: String) throws -> OperatingPeriod {
                let f = try args.required(key).fields(["revision","scope","start","days"])
                return try OperatingPeriod(f.text("revision"), scope: f.text("scope"),
                                           start: f.required("start").integer(), days: f.required("days").integer())
            }
            let method: OperatingMethod
            switch name {
            case .workingCapital:
                let f = try args.required("options").fields(["source","purchases"])
                let purchases = try f.text("purchases")
                guard let source = try OperatingSource(rawValue:f.text("source")),
                      ["credit","unavailable"].contains(purchases) else { throw invalid }
                method = .workingCapital(source, purchases:purchases == "credit")
            case .cashFlow:
                let f = try args.required("options").fields(["source"])
                guard let source = try OperatingSource(rawValue:f.text("source")) else { throw invalid }
                method = .cashFlow(source)
            case .collectionTarget:
                let f = try args.required("options").fields(["source","minimum","lower","upper"])
                guard let source = try OperatingSource(rawValue:f.text("source")) else { throw invalid }
                method = try .collectionTarget(source, minimum:f.text("minimum"),
                                               lower:f.required("lower").integer(), upper:f.required("upper").integer())
            case .assortment:
                let f = try args.required("options").fields(["oldIDs","newIDs","coverage"])
                guard try f.text("coverage") == "complete" else { throw invalid }
                method = try .assortment(oldIDs:f.required("oldIDs").items().map { try $0.string() },
                                         newIDs:f.required("newIDs").items().map { try $0.string() }, complete:true)
            case .rateMix:
                let f = try args.required("options").fields(["oldMeaning","newMeaning"])
                method = try .rateMix(oldMeaning:f.text("oldMeaning"), newMeaning:f.text("newMeaning"))
            case .profit:
                guard args["options"] == nil else { throw invalid }
                method = .profit
            }
            return try Self(.init(method, old: period("old"), new: period("new"),
                                  currency: args.text("currency"), scale: args.scale()))
        }
    }
}
