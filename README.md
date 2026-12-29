# Swift Calculation

`Calculation` checks bounded v1 requests and evaluates decimal literals, named
single cells, addition, subtraction, multiplication and division. It has no
package dependencies and performs no I/O. The caller supplies immutable cells.

## Evaluate original JSON bytes

```swift
import Calculation

let bytes = #"{"version":1,"expr":{"op":"add","args":[{"decimal":"0.1"},{"decimal":"0.2"}]}}"#.utf8
let request = try CalculationRequest.decode(bytes)
let plan = try request.requirements() // 3 nodes, [.add], no references
let result = request.evaluate()
```

Run `swift run --package-path Verification/Consumer Consumer` to build this
[standalone consumer](Verification/Consumer/Sources/Consumer/main.swift) and
print the [v1 result](Schema/result-v1.schema.json).

```json
{"cells":0,"inputs":[],"nodes":3,"ok":true,"operations":["add"],"precision":"exact","unit":"1","value":"0.3"}
```

For a single step, `CalculationRequest.evaluate(bytes, cells: snapshot)` returns
an encodable `CalculationResult` including typed intake failures. For a typed
request the existing preflight works unchanged.

```swift
let price = InputReference(ref: "orders@3", column: "price", row: "A")
let total = CalculationRequest(.call(.multiply, [.reference(price), .decimal("2")]),
                               halfEvenScale: 2)
let needs = try total.requirements() // references == [price]
let answer = total.evaluate(cells: [price: CalculationCell(decimal: "10.10", unit: "EUR")])
// 20.20 EUR, exact
```

Only the final display can round. For example, 1/3 requires an explicit
`halfEven` rule, while (1/3) × 3 is exactly 1 without a rule.

## Verify locally

Swift tools 6.2 in Swift 6 mode, macOS 15+, iOS 18+ or Linux.
The independent oracle needs Node.js 22+.

```sh
swift test
swift test -c release
node Reference/test.mjs
swift run --package-path Verification/Consumer Consumer
node Verification/compare.mjs
```

See the [contract and corpus split](Documentation/AgentDeveloperKit.md),
[request schema](Schema/calc-v1.schema.json) and
[arithmetic probe](Documentation/ScalarBackend.md). This is an unversioned
development snapshot.
