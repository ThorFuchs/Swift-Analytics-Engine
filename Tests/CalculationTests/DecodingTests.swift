import Calculation
import Testing

private func reject(_ text: String, _ code: CalculationError) {
    #expect(throws: code) { try CalculationRequest.decode(text.utf8) }
    guard case .failure(let failure) = CalculationRequest.evaluate(text.utf8) else {
        Issue.record("Accepted invalid request")
        return
    }
    #expect(failure.error == code)
    #expect(failure.nodes == 0 && failure.cells == 0)
}

@Test func originalBytesAndEscapedKeys() throws {
    let literal = #"{"expr":{"decim\u0061l":"-0.\u0030\u0030"},"version":1}"#
    #expect(try CalculationRequest.decode(literal.utf8) == CalculationRequest(.decimal("-0.00")))
    for text in [
        #"{"version":1,"version":1,"expr":{"decimal":"1"}}"#,
        #"{"version":1,"vers\u0069on":2,"expr":{"decimal":"1"}}"#,
        #"{"version":1,"expr":{"deci\u006dal":"1","decimal":"2"}}"#,
        #"{"version":1,"expr":{"decimal":"1"},"round":{"scale":1,"mode":"halfEven","\u0073cale":2}}"#,
        #"{"version":1,"expr":{"op":"add","args":[{"ref":"a","column":"c","row":"x","r\u006fw":"y"}]}}"#
    ] { reject(text, .duplicateKey) }
    #expect(throws: CalculationError.invalidRequest) { try CalculationRequest.decode([0xff, 0x7b]) }
}

@Test func rejectsMalformedAndAmbiguousShapes() {
    for text in [
        "", "[]", "{}", "1+2", #"{"version":1,"expr":"1+2"}"#,
        #"{"version":1,"expr":{"decimal":"1"},"unknown":true}"#,
        #"{"version":1,"expr":{"decimal":"1","vector":[]}}"#,
        #"{"version":1,"expr":{"decimal":"1",}}"#,
        #"{"version":1,"expr":{"decimal":"1"}}[]"#,
        #"{"version":1,"expr":{"decimal":"\u+031"}}"#,
        #"{"version":1,"expr":{"decimal":"\q"}}"#,
        #"{"version":01,"expr":{"decimal":"1"}}"#,
        #"{"version":1e0,"expr":{"decimal":"1"}}"#,
        #"{"version":true,"expr":{"decimal":"1"}}"#,
        #"{"version":1,"expr":{"op":"sum","args":[{"vector":["1"]},]}}"#
    ] { reject(text, .invalidRequest) }
    reject(#"{"version":2,"expr":{"decimal":"1"}}"#, .unsupportedVersion)
    reject(#"{"version":1,"expr":{"op":"run","args":[]}}"#, .unknownOperation)
    reject(#"{"version":1,"expr":{"op":"divide","args":[]}}"#, .arity)
    for token in ["0.1", "1e2", "null", #""1e5""#, #""1\n""#, #""+1""#, #""01""#] {
        reject(#"{"version":1,"expr":{"decimal":\#(token)}}"#, .invalidDecimal)
    }
    for token in ["null", "0", #""""#, #""../A""#, #""A/B""#, #""2""#] {
        reject(#"{"version":1,"expr":{"ref":"x","column":"y","row":\#(token)}}"#, .invalidReference)
    }
    for policy in ["null", "{}", #"{"mode":"halfEven","scale":1.0}"#,
                   #"{"mode":"halfEven","scale":1e0}"#, #"{"mode":"halfUp","scale":1}"#,
                   #"{"mode":"halfEven","scale":1,"extra":0}"#, #"{"mode":"halfEven","scale":-1}"#] {
        reject(#"{"version":1,"expr":{"decimal":"1"},"round":\#(policy)}"#, .roundingPolicy)
    }
}

@Test func byteAndContainerLimits() throws {
    let text = #"{"version":1,"expr":{"decimal":"0"}}"#
    for size in [65_535, 65_536, 65_537] {
        let padded = text + String(repeating: " ", count: size - text.utf8.count)
        if size > 65_536 { reject(padded, .byteLimit) }
        else { #expect(try CalculationRequest.decode(padded.utf8).expression == .decimal("0")) }
    }
    for depth in 23...25 {
        let raw = String(repeating: "[", count: depth) + String(repeating: "]", count: depth)
        reject(raw, depth > 24 ? .nestingLimit : .invalidRequest)
    }
}

@Test func decimalIdentifierAndScaleBoundaries() throws {
    for offset in -1...1 {
        let integral = String(repeating: "9", count: 24 + offset)
        let fractional = String(repeating: "9", count: 14 + offset)
        let name = String(repeating: "x", count: 48 + offset)
        let values = ["-" + integral + ".1", "-1." + fractional, "-" + integral + "." + fractional]
        for value in values {
            let text = #"{"version":1,"expr":{"decimal":"\#(value)"}}"#
            if offset > 0 { reject(text, .invalidDecimal) }
            else { #expect(try CalculationRequest.decode(text.utf8).expression == .decimal(value)) }
        }
        let ref = #"{"version":1,"expr":{"ref":"x","column":"y","row":"\#(name)"}}"#
        let rounded = #"{"version":1,"expr":{"decimal":"0"},"round":{"scale":\#(12 + offset),"mode":"halfEven"}}"#
        if offset > 0 {
            reject(ref, .invalidReference)
            reject(rounded, .roundingPolicy)
        } else {
            #expect(try CalculationRequest.decode(ref.utf8).requirements().references.first?.row == name)
            #expect(try CalculationRequest.decode(rounded.utf8).halfEvenScale == 12 + offset)
        }
    }
}

@Test func wireTreeBudgets() throws {
    func document(_ expr: String) -> String { #"{"version":1,"expr":\#(expr)}"# }
    func tree(_ nodes: Int) -> String {
        if nodes == 1 { return #"{"decimal":"1"}"# }
        // A singleton sum adds one node to a leaf without changing its value.
        if nodes == 2 { return #"{"op":"sum","args":[{"vector":["1"]}]}"# }
        let left = (nodes - 1) / 2
        return #"{"op":"add","args":[\#(tree(left)),\#(tree(nodes - 1 - left))]}"#
    }
    for count in 63...65 {
        let vector = Array(repeating: #""0""#, count: count).joined(separator: ",")
        let list = document(#"{"op":"sum","args":[{"vector":[\#(vector)]}]}"#)
        let raw = document(tree(count))
        if count > 64 {
            reject(raw, .treeBudget)
            reject(list, .vectorSize)
        } else {
            let plan = try CalculationRequest.decode(raw.utf8).requirements()
            #expect(plan.nodes == count)
            let result = try CalculationRequest.evaluate(raw.utf8).successValue()
            #expect(result.nodes == count && result.value == "32" && result.cells == count - 63)
            #expect(result.operations == plan.operations)
            #expect(try CalculationRequest.decode(list.utf8).requirements().literalCells == count)
            let sum = try CalculationRequest.evaluate(list.utf8).successValue()
            #expect(sum.value == "0" && sum.cells == count && sum.nodes == 2)
        }
    }
    reject(document(#"{"vector":[]}"#), .vectorSize)
    var expr = #"{"decimal":"1"}"#
    for depth in 1...10 {
        let result = try CalculationRequest.evaluate(document(expr).utf8).successValue()
        #expect(result.value == String(depth) && result.nodes == 2 * depth - 1)
        expr = #"{"op":"add","args":[\#(expr),{"decimal":"1"}]}"#
    }
    reject(document(expr), .treeBudget)
}

@Test func wireSpellingAndZeroProvenance() throws {
    let literal = #"{"version":1,"expr":{"decimal":"\u002d0.00"},"round":{"scale":2,"mode":"halfEven"}}"#
    let request = try CalculationRequest.decode(literal.utf8)
    #expect(request.expression == .decimal("-0.00"))
    let exact = try request.evaluate().successValue()
    #expect(exact.value == "0.00" && exact.precision == .exact)
    let tie = #"{"version":1,"expr":{"decimal":"-0.005"},"round":{"scale":2,"mode":"halfEven"}}"#
    let rounded = try CalculationRequest.evaluate(tie.utf8).successValue()
    #expect(rounded.value == "0.00" && rounded.precision == .rounded)

    // CRLF outside the document is valid JSON whitespace, charged as two bytes.
    let bytes = literal + String(repeating: " ", count: 65_536 - literal.utf8.count - 2) + "\r\n"
    #expect(try CalculationRequest.evaluate(bytes.utf8).successValue() == exact)
    reject(bytes + "\n", .byteLimit)
    reject(#"{"version":1,"expr":{"decimal":"1\u000a"}}"#, .invalidDecimal)
    reject(#"{"version":1,"expr":{"ref":"a","column":"b","row":"x\n"}}"#, .invalidReference)
}

@Test func unicodeLookalikesAndEscapedDuplicates() {
    // Fullwidth digit, Arabic-Indic digit, mathematical minus and nonbreaking space.
    for decimal in ["１", "١", "−1", "1\u{a0}", #"\uff11"#, #"\u22121"#] {
        reject(#"{"version":1,"expr":{"decimal":"\#(decimal)"}}"#, .invalidRequest)
        #expect(throws: RequestError.invalidDecimal) { try CalculationRequest(.decimal(decimal)).requirements() }
    }
    for id in ["А", "A\u{200b}", "A\u{301}", #"\u0410"#] {
        reject(#"{"version":1,"expr":{"ref":"r","column":"c","row":"\#(id)"}}"#, .invalidRequest)
        let reference = InputReference(ref: "r", column: "c", row: id)
        #expect(throws: RequestError.invalidReference) { try CalculationRequest(.reference(reference)).requirements() }
    }
    reject(#"{"version":1,"expr":{"decimаl":"1"}}"#, .invalidRequest) // Cyrillic a
    reject(#"{"version":1,"expr":{"op":"sum","\u006f\u0070":"mean","args":[]}}"#, .duplicateKey)
    reject(#"{"version":1,"expr":{"op":"sum","args":[{"vector":["1"],"v\u0065ctor":["2"]}]}}"#, .duplicateKey)
}
