---
name: gbm-incremental-implementation
description: >
  Chunk-by-chunk implementation with verification between chunks. Enforces the
  discipline of breaking work into small, independently correct pieces — each
  implemented, verified (tests pass, lint clean), and committed before
  proceeding to the next. Always-active behavioral skill: receipts required
  during /gbm.implement and /gbm.lite.implement.
classification: always
user-invocable: false
allowed-tools:
  - Read
  - Glob
  - Grep
---

## GoBuildMe Context

> **Role**: Behavioral guardrail for implementation phases.
> classification: `always` — receipts required in full/lite implement.
> Enforces incremental, chunk-by-chunk implementation with verification gates
> between each chunk. Does not own file creation — the calling command does.

**Path resolution (workspace-aware):**
- Use preflight-resolved variables when available: `GBM_ROOT`, `FEATURE_DIR`.
- Fall back to nearest `.gobuildme/` only when preflight variables are unavailable.

Load before executing (skip silently if not found):

| Resource | Path |
|----------|------|
| Session state | `$GBM_ROOT/.gobuildme/session-state.md` |
| Feature tasks | `$FEATURE_DIR/tasks.md` |
| Feature plan | `$FEATURE_DIR/plan.md` |
| Feature scope | `$FEATURE_DIR/scope.json` |
| Verification matrix | `$FEATURE_DIR/verification/verification-matrix.json` |
| Grounding context | `<arch_dir>/grounding-context.md` |
| Lessons learned | `<arch_dir>/lessons-learned.md` |

---

## Skill: Incremental Implementation

Purpose: prevent large, monolithic implementation passes that compound bugs and make failures difficult to diagnose.

### Core Principle

Never implement everything at once. Break the work into small chunks, implement one chunk, verify it works (tests pass, lint clean), commit, then proceed to the next. Each chunk must be independently correct.

### Workflow

0. **Challenge the plan before coding** — Re-read `plan.md` and `tasks.md` as execution artifacts, not infallible truth. Before touching code, surface contradictions, stale assumptions, impossible ordering, missing prerequisites, or repo drift that makes the plan unsafe. Stop and raise those issues before implementing.

1. **Decompose** — Read `tasks.md` and `plan.md`. Break each task into the smallest independently testable chunks. A chunk is typically one function, one method, one handler, one migration, or one configuration change.

2. **Implement one chunk** — Write only the code for the current chunk. Do not touch code for future chunks.

3. **Verify the chunk** — Run tests and lint. The chunk must:
   - Pass all existing tests (no regressions)
   - Pass its own new tests (if applicable)
   - Be lint-clean

4. **Commit the chunk** — Create a focused commit for the verified chunk. The commit message should describe what the chunk does, not what the feature will eventually do.

5. **Repeat** — Move to the next chunk. If a chunk fails verification, fix it before moving on. Never skip a failed verification to "come back to it later."

### Chunk Sizing Guidelines

| Signal | Chunk is too large |
|--------|--------------------|
| More than ~50 lines changed | Split into smaller pieces |
| Touches more than 2-3 files | Consider splitting by file boundary |
| Requires understanding the whole feature to review | Extract the independently testable part |
| "I'll test this after the next chunk" | The chunk boundary is wrong |

| Signal | Chunk is too small |
|--------|-------------------|
| The chunk has no testable behavior | Merge with its dependent chunk |
| The commit message is "add import" | Combine with the code that uses it |

### When to Use

- During `/gbm.implement` (full mode) — always active
- During `/gbm.lite.implement` (lite mode) — always active
- Any time implementation involves more than a single trivial change

### Anti-Rationalization Table

| Rationalization | Counter |
|-----------------|---------|
| "I'll implement it all and test at the end" | Bugs compound. Finding a bug in chunk 5 when chunks 1-4 are untested means debugging 5 chunks, not 1. |
| "These changes are too interconnected to split" | If they are truly interconnected, they share an interface boundary. Implement and test the interface first, then the implementations. |
| "Splitting slows me down" | Debugging a monolithic implementation that fails 200 lines in is slower. The fastest path is small verified steps. |
| "I know this code works" | You know it compiles. You do not know it is correct until tests prove it. |
| "The tests will catch any issues at the end" | Tests catch issues at the end by telling you something is broken. They do not tell you which of 5 uncommitted chunks broke it. |
| "The plan is approved, so I should just execute it literally" | Approved plans can still be stale or inconsistent with repo reality. Challenge contradictions before coding; do not cargo-cult the plan. |

### Red Flags

- Implementing more than one task from `tasks.md` without committing
- Skipping test runs between chunks ("I'll run them all at the end")
- A single commit touching 10+ files across multiple concerns
- Saying "this is a small change" for something that modifies core logic
- Deferring lint fixes to a "cleanup pass" after implementation
- Treating `plan.md` as unquestionable even when current code, dependencies, or task ordering contradict it

### Verification / Exit Criteria

For each chunk:
- [ ] Tests pass (no regressions, new tests green)
- [ ] Lint clean (no new warnings)
- [ ] Committed with a focused message
- [ ] Previous chunks remain stable

For the overall implementation:
- [ ] All tasks from `tasks.md` are covered
- [ ] Each chunk was independently verified before the next began
- [ ] No "fixup" commits that repair earlier chunks

### Gate Note

This skill performs behavioral guidance only. The calling command (`/gbm.implement` or `/gbm.lite.implement`) owns file creation, test execution, and commit orchestration.

Do not create, update, or delete files as part of this skill.
