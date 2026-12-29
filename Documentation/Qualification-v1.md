# CAL03 · Public v1 qualification

Baseline `2e7345ec8b3f64775fd40658fc44e442c2984d4c` includes CAL02.
This pass changes tests, verification and documentation only. The runtime,
manifest, schemas, oracle and stored cases remain unchanged.

## Boundary audit

The baseline already checked most limits at preflight. Some accepted
expressions used a scalar as the argument of a vector operation. Those
examples established shape acceptance but could not establish successful
execution. The updated tests exercise both sides of each limit independently.

| Area | Evidence through the public API |
| --- | --- |
| Input | A 65,536-byte request ending in CRLF evaluates. One more byte fails with `byteLimit`. Existing container probes distinguish 24 from 25 levels. |
| Tree | A chain of depth 10 evaluates to 10. A balanced 64-node sum evaluates to 32. Depth 11 and 65 nodes fail separately with `treeBudget`. |
| Vectors | Summing 64 literals or 64 selected rows succeeds. The 65th item fails with `vectorSize`. |
| Reads | Two reads of a 64-row column cost 128 cells with 64 distinct sources. Selecting its first row again fails reservation with `cellBudget` and zero executed work. |
| Digits | Existing tests cover 24 integral and 14 fractional digits. A 1,024-digit intermediate can still produce exact zero. A 1,025-digit numerator or denominator fails with `numericLimit` before a later operation can cancel it. |
| Output | The exact value −(10³¹ + 10⁻⁹⁶) uses 96 fractional places, 128 digits and 130 characters. One more integral digit fails with `outputLimit`. A carry during half-even rounding is subject to the same digit bound. |

## Schema and execution

The [verification commands](AgentDeveloperKit.md#verification) use a separate
SwiftPM executable importing only public APIs. The schema check passes the
original control lines to Swift and independently decodes them for Draft
2020-12 validation. This keeps the following distinctions visible.

| Control | Request schema with Python jsonschema 4.25.1 | Swift |
| --- | --- | --- |
| Escaped duplicate spelling of `decimal` | Valid after Python collapses the keys | `duplicateKey` |
| Version token `1.0` | Valid as an integral number | `invalidRequest` |
| Decimal text ending in LF | Valid because Python's regex end anchor can match before a final LF | `invalidDecimal` |
| Escaped fullwidth digit | Invalid | `invalidRequest` |
| Sum of a scalar | Valid shape | `expectedVector` |

The result schema is checked separately, including rejection of duplicate
lineage, a partial value on failure and a 131-character output. The
[preflight counter table](AgentDeveloperKit.md#verification) records the
seven differences in the 33 stored cases. The additional 562 trees have
no exceptions.

## Migration and interpretation

Existing v1 callers can keep `requirements()` and `evaluate(cells:)` for
individual cells. To use columns, pass an immutable `CalculationSnapshot`
with the requested revision and explicit row order. Preserve original bytes
until decoding. Re-encoding a dictionary loses duplicate keys and token
spelling. Keep decimals as strings. Migrate incompatible wire changes under
a new version and review any fixture change independently.

Budget by occurrences, including repeats, even when the lineage list is
shorter. Preflight reports literal cells only. Reserve resolved rows before
arithmetic. Each scalar literal costs a node and no cells. The precision
flag records loss at final display. At scale 2, `-0.00` displays as `0.00`
with `exact`, while `-0.005` displays as `0.00` with `rounded`. Keep the
flag and the requested rule with the rendered value.

## Local evidence

### macOS

macOS 27.3 arm64, Apple Swift 6.4.2 (Swift 6 language mode, tools 6.2),
Node 26.14.0, Python 3.15.3 and jsonschema 4.25.1. The Swift 6.2 compiler
was unavailable. The library and consumer have no external dependencies.
The separate [backend probe](ScalarBackend.md) retains its pinned revisions
in [Package.resolved](../Verification/Probe/Package.resolved) and is outside
this qualification. The validator was available locally.

* Baseline and final Swift tests passed in debug and release, 25 then 30
  tests per configuration.
* The unchanged Node suite passed 33 cases and both lineage checks. The
  standalone Swift example returned exact `0.3`. Both build configurations
  produced identical results on all 595 inputs.
* All 33 stored cases and the five wire controls passed the schema checks.
  The consumer also verified both lineage examples.

### Linux

Native execution is pending. No running local Docker daemon or provisioned
Multipass VM was available. The static SDK lacks the `Testing` module, so
`swift build --build-tests` could not build the test bundle. A Linux host
with Swift 6.2, Node 22+ and the pinned validator should run the complete
[command list](AgentDeveloperKit.md#verification) and record tool versions
and results separately. A cross-build does not establish runtime parity.

The Swift 6.4.2 release toolchain and the local static Linux SDK 6.4.0
cross-compiled Calculation and the external consumer for x86_64 musl
in debug and release. The first debug link reported success but left
a zero-filled file. Repeating the link with buffered output produced
static ELF executables in both configurations. `llvm-objdump` confirmed
the architecture, entry points, code sections and main symbols.

```sh
for config in debug release
do
  swift build --package-path Verification/Consumer --scratch-path .build/linux-consumer \
    --swift-sdk swift-6.4.0-RELEASE_static-linux-0.1.0 --triple x86_64-swift-linux-musl \
    -c "$config" -j 3 -Xlinker --no-mmap-output-file
  llvm-objdump -fh .build/linux-consumer/"$config"/Consumer
done
```
