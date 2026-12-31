# CAL05 · Add typed comparisons with explicit bases and per-result work

The separate client (`Example probe`) uses only public APIs. A standalone
third yields roundingRequired or 0.33 rounded at scale 2. Within one tree,
(1/3) × 3 is exactly 1. The integer 9223372036854775809 survives unchanged.
The public result only carries display text. A multi-result calculation
needs to reuse partials without reparsing that text. Keep the existing
bounded rational backend and add typed plans and reports alongside v1.

Call `requirements()` before resolving any data. Check every ordered
reference against host permissions. A star in the printed coordinates
means the whole column. The plan names the method revision, assumptions,
requested operations and conservative limits. Repeating a selection costs
another read. `evaluate` accepts only an immutable snapshot. The report
shares the plan, input units and totals across results. Use the pair
(plan, result ID) as the identity of a metric. Use `affected(by:)` on
the exact revision/row/column, never on a matching decimal.

Reports count decimal reads and rational arithmetic steps. A shared
intermediate contributes once to the total and once to each dependent
metric. Distinct lineage follows read order. These counters exclude
formatting, identity checks and collection bookkeeping. Plans allow at
most 128 reads and 50,000 arithmetic steps with smaller per-method caps.
The existing 64-row snapshot, identifier, input digit, rational and
output limits apply. Half-even scale 0–12 affects final display only.
Structural, access, unit and null errors throw. An undefined metric has
a reason and no decimal or precision.

For time and benchmark comparisons use the same row ID, explicit
revisions and column roles. Absolute change retains units. Growth is
100 × change / baseline. 10,000 bp represents fraction 1, or 100%.
A bp change divided by 100 gives pp. Share uses 100 × part / whole.
Margin uses 100 × (revenue − cost) / revenue. Nonpositive denominators
make these ratios undefined while differences remain usable.
Weighted rates consume two ordered columns of the same revision,
bp and nonnegative unitless weights with a positive sum. Output is
percent. At 64 rows that costs 128 reads and 194 steps. Scalar requests
read two cells and reserve three steps per distinct metric.

Run from the repository root.

```sh
swift run --package-path Verification/Analysis Example metrics
```

## Final level and annual growth

The [consumer regression](../Verification/Consumer/Tests/ConsumerTests/LevelAndGrowthTests.swift)
uses the same final observations for two questions.

| Counter | 2024 (items) | 2025 (items) | Change (items) | Annual growth |
| --- | ---: | ---: | ---: | ---: |
| A | 40 | 45 | +5 | 12.5% |
| B | 20 | 28 | +8 | 40% |

With just 2025, `BusinessComparison` on a benchmark basis gives `absolute`
of 17 items for A minus B. With both years, each [PeriodSeries](Periods.md)
returns `annualChange.y2025year1` and `yearOverYear.y2025year1` under its
own column plan. B grew faster because 8/20 exceeds 5/40.

A one-year plan fails with `invalidPlan`. If A lacks the requested 2024
row, its two-year evaluation fails with `alignment`. The final difference
and B's growth remain available. Comparing different years as one level
also fails with `alignment`. If B counts boxes, subtracting boxes from
items fails with `unitMismatch`. Each series still supports annual growth
when evaluated in its own unit.

```sh
swift test --package-path Verification/Consumer --filter LevelAndGrowthTests
```
