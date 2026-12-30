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

## Working capital

Use `workingCapital` with `"options":{"source":"products","purchases":"credit"}`.
Products use aligned revenue and variable totals as net credit sales and
COGS (1–16 products). The reported profile instead requires scalar
`creditSales` and `cogs`. Both require nonnegative closing `receivables`,
`inventory`, `payables` and credit `purchases` in each period. Explicit
`"purchases":"unavailable"` omits that role and marks DPO unavailable.
A missing requested cell is an error. At most 72 reads and 256 steps.

Divide each closing balance by its corresponding daily flow to obtain
DSO, DIO and DPO. Apply old days to new daily flows for the intermediate
stage. Activity then days explain net capital, with payables subtracted.
A zero flow makes the corresponding days and decomposition undefined.
Direct changes, their residual and opposite cash effect remain available.
This closing proxy can be sensitive to seasonality and cutoff dates.

In the matched case capital moves 21 → 422/15 → 61 EUR. In the separate
cycle case days fall from 15 to 12, yet activity adds 25 EUR and shorter
days release just 5 EUR. Capital rises from 160 to 180 via 185.

## Simplified operating cash and free cash

Use `cashFlow` with `"options":{"source":"products"}` or `"source":"reported"`.
In products mode reuse the profit calculation on current product columns
and fixed cost. Build both net balances from the three closing components.
Reported mode uses scalar `profit` for the current period and `capital`
for both periods. In either mode profit includes depreciation. Add back
`depreciation`, subtract paid operating `taxes`, subtract closing less opening
capital and then deduct paid `capex`. These three amounts must be nonnegative.
Only the prior close supplies opening capital. There is no input for a
second cash movement. The two signed sums reconcile before display.
Bounded by 58 cells and 256 operations. Interest, financing, acquisitions
and other adjustments are excluded. This is a management proxy only.

## One-driver collection target

Use `collectionTarget` with
`"options":{"source":"products","minimum":"0","lower":0,"upper":90}`.
The interval contains whole days within 0…366. Grant an edit only on
current `receivables/total` (coordinate `revision/total/receivables`).
The request cannot write back. Use cash flow inputs. In reported mode
replace current net capital with its three components and provide
`creditSales`. All product revenue is on credit. The host chooses the
minimum cash assumption, separate from the observed balance.

Remove the observed receivables charge once from free cash. Subtract the
minimum and divide by daily sales for the exact continuous limit. Floor
only inside the interval. Independently rebuild closing capital and cash
at the candidate and the next day, or at the upper and preceding day if
all days qualify. Test the lower endpoint if none qualify. Status is
`bounded`, `all`, `none` or `zeroDriver` when sales give no information.
Maximum work is 58 reads and 320 steps. A conditional cash boundary
does not establish operational feasibility.

## Complete assortments

Use `assortment` with `"options":{"oldIDs":["A","B","C"],"newIDs":["A","B","D"],"coverage":"complete"}`.
Supply the complete ID sets from a trusted catalog (1–16 distinct IDs per period). Each
units and revenue column must match its declaration, even if stored in a different
order. Only this method joins by ID. Matched rows use the original exact totals
bridge in declared old order. The original API still requires identical row order.
Each membership metric carries its observed quantities and revenues. The plan
records both declarations as evidence of absence. No price is inferred for an
absent row. Positive quantities with observed zero revenue are valid. Missing
observations, returns and nonpositive quantities fail.

In the separate range example, C exits with 12 and D enters with 18.
Comparable sales change by 28 + 32 − 12. Complete revenue moves from 152 to
206, a change of 54 including entry and exit. With no overlap, comparable
effects and residual are unavailable (`noOverlap`). The population still
reconciles from observed entries and exits alone.

## Weighted conversion

Use `rateMix` with `"options":{"oldMeaning":"conversion","newMeaning":"conversion"}`.
Both definitions must agree. Supply one to sixteen aligned groups in both
periods with integral successes and eligible counts (unit 1). The common
currency field is unused for these counts. Missing groups, zero denominators
and out-of-range counts fail. Each percentage is 100 times a ratio. The
pooled rate uses total successes over total eligible. For each group, mix
is the change in its eligible share times its old rate. Within is the new
share times its rate change. Each share here is a fraction of one.
The intermediate rate uses new shares at old rates. Each step and the
total change reconcile in percentage points.

The visits example moves from 26% through 74% to 64%. Both groups lose
10 pp. The shift in composition adds 48 pp. Reversal requires a strict
change in every group opposite the pooled change, using exact signs.
Ties and mixed changes have separate status values. These calculations
describe observed changes without establishing causality or significance.
