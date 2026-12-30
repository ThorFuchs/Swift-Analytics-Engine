import Calculation
import Consumer
import Testing

@Test func pairedRatesKeepUnitsPrecisionAndReadCounts() throws {
    let report = try PairReport.garden()
    #expect(report.entries.count == 8)
    for (crop, points, percent) in [
        ("basil", "25", "55.56"), ("sage", "-15", "-20.00"),
        ("mint", "0", "0.00"), ("dill", "67.5", nil)
    ] {
        let inputs = ["trial@2/\(crop)/treatedBP", "trial@1/\(crop)/controlBP"]
        let delta = try #require(report.entries.first { $0.id == crop + ".deltaPP" })
        guard case .success(let value) = delta.result else {
            Issue.record("Expected a delta for \(crop)")
            continue
        }
        #expect(value.value == points && value.unit == "pp" && value.precision == .exact)
        #expect(value.inputs == inputs && value.operations == [.deltaPP])
        #expect(value.nodes == 3 && value.cells == 2)

        let relative = try #require(report.entries.first { $0.id == crop + ".relativePercent" })
        switch (relative.result, percent) {
        case (.success(let change), .some(let expected)):
            #expect(change.value == expected && change.unit == "1")
            #expect(change.precision == (crop == "basil" ? .rounded : .exact))
            #expect(change.inputs == inputs && change.cells == 3 && change.nodes == 7)
            #expect(change.operations == [.subtract, .divide, .multiply])
        case (.failure(let failure), nil):
            #expect(failure.error == .divisionByZero && failure.nodes == 6 && failure.cells == 3)
        default:
            Issue.record("Unexpected relative result for \(crop)")
        }
    }
}

@Test func removalSelectsOnlyPublishedResultsWithThatLineage() throws {
    let report = try PairReport.garden()
    let mint = ["mint.deltaPP", "mint.relativePercent"]
    #expect(report.affectedByCell["trial@1/mint/controlBP"] == mint)
    #expect(report.affectedByRow["trial@1/mint"] == mint)
    #expect(report.affectedByCell["trial@2/mint/treatedBP"] == mint)
    #expect(report.affectedByCell["trial@2/dill/treatedBP"] == ["dill.deltaPP"])
    #expect(report.affectedByRow["trial@3/mint"] == nil)
}

private let treated = InputReference(ref: "trial@2", column: "treatedBP", row: "mint")
private let control = InputReference(ref: "trial@1", column: "controlBP", row: "mint")
private let equalRate = CalculationCell(decimal: "6750", unit: "bp")

@Test func clientChecksRowRevisionColumnAndPermissionBeforeEvaluation() {
    let otherRow = InputReference(ref: "trial@1", column: "controlBP", row: "dill")
    let stale = InputReference(ref: "trial@0", column: "controlBP", row: "mint")
    let wrong = InputReference(ref: "trial@1", column: "treatedBP", row: "mint")
    for (baseline, error) in [(otherRow, PairError.rowMismatch), (stale, .staleRevision),
                              (wrong, .wrongColumn), (control, .accessDenied)] {
        let allowed: Set<InputReference> = baseline == control ? [treated] : [treated, baseline]
        #expect(throws: error) {
            try PairReport.compare(current: treated, baseline: baseline, allowed: allowed,
                                   cells: [treated: equalRate, baseline: equalRate])
        }
    }
}

@Test func evaluatorRejectsMissingNullAndInvalidUnitsWithoutSubstitution() throws {
    let substitute = InputReference(ref: "trial@1", column: "controlBP", row: "sage")
    let points = CalculationCell(decimal: "6750", unit: "pp")
    let cases: [(CalculationCell, CalculationCell?, CalculationError)] = [
        (equalRate, nil, .inputDenied),
        (equalRate, .init(decimal: nil, unit: "bp"), .missingValue),
        (equalRate, .init(decimal: "6750", unit: ""), .invalidUnit),
        (equalRate, points, .unitMismatch),
        (points, points, .expectedBasisPoints)
    ]
    for (current, baseline, error) in cases {
        var cells = [treated: current, substitute: equalRate]
        cells[control] = baseline
        let results = try PairReport.compare(current: treated, baseline: control,
                                             allowed: [treated, control, substitute], cells: cells)
        #expect(results.count == 1)
        guard case .failure(let failure) = results.first?.result else {
            Issue.record("Expected \(error)")
            continue
        }
        #expect(failure.error == error)
    }
}
