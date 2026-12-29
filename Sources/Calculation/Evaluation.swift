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
        do { return try decode(bytes).evaluate(cells: cells) }
        catch { return .failure(.init(error: error, nodes: 0, cells: 0)) }
    }

    /// The caller resolves the exact references in requirements() into a snapshot.
    public func evaluate(cells: [InputReference: CalculationCell] = [:]) -> CalculationResult {
        let plan: CalculationRequirements
        do { plan = try checkedRequirements() }
        catch { return .failure(.init(error: CalculationError(error), nodes: 0, cells: 0)) }

        // Reserve selected occurrences alongside literal vectors before executing
        // any subtree. Whole columns are not individual cells.
        var reserved = plan.literalCells
        for input in plan.references where input.row != nil && cells[input] != nil {
            reserved += 1
            guard reserved <= 128 else { return .failure(.init(error: .cellBudget, nodes: 0, cells: 0)) }
        }

        var execution = Execution(snapshot: cells)
        do {
            let scalar = try execution.visit(expression)
            let (value, precision) = try scalar.number.display(scale: halfEvenScale)
            return .success(.init(value: value, precision: precision, unit: scalar.unit,
                                  inputs: execution.inputs, operations: plan.operations,
                                  nodes: execution.nodes, cells: execution.cells))
        } catch {
            return .failure(.init(error: error, nodes: execution.nodes, cells: execution.cells))
        }
    }
}

private struct Scalar {
    let number: ExactScalar
    let unit: String

    func applying(_ op: CalculationOperation, to rhs: Self) throws(CalculationError) -> Self {
        switch op {
        case .add, .subtract:
            guard unit == rhs.unit else { throw .unitMismatch }
            return try Self(number: number.adding(rhs.number, subtract: op == .subtract), unit: unit)
        case .multiply:
            guard unit == "1" || rhs.unit == "1" else { throw .unitMismatch }
            return try Self(number: number.multiplied(by: rhs.number), unit: unit == "1" ? rhs.unit : unit)
        case .divide:
            guard rhs.unit == "1" || unit == rhs.unit else { throw .unitMismatch }
            return try Self(number: number.divided(by: rhs.number), unit: rhs.unit == "1" ? unit : "1")
        default: throw .unsupportedOperation
        }
    }
}

private struct Execution {
    let snapshot: [InputReference: CalculationCell]
    var nodes = 0
    var cells = 0
    var inputs = [String]()

    mutating func visit(_ expr: CalculationExpression) throws(CalculationError) -> Scalar {
        nodes += 1
        switch expr {
        case .decimal(let text):
            return try Scalar(number: ExactScalar(text), unit: "1")
        case .vector(let values):
            cells += values.count
            throw .expectedScalar
        case .reference(let input):
            guard let row = input.row else { throw .expectedScalar }
            guard let cell = snapshot[input] else { throw .inputDenied }
            cells += 1
            guard let text = cell.decimal else { throw .missingValue }
            guard !cell.unit.isEmpty, cell.unit.utf8.prefix(129).count <= 128 else { throw .invalidUnit }
            let key = [input.ref, row, input.column].joined(separator: "/")
            if !inputs.contains(key) { inputs.append(key) }
            return try Scalar(number: ExactScalar(text), unit: cell.unit)
        case .call(let op, let args):
            switch op {
            case .add, .subtract, .multiply, .divide:
                let lhs = try visit(args[0])
                let rhs = try visit(args[1])
                return try lhs.applying(op, to: rhs)
            default: throw .unsupportedOperation
            }
        }
    }
}
