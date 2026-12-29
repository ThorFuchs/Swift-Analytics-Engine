# Calculation v1

The product `Calculation` has no dependencies. `CalculationRequest.requirements()` checks the typed expression and returns operations in evaluation order, all references in encounter order including repetitions, node count and literal vector cells. A successful preflight says nothing about operand types, data availability, numerical results or permission to read. The caller supplies the exact input revision. Evaluation charges selected cells as well.

## Wire contract

Use [requests](../Schema/calc-v1.schema.json) and [results](../Schema/result-v1.schema.json). Reject duplicate object members before conversion into dictionaries. A decimal is text with up to 24 integral and 14 fractional digits. No exponent, leading plus or redundant integral zeros. A vector contains 1–64 decimal strings. The tree budget is 64 nodes, depth 10 counting from 1, and 128 cells across vectors and resolved data. Scalar literals consume nodes. Bound the raw bytes and nesting before building a tree.

| Form | Meaning in the independent reference |
| --- | --- |
| `ref` + `column`, optional `row` | A named ordered vector or one exact cell. Keep identified rows and units. |
| `add`, `subtract`, `multiply`, `divide` | Same units for addition and subtraction. One unitless factor for multiplication. Divide by a unitless denominator or cancel like units. |
| `sum`, `mean`, `weightedMean` | Nonempty vectors. Paired observations need matching ordered rows and nonnegative unitless weights with a positive total. Literal pairs are positional. |
| `deltaPP(a,b)` | Two basis point values yield (a−b)/100 percentage points. |
| `npv(rate,flows)` | A fractional rate greater than −1 per equal period, with cash at time zero included. At least two periods including t0. |

The oracle reduces integer fractions. Only the final scalar may be rounded. An omitted rule requires a terminating decimal. Explicit half-even rounding allows scales 0–12 and preserves trailing zeros. Mark an actual loss of precision as `rounded`. Invalid inputs return a stable error and no partial value. Operation counts and distinct source cells support verification.

## Swift execution

Pass original UTF-8 bytes to `CalculationRequest.decode(_:)`. It throws a
`CalculationError` on intake or preflight failure. The original typed
`requirements()` still throws `RequestError`. A decoded request retains decimal
spelling until evaluation. For wire responses, encode `CalculationResult`
directly, including the failure case. Both `evaluate(_:cells:)` and `evaluate(_:snapshot:)` decode
bytes. Their instance counterparts evaluate a constructed request.

### Snapshots and work counts

Use `CalculationSnapshot(columns:)` for columns and individual rows. Keys
select an exact revision, then a column name. A column has one unit and
ordered rows. An omitted `row` selects the whole vector even for one row.
Supplying a row selects only that cell. The original `evaluate(cells:)`
overload accepts an exact `[InputReference: CalculationCell]` map. It
keeps reporting `expectedScalar` for column references because a set of
individual cells does not establish a column order.

* A missing revision, column, row or empty selected column yields
  `inputDenied` and consumes no cells. A selected nil decimal consumes one
  cell and yields `missingValue`. The string `"0"` is a number. An empty
  literal vector fails preflight with `vectorSize`.
* Swift checks the shape of each referenced snapshot column, including
  single-row lookups. Each column holds at most 64 rows. Duplicate or
  malformed IDs yield `invalidReference`. The same ID grammar applies
  to snapshot rows and request selectors. Decimal validation occurs only
  for selected rows. The default unit is `"1"`. Empty units or units
  exceeding 128 UTF-8 bytes yield `invalidUnit`.
* Before arithmetic, evaluation reserves all literal cells and each
  occurrence of a resolved selection against the same 128-cell budget.
  Structural and budget failures report zero work. Execution failures
  count nodes entered and cells actually visited through the failing cell.
  For example, a null second row of three costs two reads. The oracle
  charges all three rows up front. It also trusts dataset row identifiers
  and applies the 64-item limit only to literal vectors.
* A repeated reference is charged again. Successful `inputs` list distinct
  `ref/row/column` keys in first encounter order. Operations are in postorder.
  The result must be scalar. Wrong shapes yield `expectedScalar` or
  `expectedVector`. Unknown operation names yield `unknownOperation`.

### Operations

`sum`, `mean` and `weightedMean` preserve the value unit. Weighted vectors
must have equal lengths. Weights must be unitless and nonnegative with
a positive sum. Individual zero weights are allowed. Two literal vectors
pair by position. Identified columns must have the same revision and
identical ordered row IDs. Mixed or reordered pairs yield `alignment`.
The oracle stores a single row order per revision. Swift checks both
columns explicitly because the caller can supply different orders.

`deltaPP` takes two `bp` scalars. A move from 5,000 to 7,500 basis points
changes the rate from 50% to 75%. Dividing the 2,500 bp difference by 100
gives **25 percentage points** (`pp`). Dividing by the original 5,000 bp
and multiplying by 100 gives **50% relative change** (unit `1`). These
are cases 1 and 2 in the [examples](../Reference/fixtures/examples.json).

`npv` takes a unitless fractional rate greater than −1 and at least two
cash flows in equal periods. Literal positions start at zero. Named rows
must be exactly `t0`, `t1`, … in that order. The first cash flow is
undiscounted. The result retains the cash unit. In case 4 the value is
`−100 + 55 / 1.1 + 60.50 / 1.1² = 0` EUR. Display at scale 2 gives
`0.00` with exact precision.

### Limits and differences from the oracle

* At most 65,536 input bytes and 24 nested JSON containers, including the
  envelope and argument arrays. Every valid v1 key and string uses ASCII.
  The reader checks escaped keys for duplicates before inserting a member.
  It accepts at most three members per object and 64 items per array.
  Version and scale require integer tokens without an exponent or decimal
  point. The decoded Node oracle cannot check these lexical constraints.
* Expression depth starts at 1. The 10-level, 64-node, 64-element vector
  and combined 128-cell limits also apply to typed requests. Names use
  1–48 ASCII bytes as defined in the schema. Swift reports `invalidReference`
  or `unsupportedVersion` for those specific validation errors. The oracle
  uses `invalidRequest` and can count nodes while discovering malformed input.
* Each unreduced numerator and denominator may have 1,024 decimal digits
  (`numericLimit`). Operands are reduced before the next operation. Without
  a scale, a repeating result yields `roundingRequired` and a terminating
  result may use up to 96 fractional places. The displayed value allows
  128 digits including padding, plus an optional sign and point (`outputLimit`).
  An explicit scale keeps trailing zeros and suppresses negative zero.
  See the [provider decision and reproducer](ScalarBackend.md).

## Verification

Numbering follows [examples](../Reference/fixtures/examples.json) then
[tests](../Reference/fixtures/tests.json), starting at 1. All 33 requests
run through the external Swift consumer. There are no deferred operations.

Run from the root with Python 3.10+ and the separate Draft 2020-12 validator.

```sh
python3 -m pip install --target .build/schema-check jsonschema==4.25.1
PYTHONPATH=.build/schema-check python3 Verification/check_results.py
```

This checks schema validity, every stored expected field, all Swift
response envelopes and the original lineage assertions in cases 1 and 3.
`node Reference/test.mjs` independently checks the unchanged Node oracle.

`node Verification/compare.mjs` compares the complete Swift and oracle
responses for the 33 cases plus 562 additional deterministic trees. For
cases 26–29, 30, 32 and 33, Swift preflight rejects the request before
execution and reports zero nodes. The oracle visits 1, 2, 20 and 2 nodes
respectively. The comparison pins these counts explicitly and requires
every other field to match. No fixture or schema is regenerated.
