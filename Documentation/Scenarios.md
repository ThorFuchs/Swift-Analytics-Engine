# CAL07 · Evaluate bounded operating scenarios and sensitivity grids

The host authorizes four observations in one revision and row, then
separately marks which roles may change. The only model computes
(price − unit cost) × units − fixed cost in a common currency. Quantities
are nonnegative and may be fractional. Overrides are decimal literals
of the original unit. Invalid, missing or unauthorized data fails the
whole plan. This polynomial has no undefined ratios.

Pass named cases (unique IDs without dots, reserving base), one axis or
two distinct axes. Axis values must be numerically unique. Check the
product with overflow reporting before expansion, then allow up to 64
alternatives plus base. Swift arrays large enough to overflow the product
are unnecessary for testing the cap. The base consumes four reads and
three operations. Each alternative adds three operations and one delta.

The stable output order is base followed by each case and its delta,
rows first with columns varying fastest. Effective replacements appear
under assumptions keyed by original coordinate. Each result references
only the unchanged observations used. Delta lineage also includes the
observed baseline. Re-running on the same snapshot changes no cells.

With fixed cost 300, unit cost 6 and price 10, profit at 100 units is 100.
For prices 9, 10, 11 and volumes 80, 120 the rows are (−60, 60), (20, 180)
and (100, 300). The same two volumes form the downside and upside cases.

Issue #8 specifies zero in the first row at 120 units. Substitution
gives (9 − 6) × 120 − 300 = 60. Zero occurs at 100 units. The tests
check both quantities. Resolution of the conflicting expectation is pending.

Run from the repository root.

```sh
swift run --package-path Verification/Analysis Example scenarios
```
