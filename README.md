# Swift Calculation

A bounded expression tree for decimal calculations in Swift. The first package exposes a typed request and a preflight check. The arithmetic examples run in an independent offline reference. Native evaluation and wire decoding are upcoming work.

## Inspect a request

```swift
import Calculation

let request = CalculationRequest(.call(.add, [.decimal("0.1"), .decimal("0.2")]))
let plan = try request.requirements()
// plan.nodes == 3, plan.operations == [.add]
```

The corresponding [JSON request](Schema/calc-v1.schema.json) is

```json
{"version":1,"expr":{"op":"add","args":[{"decimal":"0.1"},{"decimal":"0.2"}]}}
```

The reference returns `"0.3"` with `precision: exact`. A value keeps its decimal spelling through transport. Identifiers select a named column or cell. No expression text, URLs, paths or executable code are accepted as input selectors.

## Run locally

- Swift 6.2 in Swift 6 mode, macOS 15+, iOS 18+ or Linux. Run `swift test` and `swift test -c release`.
- Node.js 22+ for `node Reference/test.mjs`. The 33 synthetic cases and two lineage checks need no external packages. Node is only used for verification.

See the [contract](Documentation/AgentDeveloperKit.md), [result schema](Schema/result-v1.schema.json) and [first implementation brief](Documentation/Session-01.md). This is an unversioned development snapshot.
