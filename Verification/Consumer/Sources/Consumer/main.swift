import Calculation
import Foundation

let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]

func emit(_ result: CalculationResult) throws {
    print(String(decoding: try encoder.encode(result), as: UTF8.self))
}

if CommandLine.arguments.contains("--fixtures") {
    let snapshot: [InputReference: CalculationCell] = [
        .init(ref: "rates@1", column: "currentBP", row: "A"): .init(decimal: "7500", unit: "bp"),
        .init(ref: "rates@1", column: "previousBP", row: "A"): .init(decimal: "5000", unit: "bp")
    ]
    while let line = readLine() {
        try emit(CalculationRequest.evaluate(line.utf8, cells: snapshot))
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
