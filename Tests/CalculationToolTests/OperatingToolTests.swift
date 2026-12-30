import Calculation
import CalculationTool
import Testing

// Adding a new v1 case would break this consumer.
private func legacy(_ tool: ToolName) -> Bool {
    switch tool {
    case .comparison, .bridge, .scenarios, .target, .periods, .investment, .statistics, .root: true
    }
}

@Test func newEnvelopeIsSeparateAndPinnedToCatalog() throws {
    #expect(ToolName.allCases.count == 8 && ToolName.allCases.allSatisfy(legacy))
    let wire = """
    {"version":2,"tool":"profit","arguments":{
      "old":{"revision":"shop@1","scope":"shop","start":20250101,"days":90},
      "new":{"revision":"shop@2","scope":"shop","start":20250401,"days":90},"currency":"EUR"}}
    """
    let request = try OperatingToolRequest.decode(wire.utf8)
    let plan = try request.requirements()
    #expect(plan.units == ["1","EUR","EUR","EUR","1","EUR","EUR","EUR"])
    #expect(throws: ToolFailure.self) { try ToolRequest.decode(wire.utf8) }
    let access = ToolPolicy(tools:Set(ToolName.allCases), readable:Set(plan.analysis.references))
    let other = OperatingPeriod("shop@2",scope:"shop",start:20250401,days:89)
    do {
        _ = try request.authorize(.init(allowed:[.profit],old:plan.old,new:other,currency:"EUR",access:access))
        Issue.record("Mismatched calendar accepted")
    } catch {
        #expect(error.stage == .authorization && error.code == "basisDenied")
    }
    #expect(throws: ToolFailure.self) { try OperatingToolRequest.decode([UInt8](repeating:32,count:65537)) }
}
