---
name: gbm-tdd-cycle
description: >
  Red-Green-Refactor discipline for test-driven development. Enforces the
  cycle of writing a failing test first (Red), writing minimum code to pass
  (Green), then refactoring while tests stay green. Always-active behavioral
  skill: receipts required during /gbm.implement and /gbm.lite.implement.
classification: always
user-invocable: false
allowed-tools:
  - Read
  - Glob
  - Grep
---

## GoBuildMe Context

> **Role**: Behavioral guardrail for TDD discipline during implementation.
> classification: `always` — receipts required in full/lite implement.
> Enforces Red-Green-Refactor: failing test first, minimal code to pass,
> then refactor with tests green. Does not own file creation — the calling
> command does.

**Path resolution (workspace-aware):**
- Use preflight-resolved variables when available: `GBM_ROOT`, `FEATURE_DIR`.
- Fall back to nearest `.gobuildme/` only when preflight variables are unavailable.

Load before executing (skip silently if not found):

| Resource | Path |
|----------|------|
| Session state | `$GBM_ROOT/.gobuildme/session-state.md` |
| Feature spec | `$FEATURE_DIR/spec.md` |
| Feature tasks | `$FEATURE_DIR/tasks.md` |
| Feature scope | `$FEATURE_DIR/scope.json` |
| Verification matrix | `$FEATURE_DIR/verification/verification-matrix.json` |
| Grounding context | `<arch_dir>/grounding-context.md` |
| Lessons learned | `<arch_dir>/lessons-learned.md` |
| Testing patterns | `$SKILLS_DIR/gbm-tdd-cycle/references/testing-patterns.md` |

---

## Skill: TDD Cycle Enforcement

Purpose: ensure every behavior-bearing code change is driven by a test that failed first, passed with minimal code, and survived refactoring.

### Core Principle

Write a failing test first (Red). Write the minimum code to make it pass (Green). Refactor while tests stay green. Never skip the Red phase. Tests must fail before implementation — this proves they exercise the right behavior, not just confirm what the code happens to do.

### Workflow

1. **Red** — Write a test for the next behavior. Run it. It **must fail**. If it passes, the test is not testing new behavior — either the behavior already exists or the test is wrong.

2. **Green** — Write the **minimum** code to make the failing test pass. Do not write code for future tests. Do not optimize. Do not refactor. Just make the test green.

3. **Refactor** — With all tests green, improve the code: extract methods, rename variables, simplify conditionals, remove duplication. Run tests after each refactoring step. If a test goes red during refactoring, revert the refactoring step — do not fix forward.

4. **Repeat** — Return to Red for the next behavior.

### The Red Phase Is Non-Negotiable

Why the test must fail first:
- A test that passes immediately proves nothing about new behavior
- A test that was never red may be testing the wrong thing
- The Red phase is the only proof that the test has discriminating power
- Skipping Red produces confirmation tests: they confirm the code does what it does, not what it should do

### When to Use

- During `/gbm.implement` (full mode) — always active
- During `/gbm.lite.implement` (lite mode) — always active
- Any time new behavior-bearing code is written
- When fixing bugs: write the failing test that reproduces the bug first

### Anti-Rationalization Table

| Rationalization | Counter |
|-----------------|---------|
| "I'll write tests after" | You won't. And if you do, they'll be confirmation tests that prove the code does what it does, not that it does what it should. |
| "This is too simple to need a test" | Simple code that breaks in production is indistinguishable from complex code that breaks in production. Write the test. |
| "I know this works, I just need the test for coverage" | If you know it works, the test is free — write it first and prove it. |
| "TDD slows me down" | TDD slows writing code. It dramatically accelerates delivering correct code. The time saved debugging exceeds the time spent on Red-Green-Refactor. |
| "I'll refactor later" | You won't. Technical debt accrues interest. Refactor now while the tests are green and the code is fresh in context. |
| "The test framework doesn't support this easily" | That is a tooling problem, not a reason to skip TDD. Fix the tooling or find a testable seam. |

### Red Flags

- Writing implementation code before any test exists for the behavior
- A test that passes on the first run (never went Red)
- Writing multiple tests before any implementation (batch-testing, not TDD)
- Refactoring while tests are red
- "I'll add tests in a follow-up PR"
- Test files that only exist as empty stubs or skipped tests
- Tests whose assertions are derived from calling the function under test (tautological)

### Verification / Exit Criteria

For each TDD cycle:
- [ ] Test was written and confirmed to **fail** (Red)
- [ ] Minimum code was written to make the test **pass** (Green)
- [ ] Code was refactored with tests **staying green** (Refactor)
- [ ] No implementation code was written without a preceding failing test

For the overall implementation:
- [ ] Every AC in `spec.md` has at least one test that went through Red-Green-Refactor
- [ ] Test coverage aligns with `verification-matrix.json`
- [ ] No tautological tests (assertions derived from the function under test)
- [ ] No skipped or pending tests for implemented behavior

### Progressive Disclosure

For detailed patterns on unit tests, integration tests, edge cases, mocking strategies, and test data management, see `references/testing-patterns.md`.

### Gate Note

This skill performs behavioral guidance only. The calling command (`/gbm.implement` or `/gbm.lite.implement`) owns file creation, test execution, and commit orchestration.

Do not create, update, or delete files as part of this skill.
