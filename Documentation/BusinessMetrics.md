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
