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
    var currentSuffix = "2"

    var old: OperatingPeriod { .init(scope + "@1", scope: scope, start: 20250101, days: 90) }
    var new: OperatingPeriod { .init(scope + "@" + currentSuffix, scope: scope, start: 20250401, days: 90) }

    var frame: String {
        """
        {"version":2,"tool":"\(name.rawValue)","arguments":{
          "old":{"revision":"\(scope)@1","scope":"\(scope)","start":20250101,"days":90},
          "new":{"revision":"\(new.revision)","scope":"\(scope)","start":20250401,"days":90},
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
        var delivered: OperatingReport?
        for request in [typed, wire] {
            var calls = 0
            let limits = policy(cells:plan.analysis.maxCells, operations:plan.analysis.maxOperations)
            let result = try execute(request, limits, data, &calls)
            let bytes = try encoder.encode(result)
            let expected = try encoder.encode(study.evaluate(data))
            precondition(calls == 1 && bytes == expected)
            delivered = result
            func reject(_ p: OperatingPolicy, _ code: String, supplied: CalculationSnapshot? = nil) throws {
                var count = 0
                do {
                    _ = try execute(request, p, supplied ?? data, &count)
                    fatalError("Expected failure")
                } catch let failure as ToolFailure {
                    precondition(count == (supplied != nil ? 1 : 0) && failure.code == code)
                    precondition(failure.stage == (supplied != nil ? .evaluation : .authorization))
                }
            }
            try reject(policy(allow:false), "toolDenied")
            try reject(policy(cells:plan.analysis.maxCells-1), "workLimit")
            try reject(policy(operations:plan.analysis.maxOperations-1), "workLimit")
            for ref in reads {
                var grant = reads
                grant.remove(ref)
                try reject(policy(read:grant), "inputDenied")
                grant.insert(.init(ref:ref.ref, column:ref.column, row:ref.row == nil ? "A" : nil))
                try reject(policy(read:grant), "inputDenied")
            }
            if !edits.isEmpty {
                try reject(policy(edit:[]), "overrideDenied")
                try reject(policy(edit:[.init(ref:new.revision,column:"inventory",row:"total")]), "overrideDenied")
            }
            for other in [OperatingPeriod(new.revision,scope:"elsewhere",start:new.start,days:new.days),
                          OperatingPeriod(new.revision,scope:scope,start:new.start,days:new.days+1)] {
                try reject(.init(allowed:[name],old:old,new:other,currency:"EUR",access:policy().access), "basisDenied")
            }
            try reject(policy(), "inputDenied", supplied:.init(columns:[:]))
            var invalid = data.columns
            let key = plan.analysis.references[0]
            let source = invalid[key.ref]![key.column]!
            invalid[key.ref]![key.column] = .init(unit:source.unit,rows:[.init(source.rows[0].id,decimal:"1e2")])
            try reject(policy(), "invalidDecimal", supplied:.init(columns:invalid))
        }
        for bad in [frame.replacingOccurrences(of:#""version":2"#,with:#""version":1"#),
                    frame.replacingOccurrences(of:#""currency""#,with:#""cashMovement":"1","currency""#),
                    frame.replacingOccurrences(of:"\"tool\"",with:"\"extra\":1,\"tool\""),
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
        return delivered!
    }
}
