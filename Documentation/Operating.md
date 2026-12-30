# Operating analyses

Use `OperatingStudy(.profit, old: old, new: new, currency: "EUR")`.
Call `requirements()` before resolving data and `evaluate(snapshot)` with
the two pinned revisions. A period names its scope, revision, Gregorian
start (YYYYMMDD) and length (1–366 days). Periods are contiguous, have
distinct revisions and share scope. The host verifies those declarations
against its data catalog. Currency is a three-letter uppercase code.

The plan lists exact references, parallel units, arithmetic and maximum
work. A named scalar is the single row `total` in its own column. No other
rows are allowed in that column. Results use `operating-v1` with reduced
fractions, separate half-even display (scale 0–12), undefined reasons,
ordered source cells and actual work. All arithmetic uses one bounded
rational ledger per request with the [existing scalar limits](AgentDeveloperKit.md#limits-and-differences-from-the-oracle).

## Matched operating profit

Each period supplies 1–16 aligned rows in `units` (positive comparable
quantities, unit 1), `revenue` and `variable` (nonnegative monetary totals).
Charge `fixed` once per period without allocating it. The limit is 98 cells
and 768 steps. Contribution is revenue less variable cost. Operating
profit also deducts fixed cost. Both margins use period revenue and are
undefined at zero revenue.

First change total units at old average contribution, then mix at old
item contributions. At new quantities apply unit price changes, negative
unit cost changes and finally the negative fixed cost change. Reconcile
against the observed profit change. The revenue decomposition uses old
prices instead of contributions and is a separate view.

For the [client](../Verification/Operating), revenue rises from 140 to
188 EUR (28 volume, 32 mix, −12 price). Contribution drops from 56 to
48. Profit falls from 36 to 24 as 56/5 + 64/5 − 12 − 20 − 4 = −12.
The order allocates interactions and does not establish causality.

```sh
swift run --package-path Verification/Operating Operating | python3 Verification/Operating/oracle.py
```

## Explicit tool grants

The first supported `OperatingTool` is `profit`. Use a separate version 2
envelope. The same byte, duplicate-key, nesting and member limits as
[tool-v1](ToolAdapter.md#request-boundary) apply. A valid example follows.

```json
{"version":2,"tool":"profit","arguments":{
  "old":{"revision":"shop@1","scope":"shop","start":20250101,"days":90},
  "new":{"revision":"shop@2","scope":"shop","start":20250401,"days":90},
  "currency":"EUR","scale":2}}
```

```swift
let grants = OperatingPolicy(allowed: [.profit], old: old, new: new,
                             currency: "EUR", access: cellPolicy)
let request = try OperatingToolRequest.decode(bytes)
let prepared = try request.authorize(grants)
let snapshot = try resolve(prepared.plan.analysis.references)
let result = try prepared.evaluate(snapshot)
```

For typed input use `OperatingToolRequest(study)`. Build the catalog,
currency, read and edit sets, budgets and operation allowlist independently
of request data. Only the new allowlist grants an operating analysis.
`ToolPolicy.tools` grants no such rights. Authorization checks the full
plan before the host resolves data. Reauthorize each call. The immutable
prepared value binds the study and plan. An encoded preview or report
cannot authorize execution. The caller limits cumulative work, authenticates
revisions, verifies population completeness and protects the whole result.
The [standalone host](../Verification/Operating/Sources/Operating/Host.swift)
counts resolver calls, tests every omitted grant and compares both paths.
