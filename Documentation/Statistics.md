# CAL11 · Add exact descriptive estimators and certified dispersion

Supply one nonempty ordered column and optionally a paired column from
the same revision with identical ordered row IDs. An empty selection
yields inputDenied under the snapshot contract. A selected null fails
with missingValue. Every observation, including zero and ties, counts.
No filtering or implicit joining is performed.

Stable insertion sort orders row indices by exact value. Ties retain
input order. Minimum uses the first sorted position, maximum the last.
Keep all inspected rows in lineage and the selected identifiers in
assumptions. For p in [0,1] interpolate between adjacent values at
zero-based position (n−1)p. Median uses p = 0.5. Both endpoints work.
At most 16 requested probabilities and 64 rows per column imply at most
128 reads and 2,016 ordering comparisons. The exact tranche reserves
4,000 arithmetic steps including the comparisons.

Use centered sums of squares and paired cross-products. Population
variance and covariance divide by n. Sample versions divide by n−1
and are undefined for a singleton. Units are squared or multiplied.
For [1,2,2,5], mean 2.5 gives squared deviations summing to 9. Population
variance is 2.25, sample variance 3 and the quartiles are 1.75 and 2.75.

Pass a SearchPolicy to compute standard deviations and, for pairs,
Pearson correlation. Reserve at most three [root searches](Numerics.md).
Deviation has the original unit. Pearson uses the sign of the centered
cross-product times the root of its square divided by the product of
the two centered sums of squares. A constant series yields zeroVariance.
Pairing [1,2,3] with [6,4,2] gives sample covariance −2 and r = −1.
With [1,2,4] instead, r² = 27/28, giving 0.981981 to six places.

Run from the repository root.

```sh
swift run --package-path Verification/Analysis Example statistics
```
