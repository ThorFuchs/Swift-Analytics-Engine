# Paired nursery rates

From the repository root, run the standalone SwiftPM client against the local
Calculation package. All four crop rows and both trial revisions are invented.

```sh
swift run --package-path Verification/Consumer Consumer --pairs
```

Each row compares `trial@2/<crop>/treatedBP` with `trial@1/<crop>/controlBP`.
Both columns contain decimal strings in basis points (bp).

| Crop | Treated (bp) | Control (bp) | deltaPP (pp) | Relative change (%) |
| --- | ---: | ---: | ---: | ---: |
| basil | 7000 | 4500 | 25 | 55.56 rounded |
| sage | 6000 | 7500 | -15 | -20.00 exact |
| mint | 6750 | 6750 | 0 | 0.00 exact |
| dill | 6750 | 0 | 67.5 | divisionByZero |

The client issues a scalar `deltaPP` per pair. For basil the difference is
2500 bp, or 25 percentage points (100 bp per pp). This needs one operation,
three nodes, two cell reads and no rounding rule. The exact decimal keeps
only necessary fractional digits.

A separate request computes `((treated - control) / control) * 100`. The
exact basil result is 500/9 percent before final half-even rounding to scale
2. The v1 unit is `1` after division and the client labels the scaled number
with `%`. The two exact percentages retain both decimal places. Each success
uses three operations, seven nodes and three reads, with two distinct inputs.
Dill fails during division after six nodes and three reads. Its point
difference remains available.

## Reading the report

Each entry includes the plan from `requirements()` with ordered reads
(including the repeated control), operation count and rounding policy.
`scaleFactor` describes the conversion already applied to the bp difference
(0.01) or to the dimensionless ratio (100). Only `scale` controls the number
of decimal places. It is absent for unrounded deltas. The nested `result`
uses the unchanged v1 envelope. Only successes have value, precision,
operations and distinct input lineage. Failures report the error and actual
node and cell counts. Planned operations can include work that never ran.

Use `affectedByCell["trial@1/mint/controlBP"]` to invalidate a changed cell
or `affectedByRow["trial@1/mint"]` to remove the whole row. Both select
`mint.deltaPP` and `mint.relativePercent` from successful results' `inputs`.
Dill stays valid even though its treated cell also holds 6750. The repeated
control produces one dependency per result. Failed attempts have no published
value to invalidate.

The client checks matching crop rows, pinned revisions, column roles and
permission before evaluation. It never searches by value. For an authorized
coordinate, an absent cell yields v1 `inputDenied` and a selected null yields
`missingValue`. An empty unit yields `invalidUnit`, mixed units yield
`unitMismatch` and matching pp inputs yield `expectedBasisPoints`. Only a
successful basis-point comparison enables the separate relative request.

## Native Linux verification

Run the following on a Linux host from the repository root with Swift 6.2+
in Swift 6 mode, Node 22+, Python 3.10+ and the local
[offline validator](../../Documentation/AgentDeveloperKit.md#verification)
(`jsonschema==4.25.1`). The same checks work on macOS.

```sh
set -e
uname -sm
swift --version
node --version
python3 --version
swift test
swift test -c release
swift test --package-path Verification/Consumer
swift test --package-path Verification/Consumer -c release
node Reference/test.mjs
swift run --package-path Verification/Consumer Consumer
swift run --package-path Verification/Consumer Consumer --pairs
node Verification/compare.mjs
PYTHONPATH=.build/schema-check python3 Verification/check_results.py
```

Record host and tool versions alongside test counts. The schema check also
compares debug and release reports and validates all eight nested envelopes.
The separate [Linux cross-build](../../Documentation/Qualification-v1.md#linux)
only checks compilation and linking.
