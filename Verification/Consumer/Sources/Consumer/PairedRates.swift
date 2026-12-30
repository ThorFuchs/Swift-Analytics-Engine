import Calculation

/// The garden compares two pinned series by crop. These checks are client policy.
package enum PairError: Error, Equatable {
    case rowMismatch, staleRevision, wrongColumn, accessDenied
}

package struct PairReport: Encodable {
    struct Read: Encodable {
        let coordinate: String
        let decimal: String?
        let unit: String?
    }

    package struct Entry: Encodable {
        package let id: String
        let method: String
        let displayUnit: String
        let scaleFactor: String
        let rounding: String
        let scale: Int?
        let plannedReads: [Read]
        let plannedOperations: [CalculationOperation]
        let plannedOperationCount: Int
        package let result: CalculationResult
    }

    package let entries: [Entry]
    package private(set) var affectedByCell: [String: [String]] = [:]
    package private(set) var affectedByRow: [String: [String]] = [:]

    private init(entries: [Entry]) {
        self.entries = entries
        // Index only the lineage actually returned by v1. A failure has no
        // published value. Its attempted calculation is described by the plan.
        for entry in entries {
            guard case .success(let value) = entry.result else { continue }
            var seenRows = Set<String>()
            for key in value.inputs {
                affectedByCell[key, default: []].append(entry.id)
                let row = key.split(separator: "/").dropLast().joined(separator: "/")
                if seenRows.insert(row).inserted {
                    affectedByRow[row, default: []].append(entry.id)
                }
            }
        }
    }

    package static func garden() throws -> Self {
        let crops = [
            ("basil", "7000", "4500"),
            ("sage", "6000", "7500"),
            ("mint", "6750", "6750"),
            ("dill", "6750", "0")
        ]
        var cells: [InputReference: CalculationCell] = [:]
        var pairs: [(InputReference, InputReference)] = []
        for (crop, treated, control) in crops {
            let current = InputReference(ref: "trial@2", column: "treatedBP", row: crop)
            let baseline = InputReference(ref: "trial@1", column: "controlBP", row: crop)
            cells[current] = CalculationCell(decimal: treated, unit: "bp")
            cells[baseline] = CalculationCell(decimal: control, unit: "bp")
            pairs.append((current, baseline))
        }
        let allowed = Set(cells.keys)
        let entries = try pairs.flatMap { current, baseline in
            try compare(current: current, baseline: baseline, allowed: allowed, cells: cells)
        }
        return Self(entries: entries)
    }

    package static func compare(
        current: InputReference, baseline: InputReference, allowed: Set<InputReference>,
        cells: [InputReference: CalculationCell]
    ) throws -> [Entry] {
        guard let crop = current.row, baseline.row == crop else { throw PairError.rowMismatch }
        guard current.ref == "trial@2", baseline.ref == "trial@1" else { throw PairError.staleRevision }
        guard current.column == "treatedBP", baseline.column == "controlBP" else { throw PairError.wrongColumn }
        guard allowed.contains(current), allowed.contains(baseline) else { throw PairError.accessDenied }

        func evaluate(
            _ method: String, _ request: CalculationRequest, unit: String, factor: String
        ) throws -> Entry {
            let plan = try request.requirements()
            let reads = plan.references.map { ref in
                let cell = cells[ref]
                return Read(coordinate: [ref.ref, crop, ref.column].joined(separator: "/"),
                            decimal: cell?.decimal, unit: cell?.unit)
            }
            return Entry(id: crop + "." + method, method: method, displayUnit: unit, scaleFactor: factor,
                         rounding: request.halfEvenScale == nil ? "none" : "halfEven",
                         scale: request.halfEvenScale, plannedReads: reads,
                         plannedOperations: plan.operations, plannedOperationCount: plan.operations.count,
                         result: request.evaluate(cells: cells))
        }

        let pair: [CalculationExpression] = [.reference(current), .reference(baseline)]
        let delta = CalculationRequest(.call(.deltaPP, pair))
        let points = try evaluate("deltaPP", delta, unit: "pp", factor: "0.01")
        // Require two valid basis-point cells before reporting a relative percent.
        guard case .success = points.result else { return [points] }
        let difference = CalculationExpression.call(.subtract, pair)
        let ratio = CalculationExpression.call(.divide, [difference, .reference(baseline)])
        let factor = "100"
        let percent = CalculationRequest(.call(.multiply, [ratio, .decimal(factor)]), halfEvenScale: 2)
        return [points, try evaluate("relativePercent", percent, unit: "%", factor: factor)]
    }
}
