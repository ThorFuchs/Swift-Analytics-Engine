# AN01–AN03 integration acceptance

**Accepted integration baseline · 30 December 2026**

The shared baseline is [`c88330c4698ff98d679f0ef76c69dc72bbadeb90`](https://github.com/ThorFuchs/Swift-Analytics-Engine/commit/c88330c4698ff98d679f0ef76c69dc72bbadeb90).
Acceptance applies to this exact revision as consumed through the public
SwiftPM products. Later changes to `main` require their own verification.

| Scope | Accepted behavior |
| --- | --- |
| [AN01 · Package identity](https://github.com/ThorFuchs/Swift-Analytics-Engine/pull/26) | A fresh client imported `Calculation` and `CalculationTool` through one remote pin, with no transitive dependencies, local overrides or redirects. |
| [AN02 · Exact bridge](https://github.com/ThorFuchs/Swift-Analytics-Engine/pull/27) | Direct and authorized [exact reports](ExactBridge.md) agreed byte for byte. The host controlled disclosure. The existing v1 paths retained their output. |
| [AN03 · Revenue inputs](https://github.com/ThorFuchs/Swift-Analytics-Engine/pull/28) | [Paired quantities and revenues](RevenueBridge.md#quantity-and-revenue-columns) retained their original period and row references through exact price derivation and reconciliation. |

Use the package label `swift-analytics-engine` for both products. Pin the
accepted revision in the consuming manifest and generate the lock with SwiftPM.

```swift
.package(url: "https://github.com/ThorFuchs/Swift-Analytics-Engine.git",
         revision: "c88330c4698ff98d679f0ef76c69dc72bbadeb90")
```

## What the client verified

Across six price baskets and two revenue baskets, 181 of 183 metrics had
exact rational values. Of those, 37 needed a rounded display. Two growth
rates had a zero base and returned an explicit reason with neither a
fraction nor a display value. The client checked units, ordered source
cells, work limits, denied access and consistency between fractions and
half-even displays.

* Quantities 2 and 1 at prices 3 and 4 gave an exact mean of `10/3` EUR
  and a display of `3.33` EUR. Three units with total revenue of 100 EUR
  recovered `100/1` EUR from the implied price of `100/3` EUR.
* In the [three matched baskets](ExactBridge.md#reproduce), both residuals
  were exactly zero. For old quantities 70 and 20, revenue rose from 1,100
  to 1,980 EUR. Volume, mix and price contributed `1100/3`, `1900/3` and
  `−120` EUR respectively.
* Increasing only the first item's new price from 9 to 10 EUR for 30 units
  raised revenue to 2,010 EUR and moved the price effect to −90 EUR.
  The mix effect and the second item's contribution stayed unchanged.

## Local verification

The run used macOS 27.3 arm64, Apple Swift 6.4.2 in Swift 6 language mode,
Node.js 26.14.0, Python 3.15.3 and jsonschema 4.25.1.

| Check | Result |
| --- | --- |
| Swift tests | 66 engine tests and 8 external client tests passed in each of debug and release. |
| Independent reference | 33 corpus cases, 2 lineage checks and 562 additional trees passed with the [seven documented preflight counter differences](AgentDeveloperKit.md#verification). |
| v1 schemas | 38 request/result checks and 8 paired result envelopes passed. |
| Tool adapter | All 8 tools passed 13 valid requests and 10 negative controls in plan and execution modes. |
| Compatibility | 40 analysis outputs and 13 successful tool outputs matched the saved pre-migration run byte for byte. |
| Exact output | The [fraction verifier](../Verification/Exact/check.py) passed all 8 baskets and rejected 6 invalid schema controls. Debug and release outputs matched. |

**Open platform checks.** Hosted CI did not start. Native Linux, iOS and
the Swift 6.2 compiler remain unverified for this acceptance run.

## Repeat the repository checks

Run from a checkout of the accepted revision with the
[validator environment](AgentDeveloperKit.md#verification) prepared.
The [identity check](../Verification/Identity/check.sh) fetches the public
pin. The other commands use the checkout. The external client ran the
four [paired consumer tests](../Verification/Consumer/Tests/ConsumerTests/PairedRatesTests.swift)
plus four checks for cell changes, authorization, fraction validation and
period identity. Those additional tests and the saved pre-migration outputs
were specific to the acceptance run and live outside the repository.

```sh
(
set -e
revision=c88330c4698ff98d679f0ef76c69dc72bbadeb90
test "$(git rev-parse HEAD)" = "$revision"
bash Verification/Identity/check.sh "$revision"
swift test
swift test -c release
swift test --package-path Verification/Consumer
swift test --package-path Verification/Consumer -c release
node Reference/test.mjs
node Verification/compare.mjs
node Verification/Analysis/bridge.mjs
swift run --package-path Verification/Analysis Example all
swift run --package-path Verification/Exact ExactExample
PYTHONPATH=.build/schema-check python3 Verification/check_results.py
PYTHONPATH=.build/schema-check python3 Verification/Tool/check.py
PYTHONPATH=.build/schema-check python3 Verification/Exact/check.py
)
```
