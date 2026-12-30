# CAL13 · A host adapter for typed analyses

Add the SwiftPM products `Calculation` and `CalculationTool` as in the
[standalone client](../Verification/Tool/Package.swift). The adapter
accepts one operation at a time. It does no I/O, model invocation, natural
language interpretation or expression generation. The host owns transport,
identity, permissions, cumulative quotas and snapshot resolution.

## Run a comparison

From the repository root, send the same request to the example host twice.
The first command prints only the approved plan. The second runs the analysis.
Both commands use a fixed local allowlist.

```sh
head -n 1 Verification/Tool/requests.jsonl | swift run --package-path Verification/Tool ToolExample --plan
head -n 1 Verification/Tool/requests.jsonl | swift run --package-path Verification/Tool ToolExample
```

```json
{
  "version": 1,
  "tool": "comparison",
  "arguments": {
    "measure": "retention",
    "basis": "time",
    "current": {"ref": "rates@2", "column": "bp", "row": "A"},
    "baseline": {"ref": "rates@1", "column": "bp", "row": "A"},
    "unit": "bp",
    "metrics": ["absolute", "points", "growth"],
    "scale": 2
  }
}
```

The plan reserves two reads and nine arithmetic operations. The two
synthetic cells hold 7,000 and 4,500 bp. Evaluation uses two reads and
six operations. The result includes exact 2500.00 bp and 25.00 pp.
Growth is 55.56% rounded half-even. Changing `rates@1/A/bp` affects
`absolute`, `points` and `growth`.

## Integrate with Swift

```swift
import Calculation
import CalculationTool

func compare(_ bytes: [UInt8],
             resolve: ([InputReference]) throws -> CalculationSnapshot) throws -> ToolReport {
    let policy = ToolPolicy(
        tools: [.comparison],
        readable: [.init(ref: "rates@2", column: "bp", row: "A"),
                   .init(ref: "rates@1", column: "bp", row: "A")],
        maxCells: 2, maxOperations: 9
    )
    let request = try ToolRequest.decode(bytes)
    let approved = try request.authorize(policy)
    let snapshot = try resolve(approved.plan.references)
    return try approved.evaluate(snapshot)
}
```

A typed caller can construct a `ToolRequest` directly. Use
`requirements()` to inspect ordered references and operations without
permissions or data. `authorize` runs preflight, checks the tool, the
conservative per-call budget and each exact reference, then checks edit
grants. A row and its whole column require separate grants. A column is
printed as `revision/*/column`. Repeated references still consume work.

Only the host can supply a `ToolPolicy`. Never derive the allowlist from
a request or its plan. Explicitly authorize scenario replacements and
investment rate sweeps in `editable` as well as `readable`. A typed
Scenarios request declares its requested edit set in `editable`. The
wire adapter derives that set from roles in the named cases or axes.
Units come from the operating model. Target values are assumptions, and
a solved quantity consumes no observed volume.

Retain the immutable `PreparedTool` for the current authorization scope.
It binds the request to its plan and accepts only a snapshot. Its encoded
preview cannot be decoded into a capability. Reauthorize after any permission
change. The host must provide the pinned versions and ensure column
completeness. The library cannot authenticate a snapshot label. Resolve
only the authorized inputs, as shown in the [example host](../Verification/Tool/Sources/ToolExample/main.swift).

## Request boundary

Use the [Draft 2020-12 schema](../Schema/tool-v1.schema.json) to describe
the arguments. This is a separate envelope from the v1 expression API.
Pass the original UTF-8 bytes to Swift. Limit request frames before buffering.
The adapter accepts 65,536 bytes, 24 container levels, eight members per
object and 64 items per array. Strings use printable ASCII. Unknown
fields, embedded data, policy fields and duplicate keys including escaped
spellings are rejected. Only integer tokens are accepted for integer
fields. A decoded JSON object can lose these distinctions. Decimals are
strings with the same limits as v1. The underlying typed analysis
validates semantic constraints during preflight and evaluation.

| Tool | Arguments and meaning |
| --- | --- |
| [comparison](BusinessMetrics.md) | Explicit basis and metric list. Weighted rate uses columns, other metrics use individual rows. |
| [bridge](RevenueBridge.md) | Four aligned quantity and price columns, one currency and a fixed volume → mix → price order. |
| [scenarios](Scenarios.md) | Operating model with named cases or one or two ordered axes. |
| [target](Targets.md) | Operating, blend or coefficient model with a closed interval and optional discrete inequality. |
| [periods](Periods.md) | Explicit frequency and ordered calendar slots. Supply cagr to request the numerical tranche. |
| [investment](Investment.md) | Cash column and observed rate. Optional terminal is a final-period cell or the string `included`. Optional scenarios and IRR brackets are separate. |
| [statistics](Statistics.md) | One or two identified columns, optional probabilities and optional roots. |
| [root](Numerics.md) | Dimensionless radical or one bracket of a periodic NPV profile. |

Display scale defaults to 2. Numerical policies default to scale 8,
10 tolerance places and 96 iterations. Keep the approved request for
reproducibility. The plan is a summary and does not encode every option.

## Response and failures

A successful `ToolReport` encodes version, tool, `ok: true`, the unmodified
`analysis` report, `estimates` and optional `irrCoverage`. Keep the plan,
assumptions, units and actual work with the metrics. Use
`affected(by:)` on an exact cell coordinate to find dependent metrics
and estimates. It also identifies undefined or failed calculations to
reconsider. Never infer identity from a matching number.

A completed request can contain undefined ratios, uncertified estimates
or incomplete IRR coverage. Inspect `undefined`, `termination`, precision
and coverage before using values. Never turn an absent decimal into zero.

Thrown `ToolFailure` values encode only version, `ok: false`, stage and
code. Stages are `decode`, `preflight`, `authorization` and `evaluation`.
For example, the following error requires the host to deny the call before
loading any data.

```json
{"version":1,"ok":false,"stage":"authorization","code":"overrideDenied"}
```

## Verification

Use the [offline verifier environment](AgentDeveloperKit.md#verification)
with jsonschema 4.25.1. The [13 requests](../Verification/Tool/requests.jsonl)
cover all eight tools. The Python check exercises plan and execution modes
in both configurations, including ten negative controls.

```sh
swift test
swift test -c release
swift run --package-path Verification/Tool ToolExample < Verification/Tool/requests.jsonl
PYTHONPATH=.build/schema-check python3 Verification/Tool/check.py
```

See the [opt-in exact bridge report](ExactBridge.md) for controlled rational disclosure.
