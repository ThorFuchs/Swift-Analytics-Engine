struct Scalar {
    let number: ExactScalar
    let unit: String
}

enum Operand {
    case scalar(Scalar)
    case vector(Vector)

    func asScalar() throws(CalculationError) -> Scalar {
        guard case .scalar(let scalar) = self else { throw .expectedScalar }
        return scalar
    }

    func asVector() throws(CalculationError) -> Vector {
        guard case .vector(let vector) = self else { throw .expectedVector }
        return vector
    }
}

extension CalculationOperation {
    /// Arity has already been checked by requirements().
    func apply(_ args: [Operand]) throws(CalculationError) -> Scalar {
        switch self {
        case .sum, .mean:
            let vector = try args[0].asVector()
            var result = try vector.sum()
            if self == .mean {
                result = try result.divided(by: ExactScalar(String(vector.numbers.count)))
            }
            return Scalar(number: result, unit: vector.unit)
        case .weightedMean:
            return try args[0].asVector().weightedMean(weights: args[1].asVector())
        case .npv:
            let rate = try args[0].asScalar()
            return try args[1].asVector().netPresentValue(rate: rate)
        case .add, .subtract, .deltaPP:
            let lhs = try args[0].asScalar()
            let rhs = try args[1].asScalar()
            guard lhs.unit == rhs.unit else { throw .unitMismatch }
            if self == .deltaPP {
                guard lhs.unit == "bp" else { throw .expectedBasisPoints }
                let points = try lhs.number.adding(rhs.number, subtract: true).divided(by: ExactScalar("100"))
                return Scalar(number: points, unit: "pp")
            }
            return try Scalar(number: lhs.number.adding(rhs.number, subtract: self == .subtract), unit: lhs.unit)
        case .multiply:
            let lhs = try args[0].asScalar()
            let rhs = try args[1].asScalar()
            guard lhs.unit == "1" || rhs.unit == "1" else { throw .unitMismatch }
            return try Scalar(number: lhs.number.multiplied(by: rhs.number), unit: lhs.unit == "1" ? rhs.unit : lhs.unit)
        case .divide:
            let lhs = try args[0].asScalar()
            let rhs = try args[1].asScalar()
            guard rhs.unit == "1" || lhs.unit == rhs.unit else { throw .unitMismatch }
            return try Scalar(number: lhs.number.divided(by: rhs.number), unit: rhs.unit == "1" ? lhs.unit : "1")
        }
    }
}

/// Nonempty by construction. A one-row column remains a vector.
struct Vector {
    enum Axis: Equatable {
        case positional
        case identified(String, [String])
    }

    let numbers: [ExactScalar]
    let unit: String
    let axis: Axis

    func sum() throws(CalculationError) -> ExactScalar {
        var total = try ExactScalar("0")
        for value in numbers { total = try total.adding(value) }
        return total
    }

    func weightedMean(weights: Self) throws(CalculationError) -> Scalar {
        guard numbers.count == weights.numbers.count else { throw .lengthMismatch }
        guard weights.unit == "1", !weights.numbers.contains(where: \.isNegative) else { throw .invalidWeights }
        let total = try weights.sum()
        guard !total.isZero else { throw .invalidWeights }
        guard axis == weights.axis else { throw .alignment }

        var weighted = try ExactScalar("0")
        for (value, weight) in zip(numbers, weights.numbers) {
            weighted = try weighted.adding(value.multiplied(by: weight))
        }
        return try Scalar(number: weighted.divided(by: total), unit: unit)
    }

    func netPresentValue(rate: Scalar) throws(CalculationError) -> Scalar {
        let factor = try ExactScalar("1").adding(rate.number)
        guard rate.unit == "1", !factor.isNegative, !factor.isZero else { throw .invalidRate }
        guard numbers.count >= 2 else { throw .cashPeriods }
        if case .identified(_, let ids) = axis {
            for (index, id) in ids.enumerated() where id != "t\(index)" { throw .cashPeriods }
        }

        // Discount the future balance by one period before adding each flow,
        // ending with the undiscounted payment at t0.
        var balance = try ExactScalar("0")
        for flow in numbers.reversed() {
            balance = try flow.adding(balance.divided(by: factor))
        }
        return Scalar(number: balance, unit: unit)
    }
}
