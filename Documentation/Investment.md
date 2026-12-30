# CAL10 · Trace periodic cash flows, payback and IRR coverage

Use 2–64 equal periods named t0, t1, … and a unitless fractional
discount rate above −1. Discount t0 by one and each later amount by
(1 + rate)^t. The running totals track undiscounted and discounted cash.
First recovery is the first nonnegative cumulative balance at a period
end, including t0 and exact equality. Later losses do not change that
date. An absent recovery yields unreachable. No interpolation is assumed.

The final period can already include a declared terminal amount, or a
separate terminal cell at the last period can be added once. Reject both
flags together, an alias of the cash column, mismatched timing, revision
or currency. The host must disclose amounts already folded into cash.

Check discounted totals independently by backward recursion against
the full schedule. For −100, 55, 60.50 at 10%, the values −100, 50, 50
recover at t2 with zero NPV. For −100, 60, 45 only the nominal series
recovers. Up to eight distinct scenario rates replace the observed rate
in order. Each alternative names the assumption. Each delta also depends
on the base rate. The example verifies both 0 and 0.1 against v1.

Leave brackets empty for the exact path (2,000 arithmetic steps).
For IRR use at most 12 flows and four ordered nonoverlapping fractional
rate intervals, allowing a shared endpoint. Reserve 6,000 more steps
per interval. See the [search contract](Numerics.md) for tolerances,
failures and exact residuals. The discount observation is independent
of the IRR. Each root depends on the cash schedule including any terminal.

For r > −1, x = 1/(1+r) is positive. No sign changes among nonzero
cash coefficients excludes a positive polynomial root. All-zero cash
is indeterminate. One coefficient sign change bounds the number of
positive roots by one. Only then can one isolated root establish
uniqueness. Multiple disjoint successes show multiplicity. An uncovered
second root or a possible tangency leaves coverage incomplete. Iteration
or lattice exhaustion is reported separately. For −100, 230, −132 the
two search windows return 10% and 20%. Neither is a universal hurdle rate.

Run from the repository root.

```sh
swift run --package-path Verification/Analysis Example investment
```
