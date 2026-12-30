# CAL09 · Add calendar comparisons, trend and bounded CAGR

Provide 2–64 consecutive Period values and one matching ordered column.
Row IDs come from Period.id, for example y2021month3. Monthly slots are
1–12, quarters 1–4 and years have slot 1. Reject invalid slots, reordered
or mixed series, duplicates, gaps, nulls and impossible window lengths.
No fiscal inference or imputation is applied.

Each comparison uses the preceding slot or the same slot 12, 4 or 1
observations earlier. Absolute change survives a zero base. Ratios and
index (100 × current / first) need positive denominators. A trailing
mean uses only the last window observations ending at that slot.
Slope fits an intercept and equally spaced index by least squares.
With w = 2i − (n − 1), slope is 2 Σ(w y) / Σ(w²) per slot. The calendar
weights are bounded integer bookkeeping. Growth comparisons and fitted
slopes can reflect seasonality. They do not predict the next period.

Optional annualized growth requires a positive start, nonnegative end
and 1–12 complete years. Use the actual number of elapsed years, not the
number of observations. Transform the [certified bracket](Numerics.md)
for (last/first)^(1/years) by 100 × (root − 1). Tolerance is in percent
units. The search uses endpoint lineage only. The exact tranche reserves
2,000 arithmetic steps including all rolling windows, plus 6,000 when
CAGR is requested.

For 100, 110, 121, the last mean is 115.5, the slope is 10.5 and annual
growth is exactly 10%. Replacing the endpoint by 150 yields 22.474487%
at scale six. The example also rejects a missing intermediate year.

Run from the repository root.

```sh
swift run --package-path Verification/Analysis Example periods
```
