# CAL01 · Strict v1 requests and exact scalar evaluation

Start with issue #1. Open a dedicated branch from current main. Preserve the public preflight API and work only in this repository.

1. Reproduce the baseline and inspect Swift-JSON and Swift-Pivot from a small external SwiftPM consumer. Record exact revisions, callable typed APIs, rounding semantics and gaps in a decision note before choosing arithmetic. Source interpolation and an implicit Double conversion are excluded.
2. Implement bounded raw JSON intake, duplicate detection before dictionary conversion, precise decimal validation and stable errors. Use a typed resolver interface for immutable named cells. The package must never fetch input data.
3. Deliver the scalar path for literals, add, subtract, multiply and divide. Support exact intermediates, explicit half-even rounding and measured limits. Reject unimplemented operations explicitly. Document any missing provider primitive with a minimal reproducer.
4. Exercise signs, ties, negative zero, large integers, zero division, cancellation of thirds and hostile shapes. Split the synthetic corpus by supported operation. Keep follow-on cases visible. Run debug, release, the external consumer and the Node oracle. Record results in the PR and leave the next vector and finance work separate.

No transport dependencies, publication or edits in other repositories.
