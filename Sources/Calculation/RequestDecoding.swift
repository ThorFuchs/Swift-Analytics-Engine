extension CalculationRequest {
    /// Decode original UTF-8 bytes before any dictionary or number conversion by a caller.
    public static func decode(_ bytes: some Collection<UInt8>) throws(CalculationError) -> Self {
        let root = try RequestField.parse(bytes, maxMembers: 3)
        guard case .object(let fields) = root,
              fields.keys.allSatisfy({ ["version", "expr", "round"].contains($0) }),
              case .number(let version) = fields["version"], let expr = fields["expr"]
        else { throw .invalidRequest }
        guard version == "1" else { throw .unsupportedVersion }

        var scale: Int?
        if let rule = fields["round"] {
            guard case .object(let policy) = rule, policy.count == 2,
                  case .text("halfEven") = policy["mode"],
                  case .number(let token) = policy["scale"], let places = Int(token)
            else { throw .roundingPolicy }
            scale = places
        }
        let request = Self(try expr.expression(), halfEvenScale: scale)
        do { _ = try request.checkedRequirements() }
        catch { throw CalculationError(error) }
        return request
    }
}

package enum RequestField {
    case object([String: RequestField]), array([RequestField]), text(String), number(String), other

    package static func parse(_ bytes: some Collection<UInt8>, maxMembers: Int) throws(CalculationError) -> Self {
        guard bytes.prefix(65_537).count <= 65_536 else { throw .byteLimit }
        var reader = RequestReader(bytes: ArraySlice(bytes), maxMembers: maxMembers)
        let root = try reader.read(depth: 1)
        guard reader.next == nil else { throw .invalidRequest }
        return root
    }

    func expression() throws(CalculationError) -> CalculationExpression {
        guard case .object(let fields) = self else { throw .invalidRequest }
        switch Set(fields.keys) {
        case ["decimal"]:
            guard case .text(let value) = fields["decimal"] else { throw .invalidDecimal }
            return .decimal(value)
        case ["vector"]:
            guard case .array(let array) = fields["vector"] else { throw .vectorSize }
            var values = [String]()
            for field in array {
                guard case .text(let value) = field else { throw .invalidDecimal }
                values.append(value)
            }
            return .vector(values)
        case ["ref", "column"], ["ref", "column", "row"]:
            guard case .text(let ref) = fields["ref"], case .text(let column) = fields["column"]
            else { throw .invalidReference }
            var row: String?
            if let field = fields["row"] {
                guard case .text(let name) = field else { throw .invalidReference }
                row = name
            }
            return .reference(.init(ref: ref, column: column, row: row))
        case ["op", "args"]:
            guard case .text(let name) = fields["op"], case .array(let args) = fields["args"]
            else { throw .invalidRequest }
            guard let op = CalculationOperation(rawValue: name) else { throw .unknownOperation }
            guard args.count == op.arity else { throw .arity }
            var children = [CalculationExpression]()
            for arg in args { children.append(try arg.expression()) }
            return .call(op, children)
        default:
            throw .invalidRequest
        }
    }
}

/// Restricted JSON reader. All v1 keys and string values use ASCII, including
/// when escaped. No valid v1 object has more than three members.
private struct RequestReader {
    var bytes: ArraySlice<UInt8>
    let maxMembers: Int

    var next: UInt8? {
        mutating get {
            while let b = bytes.first, b == 32 || b == 9 || b == 10 || b == 13 {
                bytes.removeFirst()
            }
            return bytes.first
        }
    }

    mutating func take(_ byte: UInt8) -> Bool {
        guard next == byte else { return false }
        bytes.removeFirst()
        return true
    }

    mutating func read(depth: Int) throws(CalculationError) -> RequestField {
        guard let byte = next else { throw .invalidRequest }
        switch byte {
        case 123: // {
            guard depth <= 24 else { throw .nestingLimit }
            bytes.removeFirst()
            var fields = [String: RequestField]()
            if !take(125) {
                repeat {
                    guard next == 34 else { throw .invalidRequest }
                    let key = try string()
                    guard fields[key] == nil else { throw .duplicateKey }
                    guard fields.count < maxMembers, take(58) else { throw .invalidRequest }
                    fields[key] = try read(depth: depth + 1)
                } while take(44)
                guard take(125) else { throw .invalidRequest }
            }
            return .object(fields)
        case 91: // [
            guard depth <= 24 else { throw .nestingLimit }
            bytes.removeFirst()
            var values = [RequestField]()
            if !take(93) {
                repeat {
                    guard values.count < 64 else { throw .vectorSize }
                    values.append(try read(depth: depth + 1))
                } while take(44)
                guard take(93) else { throw .invalidRequest }
            }
            return .array(values)
        case 34:
            return .text(try string())
        default:
            // Only version and scale can consume a bare token, both integers.
            let token = bytes.prefix { ![9, 10, 13, 32, 44, 93, 125].contains($0) }
            guard !token.isEmpty else { throw .invalidRequest }
            bytes.removeFirst(token.count)
            guard token.count <= 20, let text = String(validating: token, as: UTF8.self),
                  text.wholeMatch(of: /-?(0|[1-9][0-9]*)/) != nil else { return .other }
            return .number(text)
        }
    }

    mutating func string() throws(CalculationError) -> String {
        bytes.removeFirst() // opening quote
        var value = [UInt8]()
        while let byte = bytes.popFirst() {
            switch byte {
            case 34: return String(decoding: value, as: UTF8.self)
            case 92:
                guard let escape = bytes.popFirst() else { throw .invalidRequest }
                switch escape {
                case 34, 47, 92: value.append(escape)
                case 98: value.append(8)
                case 102: value.append(12)
                case 110: value.append(10)
                case 114: value.append(13)
                case 116: value.append(9)
                case 117:
                    let hex = bytes.prefix(4)
                    guard hex.count == 4, hex.allSatisfy({ $0.isHexDigit }),
                          let scalar = UInt8(String(decoding: hex, as: UTF8.self), radix: 16),
                          scalar < 128 else { throw .invalidRequest }
                    value.append(scalar)
                    bytes.removeFirst(4)
                default: throw .invalidRequest
                }
            case 32...127: value.append(byte)
            default: throw .invalidRequest
            }
        }
        throw .invalidRequest
    }
}

private extension UInt8 {
    var isHexDigit: Bool {
        (48...57).contains(self) || (65...70).contains(self) || (97...102).contains(self)
    }
}
