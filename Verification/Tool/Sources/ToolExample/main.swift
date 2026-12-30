import Calculation
import CalculationTool
import Foundation

// Host-owned permissions, independent of the request and its plan.
func ref(_ revision: String, _ column: String, _ row: String? = nil) -> InputReference {
    InputReference(ref: revision, column: column, row: row)
}

let policy = ToolPolicy(tools: Set(ToolName.allCases), readable: [
    ref("rates@1", "bp", "A"), ref("rates@2", "bp", "A"),
    ref("sales@1", "q0"), ref("sales@1", "q1"), ref("sales@1", "p0"), ref("sales@1", "p1"),
    ref("sales@1", "p1", "standard"), ref("sales@1", "p1", "premium"),
    ref("shop@1", "price", "A"), ref("shop@1", "cost", "A"),
    ref("shop@1", "units", "A"), ref("shop@1", "fixed", "A"),
    ref("annual@1", "sales"), ref("project@1", "cash"), ref("project@1", "rate", "base"),
    ref("batch@1", "x"), ref("batch@1", "y"), ref("batch@1", "n", "A")
], editable: [ref("shop@1", "price", "A"), ref("shop@1", "units", "A"), ref("project@1", "rate", "base")])

func snapshot(for approved: PreparedTool) -> CalculationSnapshot {
    typealias Column = CalculationSnapshot.Column
    func column(_ unit: String, _ ids: [String], _ values: [String]) -> Column {
        Column(unit: unit, rows: zip(ids, values).map { .init($0, decimal: $1) })
    }

    let products = ["standard", "premium"]
    let ids = ["A", "B", "C", "D"]
    let fixture: [String: [String: Column]] = [
        "rates@1": ["bp": column("bp", ["A"], ["4500"])],
        "rates@2": ["bp": column("bp", ["A"], ["7000"])],
        "sales@1": [
            "q0": column("1", products, ["80", "20"]), "q1": column("1", products, ["30", "90"]),
            "p0": column("EUR", products, ["10", "20"]), "p1": column("EUR", products, ["9", "19"])
        ],
        "shop@1": [
            "price": column("EUR", ["A"], ["10"]), "cost": column("EUR", ["A"], ["6"]),
            "units": column("1", ["A"], ["100"]), "fixed": column("EUR", ["A"], ["300"])
        ],
        "annual@1": ["sales": column("EUR", ["y2020year1", "y2021year1", "y2022year1"], ["100", "110", "150"])],
        "project@1": ["cash": column("EUR", ["t0", "t1", "t2"], ["-100", "230", "-132"]),
                      "rate": column("1", ["base"], ["0.1"])],
        "batch@1": ["x": column("s", ids, ["1", "2", "2", "5"]), "y": column("m", ids, ["5", "4", "4", "1"]),
                    "n": column("1", ["A"], ["2"])]
    ]
    var selected: [String: [String: Column]] = [:]
    for key in approved.plan.references {
        guard let source = fixture[key.ref]?[key.column] else { continue }
        let rows = source.rows.filter { row in
            approved.plan.references.contains {
                $0.ref == key.ref && $0.column == key.column && ($0.row == nil || $0.row == row.id)
            }
        }
        selected[key.ref, default: [:]][key.column] = Column(unit: source.unit, rows: rows)
    }
    return CalculationSnapshot(columns: selected)
}

let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]

func emit(_ object: some Encodable) throws {
    print(String(decoding: try encoder.encode(object), as: UTF8.self))
}

// One curated example per line. A production transport must bound frames
// before buffering and obtain fresh authorization for every call.
while let line = readLine() {
    do {
        let request = try ToolRequest.decode(line.utf8)
        let approved = try request.authorize(policy)
        if CommandLine.arguments.contains("--plan") {
            try emit(approved)
        } else {
            try emit(approved.evaluate(snapshot(for: approved)))
        }
    } catch let failure as ToolFailure {
        try emit(failure)
    }
}
