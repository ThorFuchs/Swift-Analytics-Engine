/// A request references only named inputs. Resolution belongs to the caller.
public struct InputReference: Sendable, Hashable {
    public let ref: String
    public let column: String
    /// nil requests the entire column, never a wildcard for individual cells.
    public let row: String?

    public init(ref: String, column: String, row: String? = nil) {
        self.ref = ref
        self.column = column
        self.row = row
    }
}

public enum CalculationOperation: String, Sendable, Hashable, CaseIterable, Encodable {
    case add, subtract, multiply, divide, sum, mean, weightedMean, deltaPP, npv

    var arity: Int {
        switch self {
        case .sum, .mean: 1
        default: 2
        }
    }
}

public indirect enum CalculationExpression: Sendable, Equatable {
    case decimal(String)
    case vector([String])
    case reference(InputReference)
    case call(CalculationOperation, [CalculationExpression])
}

public enum RequestError: Error, Equatable {
    case invalidDecimal, invalidReference, vectorSize, arity, treeBudget, cellBudget, roundingPolicy
}

/// This summary estimates work before any external data is read.
/// References retain order and repetitions. Resolved cells must be charged separately.
public struct CalculationRequirements: Sendable, Equatable {
    public fileprivate(set) var operations: [CalculationOperation] = []
    public fileprivate(set) var references: [InputReference] = []
    public fileprivate(set) var nodes = 0
    public fileprivate(set) var literalCells = 0
}

public struct CalculationRequest: Sendable, Equatable {
    public static let version = 1
    public let expression: CalculationExpression
    public let halfEvenScale: Int?

    public init(_ expression: CalculationExpression, halfEvenScale: Int? = nil) {
        self.expression = expression
        self.halfEvenScale = halfEvenScale
    }

    static func validIdentifier(_ name: String) -> Bool {
        name.utf8.prefix(49).count <= 48 &&
            name.wholeMatch(of: /[a-zA-Z][a-zA-Z0-9._@-]{0,47}/) != nil
    }

    static func validateDecimal(_ text: String) throws(RequestError) {
        guard text.utf8.prefix(41).count <= 40,
              text.wholeMatch(of: /-?(0|[1-9][0-9]{0,23})([.][0-9]{1,14})?/) != nil
        else { throw RequestError.invalidDecimal }
    }

    /// Structural checks only. Types, units and input access need a resolver at execution.
    public func requirements() throws -> CalculationRequirements {
        try checkedRequirements()
    }

    func checkedRequirements() throws(RequestError) -> CalculationRequirements {
        if let scale = halfEvenScale, !(0...12).contains(scale) {
            throw RequestError.roundingPolicy
        }
        var result = CalculationRequirements()

        func visit(_ node: CalculationExpression, depth: Int) throws(RequestError) {
            guard depth <= 10, result.nodes < 64 else { throw RequestError.treeBudget }
            result.nodes += 1
            switch node {
            case .decimal(let value):
                try Self.validateDecimal(value)
            case .vector(let values):
                guard (1...64).contains(values.count) else { throw RequestError.vectorSize }
                result.literalCells += values.count
                guard result.literalCells <= 128 else { throw RequestError.cellBudget }
                for value in values { try Self.validateDecimal(value) }
            case .reference(let input):
                for name in [input.ref, input.column, input.row].compactMap({ $0 }) {
                    guard Self.validIdentifier(name) else { throw RequestError.invalidReference }
                }
                result.references.append(input)
            case .call(let op, let args):
                guard args.count == op.arity else { throw RequestError.arity }
                for arg in args { try visit(arg, depth: depth + 1) }
                result.operations.append(op)
            }
        }

        try visit(expression, depth: 1)
        return result
    }
}
