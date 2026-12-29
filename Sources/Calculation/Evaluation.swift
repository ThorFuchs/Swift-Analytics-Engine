/// One immutable selected cell. An absent key denies access, nil represents
/// a selected null, and "0" is an ordinary decimal.
public struct CalculationCell: Sendable, Equatable {
    public let decimal: String?
    public let unit: String

    public init(decimal: String?, unit: String = "1") {
        self.decimal = decimal
        self.unit = unit
    }
}

extension CalculationRequest {
    /// One-step entry point for the v1 result envelope, including intake errors.
    public static func evaluate(
        _ bytes: some Collection<UInt8>, cells: [InputReference: CalculationCell] = [:]
    ) -> CalculationResult {
        evaluate(bytes, snapshot: CalculationSnapshot(cells: cells))
    }

    public static func evaluate(
        _ bytes: some Collection<UInt8>, snapshot: CalculationSnapshot
    ) -> CalculationResult {
        do { return try decode(bytes).evaluate(snapshot: snapshot) }
        catch { return .failure(.init(error: error, nodes: 0, cells: 0)) }
    }

    /// The caller resolves the exact references in requirements() into a snapshot.
    public func evaluate(cells: [InputReference: CalculationCell] = [:]) -> CalculationResult {
        evaluate(snapshot: CalculationSnapshot(cells: cells))
    }

    public func evaluate(snapshot: CalculationSnapshot) -> CalculationResult {
        let plan: CalculationRequirements
        do { plan = try checkedRequirements() }
        catch { return .failure(.init(error: CalculationError(error), nodes: 0, cells: 0)) }

        // Reserve every occurrence. Defer lookup failures to their position in
        // the expression so earlier operations and their work counts are preserved.
        var reserved = plan.literalCells
        var selections: [InputReference: Result<CalculationSnapshot.Column, CalculationError>] = [:]
        for input in plan.references {
            if selections[input] == nil {
                do { selections[input] = .success(try snapshot.selection(input)) }
                catch { selections[input] = .failure(error) }
            }
            if case .success(let column) = selections[input] {
                reserved += column.rows.count
                guard reserved <= 128 else { return .failure(.init(error: .cellBudget, nodes: 0, cells: 0)) }
            }
        }

        var execution = Execution(selections: selections)
        do {
            let scalar = try execution.visit(expression).asScalar()
            let (value, precision) = try scalar.number.display(scale: halfEvenScale)
            return .success(.init(value: value, precision: precision, unit: scalar.unit,
                                  inputs: execution.inputs, operations: plan.operations,
                                  nodes: execution.nodes, cells: execution.cells))
        } catch {
            return .failure(.init(error: error, nodes: execution.nodes, cells: execution.cells))
        }
    }
}

private struct Execution {
    let selections: [InputReference: Result<CalculationSnapshot.Column, CalculationError>]
    var nodes = 0
    var cells = 0
    var inputs = [String]()

    mutating func visit(_ expr: CalculationExpression) throws(CalculationError) -> Operand {
        nodes += 1
        switch expr {
        case .decimal(let text):
            return try .scalar(Scalar(number: ExactScalar(text), unit: "1"))
        case .vector(let values):
            var numbers = [ExactScalar]()
            for value in values {
                cells += 1
                numbers.append(try ExactScalar(value))
            }
            return .vector(Vector(numbers: numbers, unit: "1", axis: .positional))
        case .reference(let input):
            return try read(input)
        case .call(let op, let args):
            var operands = [Operand]()
            for arg in args { operands.append(try visit(arg)) }
            return try .scalar(op.apply(operands))
        }
    }

    mutating func read(_ input: InputReference) throws(CalculationError) -> Operand {
        guard let selection = selections[input] else { throw .inputDenied }
        let column = try selection.get()
        var numbers = [ExactScalar]()
        for row in column.rows {
            cells += 1
            guard let text = row.decimal else { throw .missingValue }
            guard !column.unit.isEmpty, column.unit.utf8.prefix(129).count <= 128 else { throw .invalidUnit }
            let key = [input.ref, row.id, input.column].joined(separator: "/")
            if !inputs.contains(key) { inputs.append(key) }
            numbers.append(try ExactScalar(text))
        }
        if input.row != nil {
            return .scalar(Scalar(number: numbers[0], unit: column.unit))
        }
        let axis = Vector.Axis.identified(input.ref, column.rows.map(\.id))
        return .vector(Vector(numbers: numbers, unit: column.unit, axis: axis))
    }
}
