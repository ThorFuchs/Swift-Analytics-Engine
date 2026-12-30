import Calculation
import CalculationTool
import Foundation

func ref(_ column: String) -> InputReference { .init(ref: "sales@1", column: column) }
func column(_ values: [String], _ unit: String = "1") -> CalculationSnapshot.Column {
    .init(unit: unit, rows: zip(["A", "B"], values).map { .init($0, decimal: $1) })
}

let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]

func check(_ bridge: RevenueBridge, _ request: ToolRequest, _ policy: ToolPolicy,
           _ snapshot: CalculationSnapshot) throws {
    let approved = try request.authorizeExactBridge(policy)
    let plan = try bridge.requirements()
    precondition(approved.plan.references == plan.references)
    let direct = try bridge.evaluateExact(snapshot)
    let authorized = try approved.evaluate(snapshot)
    let bytes = try encoder.encode(direct)
    let other = try encoder.encode(authorized)
    precondition(bytes == other)
    print(String(decoding: bytes, as: UTF8.self))
}

let bridge = RevenueBridge(oldUnits: ref("q0"), newUnits: ref("q1"),
                           oldPrice: ref("p0"), newPrice: ref("p1"), currency: "EUR")
let policy = ToolPolicy(tools: [.bridge], readable: [ref("q0"), ref("q1"), ref("p0"), ref("p1")],
                        maxCells: 128, maxOperations: 768)
let wire = """
{"version":1,"tool":"bridge","arguments":{
  "oldUnits":{"ref":"sales@1","column":"q0"},"newUnits":{"ref":"sales@1","column":"q1"},
  "oldPrice":{"ref":"sales@1","column":"p0"},"newPrice":{"ref":"sales@1","column":"p1"},"currency":"EUR"}}
"""
let request = try ToolRequest.decode(wire.utf8)
for (q0, p0) in [(["2","1"], ["3","4"]), (["80","20"], ["10","20"]),
                 (["70","20"], ["10","20"]), (["100","20"], ["10","20"]),
                 (["1","1"], ["0","0"]), (["1","1"], ["0.125","0.125"])] {
    let snapshot = CalculationSnapshot(columns: ["sales@1": [
        "q0": column(q0), "q1": column(["30","90"]),
        "p0": column(p0, "EUR"), "p1": column(["9","19"], "EUR")
    ]])
    try check(bridge, request, policy, snapshot)
}

let totals = RevenueBridge(oldUnits: ref("q0"), newUnits: ref("q1"),
                           oldRevenue: ref("r0"), newRevenue: ref("r1"), currency: "EUR")
let totalsPolicy = ToolPolicy(tools: [.bridge], readable: [ref("q0"), ref("q1"), ref("r0"), ref("r1")],
                              maxCells: 128, maxOperations: 768)
for (q0, q1, r0, r1) in [(["3"], ["3"], ["100"], ["100"]),
                         (["3","7"], ["5","9"], ["100","50"], ["31","60"])] {
    let snapshot = CalculationSnapshot(columns: ["sales@1": [
        "q0": column(q0), "q1": column(q1), "r0": column(r0, "EUR"), "r1": column(r1, "EUR")
    ]])
    try check(totals, .bridge(totals), totalsPolicy, snapshot)
}
