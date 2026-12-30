import Calculation
import Foundation

let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]

func emit(_ result: some Encodable) throws {
    print(String(decoding: try encoder.encode(result), as: UTF8.self))
}

if CommandLine.arguments.contains("--pairs") {
    try emit(PairReport.garden())
} else if CommandLine.arguments.contains("--fixtures") {
    // Only the verification executable loads fixture data. The library sees
    // immutable columns and never receives a path or a data provider.
    struct Table: Decodable {
        let columns: [String: String]
        let rows: [[String: String?]]
    }
    let data = try Data(contentsOf: URL(fileURLWithPath: "Reference/fixtures/data.json"))
    let tables = try JSONDecoder().decode([String: Table].self, from: data)
    var columns: [String: [String: CalculationSnapshot.Column]] = [:]
    for (ref, table) in tables {
        for (name, unit) in table.columns {
            let rows = try table.rows.map { row in
                guard let id = row["id"] ?? nil else { throw CalculationError.invalidReference }
                return CalculationSnapshot.Row(id, decimal: row[name] ?? nil)
            }
            columns[ref, default: [:]][name] = .init(unit: unit, rows: rows)
        }
    }
    let snapshot = CalculationSnapshot(columns: columns)
    while let line = readLine() {
        try emit(CalculationRequest.evaluate(line.utf8, snapshot: snapshot))
    }
} else {
    let bytes = Data(#"{"version":1,"expr":{"op":"add","args":[{"decimal":"0.1"},{"decimal":"0.2"}]}}"#.utf8)
    let request = try CalculationRequest.decode(bytes)
    let plan = try request.requirements()
    precondition(plan.nodes == 3 && plan.operations == [.add] && plan.references.isEmpty)
    let result = request.evaluate()
    guard case .success(let value) = result else { fatalError("Expected a scalar") }
    precondition(value.value == "0.3" && value.precision == .exact && value.unit == "1")
    precondition(value.nodes == 3 && value.cells == 0 && value.inputs.isEmpty && value.operations == [.add])
    try emit(result)
}
