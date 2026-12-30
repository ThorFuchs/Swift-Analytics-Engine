import Calculation
import CalculationTool
import Foundation

// The host supplies these catalog entries independently of the untrusted wire frame.
struct Host {
    let name: OperatingTool
    let scope: String
    let columns, scalars: [String]
    var currentOnly: [String] = []
    var currentColumns: [String] = []
    var edited: String? = nil
    var options: String = ""

    var old: OperatingPeriod { .init(scope + "@1", scope: scope, start: 20250101, days: 90) }
    var new: OperatingPeriod { .init(scope + "@2", scope: scope, start: 20250401, days: 90) }

    var frame: String {
        """
        {"version":2,"tool":"\(name.rawValue)","arguments":{
          "old":{"revision":"\(scope)@1","scope":"\(scope)","start":20250101,"days":90},
          "new":{"revision":"\(scope)@2","scope":"\(scope)","start":20250401,"days":90},
          "currency":"EUR"\(options)}}
        """
    }

    var reads: Set<InputReference> {
        var result = Set<InputReference>()
        for period in [old,new] {
            for c in columns + (period == new ? currentColumns : []) { result.insert(.init(ref:period.revision, column:c)) }
            for c in scalars + (period == new ? currentOnly : []) {
                result.insert(.init(ref:period.revision, column:c, row:"total"))
            }
        }
        return result
    }

    var edits: Set<InputReference> {
        guard let edited else { return [] }
        return [.init(ref:new.revision, column:edited, row:"total")]
    }

    func policy(allow: Bool = true, read: Set<InputReference>? = nil, edit: Set<InputReference>? = nil,
                cells: Int = 128, operations: Int = 50000) -> OperatingPolicy {
        let access = ToolPolicy(tools: Set(ToolName.allCases), readable: read ?? reads, editable: edit ?? edits,
                                maxCells: cells, maxOperations: operations)
        return OperatingPolicy(allowed: allow ? [name] : [], old: old, new: new, currency:"EUR", access: access)
    }

    // Only approved coordinates reach the resolver. Count resolution even on a later data failure.
    func execute(_ request: OperatingToolRequest, _ grants: OperatingPolicy,
                 _ data: CalculationSnapshot, _ calls: inout Int) throws -> OperatingReport {
        let approved = try request.authorize(grants)
        calls += 1
        var selected = [String:Table]()
        for key in approved.plan.analysis.references {
            if let source = data.columns[key.ref]?[key.column] {
                selected[key.ref, default: [:]][key.column] = source
            }
        }
        return try approved.evaluate(.init(columns:selected))
    }

    @discardableResult
    func check(_ method: OperatingMethod, _ data: CalculationSnapshot) throws -> OperatingReport {
        let study = OperatingStudy(method, old:old, new:new, currency:"EUR")
        let typed = OperatingToolRequest(study)
        let wire = try OperatingToolRequest.decode(frame.utf8)
        let plan = try typed.requirements()
        let preview = try encoder.encode(plan)
        let decoded = try encoder.encode(wire.requirements())
        precondition(preview == decoded && Set(plan.analysis.references) == reads && Set(plan.editable) == edits)
        let direct = try study.evaluate(data)
        let expected = try encoder.encode(direct)
        for request in [typed, wire] {
            var calls = 0
            let bytes = try encoder.encode(execute(request, policy(), data, &calls))
            precondition(calls == 1 && bytes == expected)
            func reject(_ p: OperatingPolicy, _ code: String, _ stale: Bool = false) throws {
                var count = 0
                do {
                    _ = try execute(request, p, stale ? .init(columns:[:]) : data, &count)
                    fatalError("Expected failure")
                } catch let failure as ToolFailure {
                    precondition(count == (stale ? 1 : 0) && failure.code == code)
                    precondition(failure.stage == (stale ? .evaluation : .authorization))
                }
            }
            try reject(policy(allow:false), "toolDenied")
            try reject(policy(cells:plan.analysis.maxCells-1), "workLimit")
            try reject(policy(operations:plan.analysis.maxOperations-1), "workLimit")
            for ref in reads {
                var grant = reads
                grant.remove(ref)
                grant.insert(.init(ref:ref.ref, column:ref.column, row:ref.row == nil ? "A" : nil))
                try reject(policy(read:grant), "inputDenied")
            }
            if !edits.isEmpty { try reject(policy(edit:[]), "overrideDenied") }
            try reject(policy(), "inputDenied", true)
        }
        for bad in [frame.replacingOccurrences(of:"\"tool\"",with:"\"extra\":1,\"tool\""),
                    frame.replacingOccurrences(of:name.rawValue,with:"unknown"),
                    frame.replacingOccurrences(of:"\"version\"",with:"\"version\":2,\"version\"")] {
            var calls = 0
            do {
                _ = try execute(.decode(bad.utf8), policy(), data, &calls)
                fatalError("Invalid request accepted")
            } catch let failure as ToolFailure {
                precondition(failure.stage == .decode && calls == 0)
            }
        }
        return direct
    }
}
