# AN04–AN11 integration acceptance

**Accepted integration baseline · 30 December 2026**

The shared baseline for AN04–AN11 is
[`a34d3586e313594f65a14bdb4c5a4136351655f0`](https://github.com/ThorFuchs/Swift-Analytics-Engine/commit/a34d3586e313594f65a14bdb4c5a4136351655f0).
Acceptance covers this exact revision through the public SwiftPM products
on macOS arm64. Later changes to `main` require separate verification.
The [AN01–AN03 record](IntegrationAcceptance-AN01-AN03.md) preserves the
earlier baseline.

A fresh client imported `Calculation` and `CalculationTool` using the package
label `swift-analytics-engine` for both. With the dependency cache and HTTP
redirects disabled, SwiftPM resolved a single remote pin, with no path
overrides or transitive dependencies. Both builds used the generated
`Package.resolved` with `--force-resolved-versions`.

```swift
.package(url: "https://github.com/ThorFuchs/Swift-Analytics-Engine.git",
         revision: "a34d3586e313594f65a14bdb4c5a4136351655f0")
```

## What the client verified

The [synthetic case](Operating.md#standalone-acceptance) uses two consecutive
90-day periods. All sales are on credit, variable costs equal cost of goods
sold and current fixed cost includes 6 EUR of depreciation. Amounts below
are in EUR unless otherwise indicated.

| Scope | Accepted result |
| --- | --- |
| [AN04 · Assortment](https://github.com/ThorFuchs/Swift-Analytics-Engine/pull/43) | In a separate assortment, comparable sales rose by 48. Entry added 18 and exit removed 12. Total revenue rose from 152 to 206. Different entrants with the same total change retained distinct source cells. |
| [AN05 · Profit](https://github.com/ThorFuchs/Swift-Analytics-Engine/pull/38) | Revenue rose from 140 to 188. Contribution fell from 56 to 48 and operating profit from 36 to 24. Both bridges reconciled exactly. |
| [AN06 · Weighted rates](https://github.com/ThorFuchs/Swift-Analytics-Engine/pull/44) | The pooled rate rose from 26% to 64% via 74%. Mix added 48 percentage points while each group lost 10 points. |
| [AN07 · Working capital](https://github.com/ThorFuchs/Swift-Analytics-Engine/pull/40) | Capital rose from 21 to 61 via `422/15`. Activity added `107/15` and timing added `493/15`. In a separate case the cycle shortened from 15 to 12 days while capital rose from 160 to 180. |
| [AN08 · Cash flow](https://github.com/ThorFuchs/Swift-Analytics-Engine/pull/41) | Operating cash was `24 + 6 − 4 − 40 = −14`. Cash investment of 12 brought simplified free cash to −26. |
| [AN09 · Collection target](https://github.com/ThorFuchs/Swift-Analytics-Engine/pull/42) | At a zero cash target the exact limit was `945/94` days. Day 10 left `1/9` and day 11 gave `−89/45`. Independent enumeration covered days 0–90. |
| [AN10 · Authorization](https://github.com/ThorFuchs/Swift-Analytics-Engine/pull/39) | The first grant covered profit. Each subsequent analysis added its own grant. All six passed typed and structured execution. Denied reads, wrong edits and insufficient budgets caused zero resolver calls. |
| [AN11 · End-to-end case](https://github.com/ThorFuchs/Swift-Analytics-Engine/pull/45) | The client reauthorized each stage against the same source revisions. It checked the ordered cells through profit, capital, free cash and the day limit. |

Volume, mix and price contributed `+28, +32, −12` to revenue. The separate
profit effects were `+56/5, +64/5, −12, −20, −4` for volume, mix, price,
variable unit cost and fixed cost. The two cost increases and the price
effect outweighed the gains from volume and mix. Operations generated
26 EUR before working capital absorbed 40 EUR, leaving a 14 EUR shortfall.

Changing only fixed cost from 24 to 25 reduced free cash to −27 and the
last feasible day to 9. Changing only payables from 21 to 22 in a separate
revision raised free cash to −25 and kept the limit at 10 days. The client
distinguished metrics that depended on each cell from those whose values
changed. At a minimum of 0.11, day 10 still qualified by `1/900`. Rounding
daily sales to cents first would have rejected it.

## Evidence and limits

The [machine-readable record](IntegrationAcceptance-AN04-AN11.json) contains
the toolchain, test counts and SHA-256 digests of the six output streams.
The fresh client and the local checkout produced byte-identical operating,
analysis, scalar, paired, tool and exact bridge outputs in debug and release.
The digests identify this run. They are independent of the reference fixtures.

| Check | Result |
| --- | --- |
| Operating reports | 18 records contained 434 exact fractions. Only the displays of 76 metrics required half-even rounding. |
| Swift tests per configuration | 78 engine tests, 4 existing consumer tests and 8 additional external tests passed. |
| Independent reference | 33 corpus cases, 2 lineage checks and 562 additional trees passed with the [documented preflight counter differences](AgentDeveloperKit.md#verification). |
| v1 compatibility | 38 request/result schema checks and 8 paired envelopes passed. All 8 existing tools passed 13 valid requests and 10 negative controls. |
| Exact bridges | 6 price baskets, 2 revenue baskets and 6 negative schema controls passed. |

The run used macOS 27.3 arm64, Apple Swift 6.4.2 in Swift 6 mode, Node.js
26.14.0, Python 3.15.3 and jsonschema 4.25.1. The [hosted workflow](https://github.com/ThorFuchs/Swift-Analytics-Engine/actions/runs/52799761956)
failed before its jobs started. Native Linux, iOS and the Swift 6.2 compiler
remain unverified.

## Repeat the repository checks

Use a clean checkout of the accepted commit and the
[validator environment](AgentDeveloperKit.md#verification). The identity
check fetches the published pin for the v1 examples. The operating check
uses the local package, compares debug and release output byte for byte
and checks the result with the [fraction oracle](../Verification/Operating/oracle.py).
The eight additional tests belonged to the separate acceptance client.
They covered tool isolation, exact attribution across display scales,
missing observations, leap-day periods, hidden rate reversals, half-even
ties and independent day enumeration.

```sh
(
set -e
revision=a34d3586e313594f65a14bdb4c5a4136351655f0
test "$(git rev-parse HEAD)" = "$revision"
bash Verification/Identity/check.sh "$revision"
bash Verification/Operating/check.sh
swift test
swift test -c release
swift test --package-path Verification/Consumer
swift test --package-path Verification/Consumer -c release
swift run --package-path Verification/Consumer Consumer
swift run --package-path Verification/Consumer Consumer --pairs
node Reference/test.mjs
node Verification/compare.mjs
node Verification/Analysis/bridge.mjs
swift run --package-path Verification/Analysis Example all
swift run --package-path Verification/Tool ToolExample < Verification/Tool/requests.jsonl
swift run --package-path Verification/Exact ExactExample
PYTHONPATH=.build/schema-check python3 Verification/check_results.py
PYTHONPATH=.build/schema-check python3 Verification/Tool/check.py
PYTHONPATH=.build/schema-check python3 Verification/Exact/check.py
)
```

Expect the operating check to report `"ok": true`, the full revision,
18 records and six tool IDs. Inspect `.build/operating-debug.jsonl` for
the exact fractions, display values, plans and source cells.
