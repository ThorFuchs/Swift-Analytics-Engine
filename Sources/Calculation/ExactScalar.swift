/// A reduced signed fraction. No intermediate result has a display scale.
struct ExactScalar: Sendable {
    let isNegative: Bool
    var isZero: Bool { numerator == .zero }
    private let numerator: Magnitude
    private let denominator: Magnitude

    init(_ text: String) throws(CalculationError) {
        do { try CalculationRequest.validateDecimal(text) }
        catch { throw .invalidDecimal }
        let parts = text.drop(while: { $0 == "-" }).split(separator: ".")
        let scale = parts.count == 2 ? parts[1].count : 0
        try self.init(text.hasPrefix("-"), Magnitude(parts.joined()), .powerOfTen(scale))
    }

    private init(_ negative: Bool, _ n: Magnitude, _ d: Magnitude) throws(CalculationError) {
        guard d != .zero else { throw .divisionByZero }
        // Match v1 before cancellation, including cross products in addition.
        guard n.digits <= 1024, d.digits <= 1024 else { throw .numericLimit }
        self.isNegative = negative && n != .zero
        var a = n
        var b = d
        while b != .zero {
            (a, b) = (b, a.dividing(by: b).remainder)
        }
        numerator = n.dividing(by: a).quotient
        denominator = d.dividing(by: a).quotient
    }

    func adding(_ other: Self, subtract: Bool = false) throws(CalculationError) -> Self {
        let left = numerator * other.denominator
        let right = other.numerator * denominator
        let bottom = denominator * other.denominator
        let rightNegative = other.isNegative != subtract
        if isNegative == rightNegative {
            return try Self(isNegative, left + right, bottom)
        }
        if left < right { return try Self(rightNegative, right - left, bottom) }
        return try Self(isNegative, left - right, bottom)
    }

    func multiplied(by other: Self) throws(CalculationError) -> Self {
        try Self(isNegative != other.isNegative, numerator * other.numerator, denominator * other.denominator)
    }

    func divided(by other: Self) throws(CalculationError) -> Self {
        try Self(isNegative != other.isNegative, numerator * other.denominator, denominator * other.numerator)
    }

    /// A reduced denominator must divide a power of ten for an exact decimal.
    private func exactScale() throws(CalculationError) -> Int {
        var rest = denominator
        var scale = 0
        for prime: Int64 in [2, 5] {
            var count = 0
            while rest.isMultiple(of: prime) {
                rest = rest.dividing(by: Magnitude([prime])).quotient
                count += 1
            }
            scale = max(scale, count)
        }
        guard rest == .one else { throw .roundingRequired }
        guard scale <= 96 else { throw .outputLimit }
        return scale
    }

    func display(scale requested: Int?) throws(CalculationError) -> (String, CalculationPrecision) {
        let scale: Int
        if let requested { scale = requested } else { scale = try exactScale() }
        let scaled = numerator * .powerOfTen(scale)
        let (quotient, remainder) = scaled.dividing(by: denominator)
        var whole = quotient
        let twice = remainder + remainder
        if twice > denominator || (twice == denominator && !whole.isMultiple(of: 2)) {
            whole = whole + .one
        }
        guard whole.digits <= 128 else { throw .outputLimit }
        var text = whole.text
        if scale > 0 {
            text = String(repeating: "0", count: max(0, scale + 1 - text.count)) + text
            text.insert(".", at: text.index(text.endIndex, offsetBy: -scale))
        }
        if isNegative && whole != .zero { text = "-" + text }
        return (text, remainder == .zero ? .exact : .rounded)
    }
}

/// Nonnegative base-10^9 limbs, least significant first, zero represented by [].
/// Each multiply-accumulate is below 10^18. Operands have at most 1024 digits,
/// so even an unreduced sum of products needs at most 2049 digits.
private struct Magnitude: Sendable, Comparable {
    private static let base: Int64 = 1_000_000_000
    private var limbs: [Int64]
    static let zero = Self([])
    static let one = Self([1])

    init(_ limbs: [Int64]) {
        self.limbs = limbs
        while self.limbs.last == 0 { self.limbs.removeLast() }
    }

    init(_ digits: String) {
        var value = Self.zero
        for digit in digits.utf8 {
            value = value * Self([10]) + Self([Int64(digit - 48)])
        }
        self = value
    }

    static func powerOfTen(_ scale: Int) -> Self {
        var limbs = [Int64](repeating: 0, count: scale / 9)
        limbs.append((0..<(scale % 9)).reduce(Int64(1)) { value, _ in value * 10 })
        return Self(limbs)
    }

    var digits: Int { max(0, limbs.count - 1) * 9 + String(limbs.last ?? 0).count }

    var text: String {
        var result = String(limbs.last ?? 0)
        for limb in limbs.dropLast().reversed() {
            let block = String(limb)
            result += String(repeating: "0", count: 9 - block.count) + block
        }
        return result
    }

    // Only called for factors of the base.
    func isMultiple(of factor: Int64) -> Bool { (limbs.first ?? 0) % factor == 0 }

    static func < (a: Self, b: Self) -> Bool {
        if a.limbs.count != b.limbs.count { return a.limbs.count < b.limbs.count }
        return a.limbs.reversed().lexicographicallyPrecedes(b.limbs.reversed())
    }

    static func + (a: Self, b: Self) -> Self {
        var result = [Int64]()
        var carry: Int64 = 0
        for i in 0..<max(a.limbs.count, b.limbs.count) {
            if i < a.limbs.count { carry += a.limbs[i] }
            if i < b.limbs.count { carry += b.limbs[i] }
            result.append(carry % base)
            carry /= base
        }
        result.append(carry)
        return Self(result)
    }

    static func - (a: Self, b: Self) -> Self {
        var result = a.limbs
        var borrow: Int64 = 0
        for i in result.indices {
            let diff = result[i] - borrow - (i < b.limbs.count ? b.limbs[i] : 0)
            borrow = diff < 0 ? 1 : 0
            result[i] = diff + borrow * base
        }
        return Self(result)
    }

    static func * (a: Self, b: Self) -> Self {
        var result = [Int64](repeating: 0, count: a.limbs.count + b.limbs.count)
        for (i, x) in a.limbs.enumerated() {
            var carry: Int64 = 0
            for (j, y) in b.limbs.enumerated() {
                let product = x * y + result[i + j] + carry
                result[i + j] = product % base
                carry = product / base
            }
            result[i + b.limbs.count] = carry
        }
        return Self(result)
    }

    func dividing(by divisor: Self) -> (quotient: Self, remainder: Self) {
        if self < divisor { return (.zero, self) }
        if divisor == .one { return (self, .zero) }
        if self == divisor { return (.one, .zero) }
        if divisor.limbs.count == 1 {
            var quotient = limbs
            var rest: Int64 = 0
            for i in limbs.indices.reversed() {
                let chunk = rest * Self.base + limbs[i]
                quotient[i] = chunk / divisor.limbs[0]
                rest = chunk % divisor.limbs[0]
            }
            return (Self(quotient), Self([rest]))
        }

        // Long division. The previous remainder was smaller than the divisor,
        // so the next quotient limb is strictly less than the base.
        let width = limbs.count - divisor.limbs.count + 1
        var quotient = [Int64](repeating: 0, count: width)
        var rest = Self(Array(limbs[width...]))
        for i in quotient.indices.reversed() {
            if rest != .zero || limbs[i] != 0 { rest.limbs.insert(limbs[i], at: 0) }
            if rest < divisor { continue }
            var lower: Int64 = 1
            // Dividing by only the leading limb underestimates the divisor.
            let top = divisor.limbs.count - 1
            var head = rest.limbs[top]
            if rest.limbs.count > divisor.limbs.count {
                head += rest.limbs[top + 1] * Self.base
            }
            var upper = min(Self.base, head / divisor.limbs[top] + 1)
            while lower + 1 < upper {
                let mid = (lower + upper) / 2
                if divisor * Self([mid]) <= rest { lower = mid } else { upper = mid }
            }
            quotient[i] = lower
            rest = rest - divisor * Self([lower])
        }
        return (Self(quotient), rest)
    }
}

extension ExactScalar {
    /// Lattice indices are nonnegative offsets from the lower bound.
    func latticeIndex(up: Bool) throws -> Self {
        guard !isNegative else { throw AnalysisError.domain }
        let (whole, rest) = numerator.dividing(by: denominator)
        return try Self(false, up && rest != .zero ? whole + .one : whole, .one)
    }
}

extension ExactScalar {
    var fraction: String { (isNegative ? "-" : "") + numerator.text + "/" + denominator.text }

    // Only search coordinates are projected onto the decimal lattice.
    // Residuals and the values whose roots are sought remain rational.
    func grid(_ digits: Int) throws -> Self {
        let factor = Magnitude.powerOfTen(digits)
        let (q, r) = (numerator * factor).dividing(by: denominator)
        return try Self(isNegative, r + r >= denominator ? q + .one : q, factor)
    }
}

/// Canonical base-ten integers for an exact rational. No permissive JSON decoder.
public struct CanonicalFraction: Sendable, Equatable, Encodable {
    public let numerator: String
    public let denominator: String

    fileprivate init(reducedNumerator: String, positiveDenominator: String) {
        numerator = reducedNumerator
        denominator = positiveDenominator
    }

    /// Check a supplied representation without silently reducing or normalizing it.
    public init(numerator: String, denominator: String) throws(CalculationError) {
        self = try ExactScalar.validated(numerator, denominator).canonical
    }

    /// Validate the complete display claim against the fraction, including padding.
    public func validate(value: String, scale: Int, precision: CalculationPrecision) throws(CalculationError) {
        guard (0...12).contains(scale) else { throw .roundingPolicy }
        guard value.utf8.prefix(131).count <= 130 else { throw .outputLimit }
        let expected = try ExactScalar.validated(numerator, denominator).display(scale: scale)
        guard expected.0 == value, expected.1 == precision else { throw .invalidDecimal }
    }
}

extension ExactScalar {
    var canonical: CanonicalFraction {
        CanonicalFraction(reducedNumerator: (isNegative ? "-" : "") + numerator.text,
                          positiveDenominator: denominator.text)
    }

    fileprivate static func validated(_ n: String, _ d: String) throws(CalculationError) -> Self {
        let negative = n.utf8.first == 45
        let digits = n.utf8.dropFirst(negative ? 1 : 0)
        guard digits.prefix(1025).count <= 1024, d.utf8.prefix(1025).count <= 1024 else { throw .numericLimit }
        guard !digits.isEmpty, !d.isEmpty, digits.allSatisfy({ (48...57).contains($0) }),
              d.utf8.allSatisfy({ (48...57).contains($0) }) else { throw .invalidDecimal }
        let number = try Self(negative, Magnitude(String(decoding: digits, as: UTF8.self)), Magnitude(d))
        let reduced = number.canonical
        guard reduced.numerator == n, reduced.denominator == d else { throw .invalidDecimal }
        return number
    }
}
