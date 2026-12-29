/// Caller-owned data, keyed first by exact revision and then by column name.
/// Each column carries its own row order. No sorting or implicit joins occur.
public struct CalculationSnapshot: Sendable {
    public struct Row: Sendable, Equatable {
        public let id: String
        /// A selected null is distinct from an absent row and from "0".
        public let decimal: String?

        public init(_ id: String, decimal: String?) {
            self.id = id
            self.decimal = decimal
        }
    }

    public struct Column: Sendable, Equatable {
        public let unit: String
        public let rows: [Row]

        public init(unit: String = "1", rows: [Row]) {
            self.unit = unit
            self.rows = rows
        }
    }

    public let columns: [String: [String: Column]]
    private let cells: [InputReference: CalculationCell]?

    public init(columns: [String: [String: Column]]) {
        self.columns = columns
        self.cells = nil
    }

    // CAL01 cell maps never grant access to an entire column.
    init(cells: [InputReference: CalculationCell]) {
        self.cells = cells
        self.columns = [:]
    }

    /// Resolve identity and shape only. Decimal values are read during execution.
    func selection(_ input: InputReference) throws(CalculationError) -> Column {
        if let cells {
            guard let row = input.row else { throw .expectedScalar }
            guard let cell = cells[input] else { throw .inputDenied }
            return Column(unit: cell.unit, rows: [Row(row, decimal: cell.decimal)])
        }
        guard let column = columns[input.ref]?[input.column], !column.rows.isEmpty else {
            throw .inputDenied
        }
        guard column.rows.count <= 64 else { throw .vectorSize }
        var seen = Set<String>()
        for row in column.rows {
            guard CalculationRequest.validIdentifier(row.id), seen.insert(row.id).inserted else {
                throw .invalidReference
            }
        }
        guard let id = input.row else { return column }
        guard let row = column.rows.first(where: { $0.id == id }) else { throw .inputDenied }
        return Column(unit: column.unit, rows: [row])
    }
}
