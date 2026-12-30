# Working on Swift Analytics Engine

- Read README.md, Documentation/AgentDeveloperKit.md, the assigned issue and its acceptance cases. Inspect the worktree and active PRs before editing.
- Keep the library pure, Sendable and independent of file I/O, network, UI and any model or transport. Use public synthetic examples only. Keep the reference oracle independent from runtime code.
- Probe public numeric APIs as an external consumer before choosing a backend. Preserve exact decimal text. Never generate expression source or silently switch to binary floating point.
- Keep v1 compatible. Update documentation and tests with any intentional change. Explain differences from the reference. Avoid silently updating goldens.
- Run debug and release Swift tests plus `node Reference/test.mjs`. Report toolchain, platforms, skipped checks and reasons. Submit a focused PR. No release, tag, merge or unrelated package change.
