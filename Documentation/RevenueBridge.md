# CAL06 · Reconcile the volume, mix and price bridge

The Standard and Premium rows are two comparable products. Units move
from 80 and 20 to 30 and 90. Both EUR prices fall by one, from 10 and 20
to 9 and 19. Revenue still rises from 1,200 to 1,980 (+65%). Average
revenue per unit rises from 12 to 16.50 (+37.5%). At fixed old shares,
0.8 × 9 + 0.2 × 19 is only 11. Premium moves from 20% to 75%. Solving
9 + (19 − 9) × share = 12 needs just 30%. A higher realized average
therefore cannot establish a rise in individual prices.

| Stage | Calculation | EUR | Difference |
| --- | --- | ---: | ---: |
| Observed old | Sum old units × old prices | 1,200 | |
| Volume | 120 units × 12 | 1,440 | +240 |
| Mix | 30 × 10 + 90 × 20 | 2,100 | +660 |
| Observed new | 30 × 9 + 90 × 19 | 1,980 | −120 |

The price effect uses only new quantities and both prices per product.
Its independent formula sums new quantities × price changes. The other
two effects use the intermediate stages above. Changing order reallocates
interaction effects. The counterfactual is accounting, not causal evidence.
Independently, product changes 270 − 800 and 1,710 − 400 also sum to
780. Never add the two decompositions. Each has an exact residual check
against observed total change before display.

One pinned revision supplies four ordered columns. Reject unmatched,
duplicate or reordered rows, nulls, incompatible units, negative quantities
and either zero total. A matched product may have zero units on one side
if both prices are explicitly available. For two products the second
product's required share is shown only for a unique feasible solution.
The host asserts unit comparability and a common three-letter currency.

Run `swift run --package-path Verification/Analysis Example expanded` and
`node Verification/Analysis/bridge.mjs` to reproduce the unshared v1 tree.
Eight weighted stages cost 55 nodes and 24 column selections. Two rows
cost 48 reads. Six would need 144. Swift fails reservation before execution.
The analysis reads four cells per row once (24 for six), shares rational
partials and caps work at 32 products, 128 reads and 768 operations.
A six-row test uses an old average of 7/6 and still reconciles exactly.

Run from the repository root.

```sh
swift run --package-path Verification/Analysis Example bridge
```

Use the [exact report](ExactBridge.md) to retain reduced fractions alongside display values.

## Quantity and revenue columns

Use the typed totals initializer when a snapshot already contains matched
per-product revenues. Each period is an explicit pair of quantity and
revenue columns. The pairs can use separate revisions or four distinct
columns in one revision.

```swift
func column(_ period: String, _ key: String) -> InputReference {
    .init(ref: period, column: key)
}
let bridge = RevenueBridge(
    oldUnits: column("sales@1", "q"), newUnits: column("sales@2", "q"),
    oldRevenue: column("sales@1", "r"), newRevenue: column("sales@2", "r"),
    currency: "EUR"
)
let plan = try bridge.requirements()
let grant = try ToolRequest.bridge(bridge).authorizeExactBridge(policy)
let result = try grant.evaluate(snapshot)
```

The host verifies comparability and grants all four columns. The plan
lists old quantity, new quantity, old revenue and new revenue in that
order. Use either the price initializer or the revenue initializer.
The closed tool-v1 JSON input supports prices only. A typed tool call
uses the same plan and work checks as direct evaluation. Both display
and exact paths retain the method `volume-mix-price.totals.v1`.

* Quantities use unit `1`. Every row needs a strictly positive quantity
  in both periods. Zero quantity with either zero or nonzero revenue
  and negative quantities yield `invalidWeights`. A missing unit price
  would make the cross-period comparison ambiguous.
* Revenue uses the declared currency. Zero revenue at positive quantity
  is valid. Negative revenue yields `domain`. Returns, entrants, exits,
  mixed currencies, duplicate rows and differing row order are unsupported.
  A missing period yields `inputDenied`, a null cell `missingValue`.
  The host supplies complete ordered populations and owns aggregation.
* Each implied price is revenue divided by quantity, in the same exact
  ledger as the decomposition. This costs two additional divisions per
  product within the existing 32-product, 128-read and 768-operation limits.
  The original quantity and revenue cells remain dependencies even where
  a factor cancels. No synthetic price coordinates are introduced.
  Scalar and output limits still apply to every calculation.

The final two reports in the [external example](../Verification/Exact/Sources/ExactExample/main.swift)
use totals. Three units at 100 EUR yield 100/3 EUR per unit and recover
100 EUR exactly in both periods. Every effect is zero. In the two-product
case quantities change from [3, 7] to [5, 9] and revenue from [100, 50]
to [31, 60] EUR. The effects 60, 440/21 and −2939/21 EUR sum to −59 EUR
before display. Run the independent [fraction checks](ExactBridge.md#reproduce)
to verify both client paths.
