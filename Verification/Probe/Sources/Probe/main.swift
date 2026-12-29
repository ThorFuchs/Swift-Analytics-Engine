import JSON
import Pivot

let maximum = "999999999999999999999999.99999999999999"
for text in ["0.10", "9223372036854775809", maximum, String(repeating: "9", count: 39)] {
    let n = try JSONNumber(parsing: text)
    print(text, n.originalLexeme == text, (try? n.decimalValue()) != nil)
}
for count in [4095, 4096, 4097] {
    print(count, (try? JSONNumber(parsing: String(repeating: "9", count: count))) != nil)
}

func probe(_ lhs: String, _ op: PivotDefinition.Arithmetic, _ rhs: String,
           digits: Int = PivotDefinition.defaultDigits) throws {
    let source = PivotSource(rows: [["x": .number(try JSONNumber(parsing: lhs))]])
    let operand = try JSONNumber(parsing: rhs)
    let query = PivotDefinition(derive: [
        .init("y", from: "x", .arithmetic(op, .constant(operand))),
        .init("z", from: "y", .arithmetic(.multiply, .constant(operand)))
    ], select: ["y", "z"], digits: digits)
    let result = try query.evaluate(source)
    for column in result.columns {
        let n = result[0, column.name]?.numberValue
        print(lhs, op.rawValue, rhs, column.name, try n?.numericText() ?? "missing", column.isRounded)
    }
}

try probe("0.1", .add, "0.2")
try probe(maximum, .subtract, "1")
try probe(maximum, .multiply, maximum)
try probe("1", .divide, "3")
try probe("1", .divide, "8", digits: 2)
try probe("1", .divide, "0")
