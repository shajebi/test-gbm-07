---
name: gbm-test-generator
description: >
  Generates test cases from acceptance criteria in GoBuildMe spec.md using
  Given/When/Then format. Produces a structured test plan with unit, integration,
  and edge-case coverage aligned to the verification matrix. Invoked by /gbm.verify
  before test implementation begins, or when the user asks to generate tests from ACs.
  Requires spec.md with clearly defined acceptance criteria. Writes test cases to
  verification-matrix.json and a human-readable tests-plan.md.
user-invocable: true
allowed-tools:
  - Read
  - Glob
  - Grep
  - Write
  - Edit
---

## GoBuildMe Context

> **Role**: Test case generator for `/gbm.verify`.
> Runs before test implementation begins. Translates spec ACs into concrete Given/When/Then test cases.
> Output guides test implementation and populates `verification-matrix.json`.

**Path resolution (workspace-aware):**
- Use preflight-resolved variables when available: `GBM_ROOT`, `ARCHITECTURE_DIRS`, `CONSTITUTION_PATH`, `FEATURE_DIR`.
- Architecture search order is module-level then root-level via `ARCHITECTURE_DIRS`.
- Fall back to nearest `.gobuildme/` only when preflight variables are unavailable.

Load before executing (skip silently if not found):

| Resource | Path |
|----------|------|
| Session state | `$GBM_ROOT/.gobuildme/session-state.md` |
| Constitution | `$CONSTITUTION_PATH` |
| Technology stack | `<arch_dir>/technology-stack.md` for each `<arch_dir>` in `ARCHITECTURE_DIRS` |
| Architecture summary | `<arch_dir>/architecture-summary.md` |
| Component architecture | `<arch_dir>/component-architecture.md` |
| Grounding context | `<arch_dir>/grounding-context.md` |
| Feature spec | `$FEATURE_DIR/spec.md` |
| Feature plan | `$FEATURE_DIR/plan.md` |
| Verification matrix | `$FEATURE_DIR/verification/verification-matrix.json` |

**Feature dir resolution**: Read `Feature directory:` from session-state.md, or derive from `git branch --show-current`.

---

## Skill: Test Case Generator

Purpose: translate acceptance criteria into concrete, runnable test cases before implementation begins.

### Prerequisite checks

1. If `$FEATURE_DIR/spec.md` is missing, emit:
   `"❌ spec.md missing. Cannot generate test cases without acceptance criteria. Run /gbm.specify first."`
   and stop.
2. If `$FEATURE_DIR/plan.md` is missing, emit:
   `"⚠️ plan.md missing — integration point coverage will be estimated from spec only."`
   and continue (non-blocking).

### Generation process

**1. Parse acceptance criteria**
- Extract each AC from spec.md.
- Identify AC type: functional, non-functional (performance/SLA), security, integration.

**2. For each AC, generate test cases**

| Test type | When to generate |
|-----------|----------------|
| Unit | AC tests a single function/method in isolation |
| Integration | AC involves multiple components or external services |
| Edge case | AC has boundary conditions, error states, or unusual inputs |
| Security | AC involves auth, input validation, or data access |

Use `technology-stack.md` to generate language/framework-appropriate test stubs. Use `component-architecture.md` to identify integration boundaries that require integration tests.

**3. Format each test case (Given/When/Then)**
```
TC-{ac_id}-{n}: [test name]
Type: unit | integration | edge | security
Given: <preconditions>
When: <action>
Then: <expected outcome>
Assertion: <specific check to verify>
```

**4. Coverage check**
- Every AC must have at least one test case.
- Every HIGH-risk AC must have at least one edge case test.
- Integration points identified in `component-architecture.md` or `architecture-summary.md` must have integration tests.

### Output

Update `$FEATURE_DIR/verification/verification-matrix.json` — add `test_cases` array to each AC entry.

Write human-readable summary to `$FEATURE_DIR/tests-plan.md`:

```markdown
## Test Cases

### AC-001: [AC description]
- TC-001-1: Happy path — [description]
- TC-001-2: Edge case — [description]
- TC-001-3: Error path — [description]
```

Minimum coverage targets: unit ≥90% | integration ≥85% | overall ≥85% (or per constitution policy).

---

## When to Use

| Situation | Action |
|-----------|--------|
| `/gbm.verify` is about to begin test implementation | Invoke this skill to generate the test plan from spec ACs before writing any test code. |
| Verification matrix is empty or has no `test_cases` entries | Run this skill to populate test cases for each AC. |
| Spec ACs changed after initial test generation | Re-run to detect coverage gaps from new or modified acceptance criteria. |
| User explicitly asks "generate tests from my spec" | Invoke directly as a user-invocable skill. |
| Plan.md was updated with new integration points | Re-run to pick up integration test cases for newly identified boundaries. |

## Anti-Rationalization Table

| Rationalization | Rebuttal |
|----------------|----------|
| "The code is simple, doesn't need tests" | Simple code has hidden edge cases. And tests document expected behavior for future maintainers. |
| "We'll write tests after implementation" | Tests written after the fact verify what was built, not what was specified. Generate the plan first to catch spec gaps early. |
| "Manual testing is enough for this feature" | Manual testing is unrepeatable. A generated test plan ensures coverage persists across regressions and maintainers. |
| "The ACs are too vague to write tests for" | That is the signal, not the excuse. Vague ACs must be clarified before implementation, and test generation exposes exactly which ACs are under-specified. |
| "We already have tests from a similar feature" | Similar is not identical. Reuse test patterns, but generate fresh cases tied to this feature's specific acceptance criteria. |

## Red Flags

- **Zero edge-case tests for HIGH-risk ACs**: Every HIGH-risk acceptance criterion must have at least one edge-case test. If the generator produces none, the AC is likely under-specified.
- **No integration tests when `component-architecture.md` identifies cross-component boundaries**: Integration boundaries without integration tests are coverage gaps hiding behind unit test counts.
- **Test cases that restate the AC without adding specificity**: A test case like "Given the feature works, When used, Then it works" adds no verification value. Each test must name concrete inputs and expected outputs.
- **All tests are happy-path only**: Real bugs live in error paths, boundary conditions, and unexpected inputs. A plan with zero error-path tests is incomplete.
- **Verification matrix entries with empty `test_cases` arrays after generation**: Indicates an AC the skill could not decompose. Investigate whether the AC is testable as written.
- **Test plan references components not in scope.json**: Tests should validate in-scope behavior. Out-of-scope references suggest scope creep or a stale scope definition.

## Verification / Exit Criteria

- Every AC in `spec.md` has at least one corresponding test case in the generated plan.
- Every HIGH-risk AC has at least one edge-case or error-path test case.
- Integration points from `component-architecture.md` or `architecture-summary.md` have matching integration test cases.
- `verification-matrix.json` is updated with `test_cases` arrays for all AC entries.
- `tests-plan.md` is written with human-readable Given/When/Then summaries grouped by AC.
- No test case has empty or placeholder `Given`, `When`, `Then`, or `Assertion` fields.
