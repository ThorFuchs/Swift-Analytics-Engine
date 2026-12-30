public struct OperatingModel: Sendable {
    public let price, cost, units, fixed: InputReference
    public let currency: String
    var inputs: [InputReference] { [price, cost, units, fixed] }

    public init(price: InputReference, cost: InputReference, units: InputReference,
                fixed: InputReference, currency: String) {
        self.price = price
        self.cost = cost
        self.units = units
        self.fixed = fixed
        self.currency = currency
    }

    func validate() throws {
        guard inputs.allSatisfy({ $0.ref == price.ref && $0.row != nil && $0.row == price.row }),
              Set(inputs).count == 4, currency.utf8.count == 3,
              currency.utf8.allSatisfy({ (65...90).contains($0) }) else { throw AnalysisError.invalidPlan }
    }

    func unit(_ ref: InputReference) -> String { ref == units ? "1" : currency }

    func profit(_ price: Amount, _ cost: Amount, _ units: Amount, _ fixed: Amount) throws -> Amount {
        try (price - cost) * units - fixed
    }
}

public struct Scenario: Sendable {
    public let id: String
    public let changes: [InputReference: CalculationCell]
    public init(_ id: String, _ changes: [InputReference: CalculationCell]) {
        self.id = id
        self.changes = changes
    }
}

public struct ScenarioAxis: Sendable {
    public let input: InputReference
    public let values: [CalculationCell]
    public init(_ input: InputReference, _ values: [CalculationCell]) {
        self.input = input
        self.values = values
    }
}

public enum ScenarioTable: Sendable {
    case named([Scenario])
    case grid(ScenarioAxis, ScenarioAxis?)
}

public struct Scenarios: Sendable {
    public let model: OperatingModel
    public let table: ScenarioTable
    public let editable: Set<InputReference>
    public let scale: Int

    public init(_ model: OperatingModel, _ table: ScenarioTable, editable: Set<InputReference>, scale: Int = 2) {
        self.model = model
        self.table = table
        self.editable = editable
        self.scale = scale
    }

    static func cardinality(_ rows: Int, _ columns: Int) throws -> Int {
        let (size, overflow) = rows.multipliedReportingOverflow(by: columns)
        guard !overflow, size <= 64 else { throw AnalysisError.workLimit }
        return size
    }

    public func requirements() throws -> AnalysisPlan {
        try model.validate()
        guard editable.count <= 4, editable.isSubset(of: model.inputs) else { throw AnalysisError.invalidPlan }
        var notes = ["base": model.price.ref, "currency": model.currency]
        func validate(_ key: InputReference, _ cell: CalculationCell) throws -> String {
            guard editable.contains(key) else { throw CalculationError.inputDenied }
            guard cell.unit == model.unit(key) else { throw CalculationError.unitMismatch }
            guard let text = cell.decimal else { throw CalculationError.missingValue }
            let value = try ExactScalar(text)
            if key == model.units && value.isNegative { throw AnalysisError.domain }
            return try value.display(scale: nil).0
        }

        let count: Int
        switch table {
        case .named(let cases):
            guard cases.count <= 64 else { throw AnalysisError.workLimit }
            var names: Set<String> = ["base"]
            for item in cases {
                guard CalculationRequest.validIdentifier(item.id), !item.id.contains("."), names.insert(item.id).inserted,
                      item.changes.count <= 4 else { throw AnalysisError.invalidPlan }
                for (key, cell) in item.changes { _ = try validate(key, cell) }
            }
            count = cases.count
        case let .grid(row, column):
            let size = try Self.cardinality(row.values.count, column?.values.count ?? 1)
            guard size > 0, row.input != column?.input else { throw AnalysisError.invalidPlan }
            count = size
            for (name, axis) in [("rows", row), ("columns", column)] {
                guard let axis else { continue }
                let values = try axis.values.map { try validate(axis.input, $0) }
                guard Set(values).count == values.count else { throw AnalysisError.invalidPlan }
                notes[name] = axis.input.column + "=" + values.joined(separator: ",")
            }
        }
        return try AnalysisPlan("operating-scenarios.v1", model.inputs, ["subtract", "multiply", "subtract", "delta"],
                                notes, cells: 4, work: 3 + count * 4, scale: scale)
    }

    public func evaluate(_ snapshot: CalculationSnapshot) throws -> AnalysisReport {
        let run = try AnalysisRun(requirements())
        let observed = try model.inputs.map { try run.read(snapshot, $0, unit: model.unit($0))[0] }
        guard !observed[2].number.isNegative else { throw AnalysisError.domain }
        let base = try model.profit(observed[0], observed[1], observed[2], observed[3])
        try run.emit("base", base, model.currency)

        func evaluate(_ scenario: Scenario) throws {
            var notes: [String: String] = [:]
            let values = try model.inputs.enumerated().map { index, key in
                guard let text = scenario.changes[key]?.decimal else { return observed[index] }
                let coordinate = run.plan.coordinates[index]
                notes[coordinate] = text + " " + model.unit(key)
                return try run.number(text)
            }
            let profit = try model.profit(values[0], values[1], values[2], values[3])
            try run.emit(scenario.id, profit, model.currency, notes: notes)
            try run.emit(scenario.id + ".delta", profit - base, model.currency, notes: notes)
        }

        switch table {
        case .named(let cases):
            for item in cases { try evaluate(item) }
        case let .grid(row, column):
            for (i, a) in row.values.enumerated() {
                if let column {
                    for (j, b) in column.values.enumerated() {
                        try evaluate(Scenario("r\(i)c\(j)", [row.input: a, column.input: b]))
                    }
                } else {
                    try evaluate(Scenario("r\(i)", [row.input: a]))
                }
            }
        }
        return run.report
    }
}
