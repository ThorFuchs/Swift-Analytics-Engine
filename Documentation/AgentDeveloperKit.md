# Calculation v1

The product `Calculation` has no dependencies. `CalculationRequest.requirements()` checks the typed expression and returns operations in evaluation order, all references in encounter order including repetitions, node count and literal vector cells. A successful preflight says nothing about operand types, data availability, numerical results or permission to read. A consumer must resolve the exact input revision and charge selected cells as well.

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

## Swift scalar execution

Pass original UTF-8 bytes to `CalculationRequest.decode(_:)`. It throws a
`CalculationError` on intake or preflight failure. The original typed
`requirements()` still throws `RequestError`. A decoded request retains decimal
spelling until evaluation. For wire responses, encode `CalculationResult`
directly, including the failure case. The static `evaluate(_:cells:)` includes
decoding, while `evaluate(cells:)` checks an already constructed request.

Resolve the exact revision, row and column in each `InputReference` outside
the library. A snapshot is a value of type `[InputReference: CalculationCell]`.
An absent key yields `inputDenied` and consumes no cell. A selected nil decimal
consumes one cell and yields `missingValue`. The string `"0"` is a number.
Cell decimals obey the literal grammar. The default unit is `"1"`. Empty units
or units exceeding 128 UTF-8 bytes yield `invalidUnit`. Repeated references
consume one cell per occurrence. Successful `inputs` list distinct
`ref/row/column` keys in first encounter order. Operations are in postorder.

The execution budget reserves literal cells plus each selected single-cell
occurrence before arithmetic. Structural or reservation failures report zero
nodes and cells. Execution failures report nodes entered and cells consumed
up to failure. A reference with no row selects a whole column. A column or
vector used as a scalar yields `expectedScalar`. Unknown names yield
`unknownOperation`. Known CAL02 calls yield `unsupportedOperation` before
evaluating their arguments, after structural checks and reservation.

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
[tests](../Reference/fixtures/tests.json), starting at 1.

| Scope | Cases | Check |
| --- | --- | --- |
| CAL01 values and scalar errors | 2, 5–7, 12–15, 21, 22 | Stored expected fields |
| CAL01 intake and preflight | 26–33 | Stored errors, including malformed deferred calls |
| CAL02 | 1, 3, 4, 8–11, 16–20, 23–25 | Explicit rejection pending column, aggregate, delta and finance support |

Run from the root with Python 3.10+ and the separate Draft 2020-12 validator.

```sh
python3 -m pip install --target .build/schema-check jsonschema==4.25.1
PYTHONPATH=.build/schema-check python3 Verification/check_results.py
```

This checks all 33 requests against the recorded schema validity, validates
every Swift response against the result schema and checks the split above.
It also verifies the repeated read, operation order and distinct lineage
in case 2. `node Verification/compare.mjs` compares complete results for
400 additional deterministic scalar trees against the unchanged oracle.
`node Reference/test.mjs` independently checks all 33 reference cases and
both original lineage assertions. The two original lineage cases use CAL02
operations. No fixture or schema is regenerated.
