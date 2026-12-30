# Exact revenue bridge results

The host can opt into [bridge-exact-v1](../Schema/bridge-exact-v1.schema.json).
The [standalone Swift client](../Verification/Exact/Sources/ExactExample/main.swift)
uses the same tool-v1 input as the existing bridge. The request names only
columns. The host supplies the snapshot separately.

```json
{"version":1,"tool":"bridge","arguments":{
  "oldUnits":{"ref":"sales@1","column":"q0"},"newUnits":{"ref":"sales@1","column":"q1"},
  "oldPrice":{"ref":"sales@1","column":"p0"},"newPrice":{"ref":"sales@1","column":"p1"},"currency":"EUR"}}
```

```swift
let plan = try bridge.requirements()
let direct = try bridge.evaluateExact(snapshot)
let grant = try ToolRequest.decode(bytes).authorizeExactBridge(policy)
let result = try grant.evaluate(snapshot)
let mean = result["oldAverage"]
```

Only choose this capability for a recipient allowed to see the underlying
number. Use the same host-owned tool, column, revision and work grants as
for `authorize`. Resolve only the approved plan. The host must protect,
retain and revoke the entire report together with its source data. The
existing display capability cannot be upgraded by a wire flag. Plain
`evaluate` and tool-v1 output remain unchanged.

For rows A and B, use q0 = [2, 1], q1 = [30, 90], p0 = [3, 4], p1 = [9, 19].
The first mean is (2 × 3 + 1 × 4) / 3. This is one entry in `results`.

```json
{
  "kind": "exact",
  "fraction": {"numerator":"10","denominator":"3"},
  "display": {
    "id":"oldAverage","method":"volume-mix-price.v1","unit":"EUR",
    "value":"3.33","precision":"rounded","scale":2,
    "inputs":["sales@1/A/q0","sales@1/B/q0","sales@1/A/p0","sales@1/B/p0"],
    "cells":4,"operations":7,"assumptions":{}
  }
}
```

The report carries the plan with half-even rounding, ordered column
coordinates, input units and total work. Each metric retains distinct
coordinates in read order and counts repeated reads. Shared steps count
once per dependent metric and once globally. The ledger takes both
representations from the same reduced number. A rounded display can have
an exact underlying value. Undefined growth has `kind: undefined` and
`display.undefined` with a reason, without a fraction, value or precision.
No estimate is produced by a bridge. Numerical tools keep estimates in
`estimates` with lower and upper bounds and termination status. A thrown
error aborts the whole report. Tool failures expose only stage and code
with the standard failure envelope.

## Bounds and validation

The existing request reader limits bytes and nesting before decoding.
At most 32 products, 128 reads, 768 arithmetic steps and 143 results are
possible. The same 1,024-digit bound applies before scalar reduction.
Each output integer has at most 1,024 ASCII digits plus an optional minus
on the numerator. The denominator is positive and zero is 0/1. Display
has at most 128 digits and scale 0–12. Encoding adds no arithmetic steps.

The schema checks structure. For imported fields, bound the frame before
parsing and reject duplicate members. Use `CanonicalFraction(numerator:denominator:)`
to reject noncanonical or unreduced pairs, then
`validate(value:scale:precision:)` to check the display claim. There is
no report decoder or execution path accepting externally asserted results.
Recompute from the approved snapshot to verify provenance and work.

## Reproduce

```sh
swift run --package-path Verification/Exact ExactExample
PYTHONPATH=.build/schema-check python3 Verification/Exact/check.py
```

The client compares the two paths byte for byte. The verifier checks debug
against release and uses independent integer fractions to validate the
exact values, displays, units and ordered dependencies. With the new basket
fixed at 1,980 EUR, the following effects are in volume, mix, price order.

| Old quantities | Old revenue | Old mean | New at old mix | Effects | Residual |
| --- | ---: | ---: | ---: | --- | ---: |
| 80, 20 | 1200 | 12 | 11 | 240, 660, −120 | 0 |
| 70, 20 | 1100 | 110/9 | 101/9 | 1100/3, 1900/3, −120 | 0 |
| 100, 20 | 1400 | 35/3 | 32/3 | 0, 700, −120 | 0 |
