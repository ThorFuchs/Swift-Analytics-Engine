import Calculation
import Testing

struct LevelAndGrowthTests {
    private let prior = Period(2024)
    private let final = Period(2025)
    private let a = (start: 40, end: 45)
    private let b = (start: 20, end: 28)

    private func snapshot(firstA: Period?, firstB: Period?, unitB: String = "items") -> CalculationSnapshot {
        func rows(_ first: Period?, _ counts: (start: Int, end: Int)) -> [CalculationSnapshot.Row] {
            let history = first.map { [CalculationSnapshot.Row($0.id, decimal: String(counts.start))] } ?? []
            return history + [.init(final.id, decimal: String(counts.end))]
        }
        return .init(columns: ["counts@1": [
            "A": .init(unit: "items", rows: rows(firstA, a)),
            "B": .init(unit: unitB, rows: rows(firstB, b))
        ]])
    }

    private var level: BusinessComparison {
        BusinessComparison("count", basis: .benchmark,
                           current: .init(ref: "counts@1", column: "A", row: final.id),
                           baseline: .init(ref: "counts@1", column: "B", row: final.id),
                           unit: "items", metrics: [.absolute], scale: 0)
    }

    private func series(_ column: String, _ periods: [Period], unit: String = "items") -> PeriodSeries {
        PeriodSeries(.init(ref: "counts@1", column: column), periods: periods, unit: unit, window: 1)
    }

    @Test func finalRowAloneEstablishesOnlyTheLevel() throws {
        let data = snapshot(firstA: nil, firstB: nil)
        let plan = try level.requirements()
        #expect(plan.assumptions["basis"] == "benchmark")
        #expect(plan.coordinates == ["counts@1/y2025year1/A", "counts@1/y2025year1/B"])
        let report = try level.evaluate(data)
        #expect(report.results.map(\.id) == ["absolute"])
        let difference = try #require(report["absolute"])
        #expect(difference.value == "17" && difference.precision == .exact)
        #expect(difference.unit == "items" && difference.inputs == plan.coordinates)
        for column in ["A", "B"] {
            #expect(throws: AnalysisError.invalidPlan) {
                try series(column, [final]).requirements()
            }
        }
    }

    @Test func sameEndpointsGiveOppositeRankings() throws {
        let data = snapshot(firstA: prior, firstB: prior)
        let benchmark = try level.evaluate(data)
        #expect(benchmark["absolute"]?.value == String(a.end - b.end))
        #expect(benchmark["absolute"]?.inputs == ["counts@1/y2025year1/A", "counts@1/y2025year1/B"])

        // Independent integer reference for positive counts. Compare ratios by cross multiplication.
        #expect(a.end > b.end)
        #expect((a.end - a.start) * b.start < (b.end - b.start) * a.start)
        for (column, counts, numerator, denominator, percent) in [
            ("A", a, 25, 2, "12.50"), ("B", b, 40, 1, "40.00")
        ] {
            let request = series(column, [prior, final])
            let plan = try request.requirements()
            #expect(plan.coordinates == ["counts@1/*/" + column])
            let report = try request.evaluate(data).analysis
            let change = try #require(report["annualChange.y2025year1"])
            let growth = try #require(report["yearOverYear.y2025year1"])
            let inputs = ["counts@1/y2024year1/" + column, "counts@1/y2025year1/" + column]
            #expect(change.inputs == inputs && growth.inputs == inputs)
            #expect(benchmark.affected(by: inputs[0]).isEmpty)
            #expect(benchmark.affected(by: inputs[1]) == ["absolute"])
            #expect(change.unit == "items" && growth.unit == "%")
            #expect(change.precision == .exact && growth.precision == .exact)
            let delta = counts.end - counts.start
            #expect(change.value == "\(delta).00")
            #expect(100 * delta * denominator == numerator * counts.start)
            #expect(growth.value == percent)
        }
    }

    @Test func missingOrMisdatedBaselineOnlyInvalidatesItsOwnSeries() throws {
        for firstA in [nil, Period(2023)] {
            let data = snapshot(firstA: firstA, firstB: prior)
            #expect(try level.evaluate(data)["absolute"]?.value == "17")
            #expect(throws: CalculationError.alignment) {
                try series("A", [prior, final]).evaluate(data)
            }
            let other = try series("B", [prior, final]).evaluate(data).analysis
            #expect(other["yearOverYear.y2025year1"]?.value == "40.00")
        }
    }

    @Test func benchmarkRequiresTheSameYear() {
        let mixed = BusinessComparison("count", basis: .benchmark, current: level.current,
                                       baseline: .init(ref: "counts@1", column: "B", row: prior.id),
                                       unit: "items", metrics: [.absolute])
        #expect(throws: CalculationError.alignment) { try mixed.requirements() }
    }

    @Test func incompatibleLevelsStillAllowGrowthInEachOriginalUnit() throws {
        let data = snapshot(firstA: prior, firstB: prior, unitB: "boxes")
        #expect(throws: CalculationError.unitMismatch) { try level.evaluate(data) }
        #expect(throws: CalculationError.unitMismatch) { try series("B", [prior, final]).evaluate(data) }
        let items = try series("A", [prior, final]).evaluate(data).analysis
        let boxes = try series("B", [prior, final], unit: "boxes").evaluate(data).analysis
        #expect(items["yearOverYear.y2025year1"]?.value == "12.50")
        #expect(boxes["yearOverYear.y2025year1"]?.value == "40.00")
        #expect(boxes["annualChange.y2025year1"]?.unit == "boxes")
    }
}
