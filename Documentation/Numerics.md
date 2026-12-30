# CAL12 · Bound rational root and bracket searches

Run `swift run --package-path Verification/Analysis Example numeric-probe`.
On macOS arm64 with Swift 6.4.2, squaring 24 nines followed by a point
and 14 nines through Foundation NSDecimalMultiply returned status 0
but dropped the final 10⁻²⁸. The v1 product retained it. Its public API
also evaluated the two-root cash-flow polynomial at 0.1 exactly, but
has no root operation. Retain the checked Swift rational implementation
with integer limbs. It costs more than fixed precision and avoids a
dependency and any platform math functions. Native Linux parity is open.

RootProblem supports a nonnegative dimensionless decimal with degree
1–12, or NPV for 2–12 ordered t0… flows and a closed fractional rate
interval strictly above −1. All external numbers have the v1 decimal
limits. The radical starts at zero and the ceiling of the argument
(at least one). A calculator may also use an exact derived ratio.
The 1,024-digit intermediate limit remains in force. Oversized work,
invalid domains, units or malformed requests throw without a value.

Sign-preserving bisection evaluates exact residuals at trial coordinates
on a 10⁻¹⁶ lattice. Rounding a trial coordinate can stall, which ends
with resolutionLimit. At most 96 iterations, two endpoint evaluations
and one optional exact decimal candidate give at most 99 evaluations.
Reserve 6,000 arithmetic steps per search. A residual is an exact signed
fraction at residualAt in the original search variable. Power residuals
use x^degree − argument. IRR residuals are in cash units.

Exact zeros give exactRoot and a singleton interval. Display may still
be rounded. Otherwise certify only if the final interval in output units
has width ≤ 10^−tolerancePlaces (1–12) and both endpoints round half-even
to the same text at scale 0–12. That result is approximate. Use the
interval as the error certificate, allowing an additional half display
quantum for formatting. Tests bound √2 independently by squaring integer
endpoints at scale eight. No successful decimal accompanies exhaustion,
missing sign change or two endpoint roots.

A bracket covers only its own interval. One sign change certifies at
least one root, never completeness. The example polynomial factors as
−100(r−0.1)(r−0.2)/(1+r)². Brackets [0.05,0.15] and [0.15,0.25] isolate
both roots. A wide interval can hide both. A repeated root such as
the one at zero for [1,−2,1] can touch zero without changing sign.

Run from the repository root.

```sh
swift run --package-path Verification/Analysis Example roots
```
