import Calculation
import Testing

func ref(_ name: String, _ row: String? = nil, revision: String = "case@1") -> InputReference {
    .init(ref: revision, column: name, row: row)
}

func column(_ values: [String?], _ unit: String = "1", ids: [String]? = nil) -> CalculationSnapshot.Column {
    .init(unit: unit, rows: values.enumerated().map { .init(ids?[$0.offset] ?? "r\($0.offset)", decimal: $0.element) })
}

func data(_ columns: [String: CalculationSnapshot.Column]) -> CalculationSnapshot {
    .init(columns: ["case@1": columns])
}

@Test func businessBases() throws {
    let a = ref("now", "r0")
    let b = ref("prior", "r0")
    let request = BusinessComparison("retention", basis: .time, current: a, baseline: b,
                                     unit: "bp", metrics: [.absolute, .points, .growth])
    let snapshot = data(["now": column(["7000"], "bp"), "prior": column(["4500"], "bp"),
                         "peer": column(["8000"], "bp")])
    let time = try request.evaluate(snapshot)
    #expect(time["points"]?.value == "25.00" && time["points"]?.precision == .exact)
    #expect(time["growth"]?.value == "55.56" && time["growth"]?.precision == .rounded)
    let peer = try BusinessComparison("retention", basis: .benchmark, current: a, baseline: ref("peer", "r0"),
                                      unit: "bp", metrics: [.growth]).evaluate(snapshot)
    #expect(peer["growth"]?.value == "-12.50")
    #expect(peer.plan.assumptions["basis"] != time.plan.assumptions["basis"])
    #expect(peer.affected(by: "case@1/r0/prior").isEmpty)
    let flat = try BusinessComparison("flat", basis: .time, current: a, baseline: a, unit: "bp",
                                      metrics: [.growth]).evaluate(snapshot)
    #expect(flat.cells == 2 && flat["growth"]?.inputs.count == 1 && flat["growth"]?.value == "0.00")
    for base in ["0", "-1"] {
        let r = try request.evaluate(data(["now": column(["7000"], "bp"), "prior": column([base], "bp")]))
        #expect(r["absolute"]?.value == (base == "0" ? "7000.00" : "7001.00"))
        #expect(r["growth"]?.undefined == (base == "0" ? .zeroBase : .negativeBase))
        #expect(r["growth"]?.value == nil)
    }
    #expect(throws: CalculationError.unitMismatch) { try request.evaluate(data(["now": column(["1"])])) }
    #expect(throws: CalculationError.inputDenied) { try request.evaluate(data([:])) }
    #expect(throws: CalculationError.missingValue) { try request.evaluate(data(["now": column([nil], "bp")])) }
}

@Test func marginShareAndRateLimits() throws {
    let margin = BusinessComparison("margin", basis: .composition, current: ref("a","r0"),
                                    baseline: ref("b","r0"), unit: "EUR", metrics: [.grossMargin, .share])
    let result = try margin.evaluate(data(["a": column(["120"], "EUR"), "b": column(["90"], "EUR")]))
    #expect(result["grossMargin"]?.value == "25.00" && result["share"]?.value == "133.33")
    let rate = BusinessComparison("mix", basis: .composition, current: ref("bp"), baseline: ref("w"),
                                  unit: "bp", metrics: [.weightedRate])
    let r = try rate.evaluate(data(["bp": column(["2000","4000"], "bp"), "w": column(["1","3"])]))
    #expect(r["weightedRate"]?.value == "35.00")
    #expect(throws: CalculationError.alignment) {
        try rate.evaluate(data(["bp": column(["1"], "bp"), "w": column(["1"], ids: ["other"])]))
    }
    let full = Array(repeating: "1", count: 64)
    let max = try rate.evaluate(data(["bp": column(full, "bp"), "w": column(full)]))
    #expect(max.cells == 128 && max.operations == max.plan.maxOperations)
    #expect(throws: CalculationError.vectorSize) {
        try rate.evaluate(data(["bp": column(full + ["1"], "bp"), "w": column(full)]))
    }
}
