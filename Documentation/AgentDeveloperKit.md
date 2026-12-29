# Calculation v1

The product `Calculation` has no dependencies. `CalculationRequest.requirements()` checks the typed expression and returns operations in evaluation order, all references in encounter order including repetitions, node count and literal vector cells. A successful preflight says nothing about operand types, data availability, numerical results or permission to read. A consumer must resolve the exact input revision and charge selected cells as well.

## Proposed wire contract

Use [requests](../Schema/calc-v1.schema.json) and [results](../Schema/result-v1.schema.json). Reject duplicate object members before conversion into dictionaries. A decimal is text with up to 24 integral and 14 fractional digits. No exponent, leading plus or redundant integral zeros. A vector contains 1–64 decimal strings. The tree budget is 64 nodes, depth 10 counting from 1, and 128 cells across vectors and resolved data. Scalar literals consume nodes. Bound the raw bytes and nesting before building a tree.

| Form | Meaning in the independent reference |
| --- | --- |
| `ref` + `column`, optional `row` | A named ordered vector or one exact cell. Keep identified rows and units. |
| `add`, `subtract`, `multiply`, `divide` | Same units for addition and subtraction. One unitless factor for multiplication. Divide by a unitless denominator or cancel like units. |
| `sum`, `mean`, `weightedMean` | Nonempty vectors. Paired observations need matching ordered rows and nonnegative unitless weights with a positive total. Literal pairs are positional. |
| `deltaPP(a,b)` | Two basis point values yield (a−b)/100 percentage points. |
| `npv(rate,flows)` | A fractional rate greater than −1 per equal period, with cash at time zero included. At least two periods including t0. |

The oracle reduces integer fractions. Only the final scalar may be rounded. An omitted rule requires a terminating decimal. Explicit half-even rounding allows scales 0–12 and preserves trailing zeros. Mark an actual loss of precision as `rounded`. Invalid inputs return a stable error and no partial value. Operation counts and distinct source cells support verification.

## Boundaries

The [oracle](../Reference/calculator.mjs) starts with decoded JSON, so it cannot detect duplicate keys. Schema validity alone does not establish semantic validity. Each case lists expected fields, and `schemaValid` defaults to true. The schemas and vectors are a target for Swift implementation. Tables, joins, statistical pipelines and source access stay outside this package.
