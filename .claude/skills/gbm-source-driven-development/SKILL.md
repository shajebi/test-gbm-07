---
name: gbm-source-driven-development
description: >
  Framework-doc-driven validation. Before using any framework API, library
  function, or configuration option, verify it against the official source
  documentation. Prevents stale training-data assumptions from producing
  incorrect API calls, deprecated patterns, or version-mismatched code.
  Always-active behavioral skill: receipts required during /gbm.implement
  and /gbm.lite.implement.
classification: always
user-invocable: false
allowed-tools:
  - Read
  - Glob
  - Grep
  - WebSearch
  - WebFetch
---

## GoBuildMe Context

> **Role**: Behavioral guardrail for source-documentation verification.
> classification: `always` — receipts required in full/lite implement.
> Ensures every framework API, library function, and configuration option is
> verified against official documentation before use. Does not own file
> creation — the calling command does.

**Path resolution (workspace-aware):**
- Use preflight-resolved variables when available: `GBM_ROOT`, `FEATURE_DIR`, `ARCHITECTURE_DIRS`.
- Fall back to nearest `.gobuildme/` only when preflight variables are unavailable.

Load before executing (skip silently if not found):

| Resource | Path |
|----------|------|
| Session state | `$GBM_ROOT/.gobuildme/session-state.md` |
| Technology stack | `<arch_dir>/technology-stack.md` |
| Dependency graph | `<arch_dir>/dependency-graph.md` |
| Feature spec | `$FEATURE_DIR/spec.md` |
| Feature plan | `$FEATURE_DIR/plan.md` |
| Feature scope | `$FEATURE_DIR/scope.json` |
| Grounding context | `<arch_dir>/grounding-context.md` |

---

## Skill: Source-Driven Development

Purpose: prevent stale training-data assumptions from producing incorrect API calls, deprecated patterns, or version-mismatched code.

### Core Principle

Before using any framework API, library function, or configuration option, verify it against the official source documentation. Do not rely on training data — docs change between versions. Use context7 MCP or direct doc fetch to confirm API signatures, behavior, and version compatibility.

### Workflow

1. **Identify the dependency** — From `technology-stack.md`, `dependency-graph.md`, or project lock files (package.json, requirements.txt, go.mod, etc.), determine the exact version of the library or framework in use.

2. **Verify the API** — Before writing code that calls any external API:
   - Check the official documentation for the exact version in use
   - Confirm the function signature (parameters, types, return values)
   - Confirm the function is not deprecated in the current version
   - Check for breaking changes between versions if upgrading

3. **Verify configuration** — Before adding or modifying configuration:
   - Confirm the config key exists in the current version
   - Confirm the expected value type and valid ranges
   - Check for renamed or removed config options between versions

4. **Document the verification** — Note the source (URL, doc page, version) when the API usage is non-obvious or version-sensitive.

### Verification Strategies

| Strategy | When to use |
|----------|-------------|
| **context7 MCP** | Preferred for any supported library — provides version-pinned docs |
| **Official docs (WebFetch)** | When context7 does not cover the library or version |
| **Source code (Read)** | When docs are ambiguous — check the actual library source in node_modules, site-packages, vendor, etc. |
| **Changelog / migration guide** | When upgrading or when behavior seems different from training data |

### When to Use

- During `/gbm.implement` (full mode) — always active
- During `/gbm.lite.implement` (lite mode) — always active
- When using any framework API, library function, or config option
- When code from training data "looks right" but has not been verified
- When a test failure suggests an API behaves differently than expected
- When upgrading dependencies

### Anti-Rationalization Table

| Rationalization | Counter |
|-----------------|---------|
| "I know this API" | You know v3. The project uses v5. Check the docs. |
| "This is a standard pattern" | Standard in which version? The default changed in v4.2. Check the docs. |
| "The types will catch any mistakes" | Types catch shape mismatches, not semantic behavior changes. A function with the same signature can have different behavior between versions. |
| "I'll check if it breaks" | Runtime failures in production are more expensive than a 30-second doc check. Verify before you ship. |
| "The documentation is probably the same" | If it were, major versions would not exist. Check the docs. |
| "I've used this library many times" | Familiarity breeds assumption. The most dangerous mistakes come from APIs you think you know. |

### Red Flags

- Using an API without knowing the exact library version in the project
- Calling a function with parameters from memory without doc verification
- Copy-pasting API usage from a different project without checking versions match
- Using deprecated APIs that still work but have replacements
- Configuring a library with options that existed in a previous version but were removed or renamed
- Ignoring deprecation warnings during testing
- Assuming a third-party API is stable across versions because "it's mature"

### Verification / Exit Criteria

For each external API usage:
- [ ] Library version identified from project lock file or dependency manifest
- [ ] API signature verified against official docs for the pinned version
- [ ] No deprecated functions used without explicit justification
- [ ] Configuration options confirmed valid for the current version
- [ ] Version-sensitive behavior documented in code comments where non-obvious

For the overall implementation:
- [ ] All framework/library API calls verified against source documentation
- [ ] No training-data-only assumptions in the implementation
- [ ] Technology stack in architecture docs matches actual usage

### Gate Note

This skill performs behavioral guidance only. The calling command (`/gbm.implement` or `/gbm.lite.implement`) owns file creation, test execution, and commit orchestration.

Do not create, update, or delete files as part of this skill.
