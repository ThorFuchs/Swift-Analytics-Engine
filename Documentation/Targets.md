# CAL08 · Solve linear targets and verify discrete thresholds

Use a dimensionless x on an explicit closed interval. Coefficients a and b
have the target unit in a × x + b. Operating profit uses nonnegative units
and the CAL07 forward formula. A blend uses a fraction in [0,1] and price
low + (high − low) × x. Observed volume is not a solver input.

For nonzero a, substitute (target − b) / a and require a zero residual.
A matching constant on a nontrivial interval has infinitely many solutions.
A singleton domain still has at most one. A missing equality can coexist
with a feasible inequality. Invalid bounds, steps and units throw.

An optional ≥ or ≤ policy uses lower + k × step for integer k ≥ 0.
Compute the last admissible point by integer division. Depending on slope
and inequality, take the lower or upper edge of the feasible lattice
using exact ceiling or floor. Check achieved value, signed residual and
the adjacent failing point when one exists. If all points satisfy the
constraint, the boundary is the corresponding domain edge. No scan is
needed. The plan reserves at most three reads and 80 arithmetic steps
including lattice division. Display scale does not affect selection.

With 4 EUR contribution, fixed costs 301 and target 0, equality is at
75.25. Profit at 75 is −1 and at 76 is 3. Under a ≥ 0 policy the first
whole unit count is 76. In the two-product bridge, (12 − 9)/(19 − 9)
gives the required premium share of 0.30.

Run from the repository root.

```sh
swift run --package-path Verification/Analysis Example targets
```
