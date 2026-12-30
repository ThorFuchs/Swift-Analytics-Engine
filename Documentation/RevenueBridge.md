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
