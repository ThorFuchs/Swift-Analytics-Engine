# CAL01 arithmetic decision

Run `swift run --package-path Verification/Probe Probe` from the repository root.
This separate Swift 6 package imports only public APIs. Its manifest pins
[Swift-JSON](https://github.com/ThorFuchs/Swift-JSON/tree/656e1301be0bd26a3502f0c25e96aca2a2d3159d)
and [Swift-Pivot](https://github.com/ThorFuchs/Swift-Pivot/tree/5f4530d56f252baefc0c2dee1f675b1b77e8bdf8).
Observed on macOS arm64 with Apple Swift 6.4.2, tools 6.2.

* `JSONNumber(parsing:)` retained `originalLexeme` for `0.10`, `9223372036854775809`
  and the maximum 24+14 digit input. Default parsing accepted 4095 and 4096
  nines and refused 4097. Exact `decimalValue()` accepted 38 nines with a
  point after digit 24 and refused 39 integral nines. The public number
  provides conversions but no four scalar operators. The filter runtime's
  arithmetic is package-only.
* `PivotDefinition.Derivation.Operation.arithmetic` accepts typed add, subtract,
  multiply and divide with a constant or column. The probe derived y from x,
  then z by multiplying y by the same operand. Addition returned 0.3 and
  squaring the maximum input retained all 76 digits. Division by zero gave
  a missing result. With `digits: 2`, 1/8 stayed 0.125 with `isRounded == false`.
  The setting controls significant digits for inexact division, not display scale.
* Minimal counterexample from the same probe, at the default 34 digits

```text
1 divide 3 y 0.3333333333333333333333333333333333 true
1 divide 3 z 0.9999999999999999999999999999999999 true
```

The rounding flag propagates but the discarded remainder is unavailable.
Pivot's decimal implementation is internal. Using Pivot would require a
table plan and both JSON and Pivot targets. Only these two packages resolved
with default traits. JSON alone has no package dependencies.

Keep Calculation dependency-free. Isolate the missing exact quotient behind
an internal reduced fraction with checked decimal input, four operations
and final display. Use bounded unsigned integer arithmetic only within this
type. Check the same pre-reduction and display limits as the oracle. The
probe remains independent of the runtime and can be repeated if a public
exact quotient becomes available.
