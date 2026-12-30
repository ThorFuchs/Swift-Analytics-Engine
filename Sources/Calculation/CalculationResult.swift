/// Stable v1 wire codes. Failures never carry a partial value.
public enum CalculationError: String, Error, Sendable, Encodable {
    case byteLimit, nestingLimit, duplicateKey, invalidRequest, unsupportedVersion
    case invalidDecimal, invalidReference, vectorSize, arity, treeBudget, cellBudget, roundingPolicy
    case unknownOperation, unsupportedOperation, expectedScalar
    case expectedVector, lengthMismatch, invalidWeights, alignment
    case expectedBasisPoints, invalidRate, cashPeriods
    case inputDenied, missingValue, invalidUnit, unitMismatch
    case divisionByZero, roundingRequired, numericLimit, outputLimit

    package init(_ error: RequestError) {
        switch error {
        case .invalidDecimal: self = .invalidDecimal
        case .invalidReference: self = .invalidReference
        case .vectorSize: self = .vectorSize
        case .arity: self = .arity
        case .treeBudget: self = .treeBudget
        case .cellBudget: self = .cellBudget
        case .roundingPolicy: self = .roundingPolicy
        }
    }
}

public enum CalculationPrecision: String, Sendable, Encodable {
    case exact, rounded
}

public struct CalculationValue: Sendable, Equatable, Encodable {
    public let ok = true
    public let value: String
    public let precision: CalculationPrecision
    public let unit: String
    public let inputs: [String]
    public let operations: [CalculationOperation]
    public let nodes: Int
    public let cells: Int
}

public struct CalculationFailure: Sendable, Equatable, Encodable {
    public let ok = false
    public let error: CalculationError
    public let nodes: Int
    public let cells: Int
}

/// Encodes as one of the two flat objects in result-v1.schema.json.
public enum CalculationResult: Sendable, Equatable, Encodable {
    case success(CalculationValue)
    case failure(CalculationFailure)

    public func encode(to encoder: any Encoder) throws {
        switch self {
        case .success(let value): try value.encode(to: encoder)
        case .failure(let failure): try failure.encode(to: encoder)
        }
    }
}
