---
name: gbm-debugging
description: >
  Stop-the-line debugging methodology for test failures, build breaks, and
  runtime errors. Classification: reactive. Loaded only when errors trigger it,
  not during normal workflow. Structured triage: is it a target-repo bug, a
  GoBuildMe product bug, or an environment issue? Stop, reproduce, isolate,
  hypothesize, verify, fix. No guessing. Non-mutating: does not create, update,
  or delete files.
user-invocable: false
allowed-tools:
  - Read
  - Glob
  - Grep
  - Bash
---

## GoBuildMe Context

> **Role**: Reactive debugging guide loaded only when errors trigger it.
> Provides structured triage and debugging methodology for failures.
> Classification: **reactive** -- this skill does NOT appear in skill-selection.json.
> No receipt. No completion validation check. Loaded only when errors occur.

**Path resolution (workspace-aware):**
- Use preflight-resolved variables when available: `GBM_ROOT`, `ARCHITECTURE_DIRS`, `CONSTITUTION_PATH`, `FEATURE_DIR`.
- Architecture search order is module-level then root-level via `ARCHITECTURE_DIRS`.
- Fall back to nearest `.gobuildme/` only when preflight variables are unavailable.

Load before executing (skip silently if not found):

| Resource | Path |
|----------|------|
| Session state | `$GBM_ROOT/.gobuildme/session-state.md` |
| Constitution | `$CONSTITUTION_PATH` |
| Grounding context | `<arch_dir>/grounding-context.md` |
| Lessons learned | `<arch_dir>/lessons-learned.md` |
| Feature spec | `$FEATURE_DIR/spec.md` |
| Feature scope | `$FEATURE_DIR/scope.json` |
| Verification matrix | `$FEATURE_DIR/verification/verification-matrix.json` |

---

## Skill: Debugging Methodology

Purpose: When something breaks, follow a structured methodology instead of guessing. Reproduce first, isolate the fault, form a hypothesis, verify it, then fix.

### Stop-the-Line Protocol

When a test fails, build breaks, or runtime error occurs:

1. **STOP.** Do not attempt a fix before understanding the failure.
2. **Read the full error.** Not just the last line -- the full stack trace, build log, or test output.
3. **Reproduce.** Run the failing command or test in isolation. If it cannot be reproduced, the diagnosis changes fundamentally.
4. **Isolate.** Narrow the failure to the smallest reproducible case. Which file, function, line, or input triggers it?
5. **Hypothesize.** Form exactly one hypothesis about the root cause. Write it down (mentally or literally).
6. **Verify.** Test the hypothesis with a targeted experiment. Not "try this and see" -- a specific prediction: "if my hypothesis is correct, then X will happen when I do Y."
7. **Fix.** Only after the hypothesis is verified, apply the minimal fix. One change at a time.
8. **Confirm.** Re-run the original failing command to confirm the fix resolves the issue without introducing regressions.

### Triage Classification

Every failure belongs to exactly one category. Classify before debugging:

| Category | Signal | Action |
|----------|--------|--------|
| **Target-repo bug** | Test logic error, application code defect, misconfigured dependency | Fix in the target repo within the current feature scope |
| **GoBuildMe product bug** | Generated command, script, validator, or template produces incorrect behavior | Trace back to the GoBuildMe source repo; do not patch target artifacts |
| **Environment issue** | Missing tool, wrong version, network failure, permission denied | Fix the environment; document in dev-environment.md if persistent |

**Critical rule**: If the failure is a GoBuildMe product bug, do not hand-edit generated artifacts in the target repo. The fix must be applied in the GoBuildMe source repository and re-generated. Route to `gbm-runtime-troubleshooter` if installed.

### Debugging Techniques

**Read before running**
- Read the failing test file and the code under test before running anything.
- Check recent git changes (`git log --oneline -10`, `git diff HEAD~1`) to identify what changed.
- Check lessons learned for known issues matching the failure pattern.

**Isolate the failure**
- Run the single failing test, not the full suite: `pytest tests/path/test_file.py::test_name -v`.
- Use verbose/debug flags to get more output: `pytest -vvs`, `make VERBOSE=1`, `node --inspect`.
- Check whether the failure is deterministic. Run it three times. Flaky failures have different root causes.

**Binary search for regressions**
- If the test passed before and fails now, use `git bisect` (or manual binary search through recent commits) to find the introducing commit.
- Once the introducing commit is found, the fix is usually obvious from the diff.

**Environment verification**
- Check tool versions: `python --version`, `node --version`, `go version`.
- Check dependencies: `pip list`, `npm ls`, `go mod verify`.
- Check for multiple install paths: `which python`, `which gobuildme` -- version confusion from competing installs is a common trap.

### Structured Error Analysis

When analyzing an error, extract these fields:

```
Error type: <exception class, exit code, or error category>
Location: <file:line or command that failed>
Message: <exact error message text>
Context: <what was happening when the error occurred>
Last known good: <when did this last work, if known>
Hypothesis: <single hypothesis about root cause>
Verification: <specific experiment to test the hypothesis>
```

### What NOT to Do

- **Do not guess.** "Try this and see" is not debugging. It is coin-flipping.
- **Do not apply multiple changes at once.** If you change three things, you do not know which one fixed it (or which one introduced a new bug).
- **Do not ignore warnings.** Warnings frequently become errors. Read them.
- **Do not assume "it works on my machine."** Reproduce in the same environment where the failure occurred.
- **Do not patch symptoms.** A try/except that swallows the error is not a fix. Find and fix the root cause.
- **Do not skip the confirmation step.** A fix that was not verified to resolve the original failure is not a fix.

---

## When to Use

- When a test fails during `/gbm.implement` or `/gbm.verify`.
- When a build breaks during CI or local development.
- When a runtime error occurs during command execution.
- When a gate fails unexpectedly and the cause is not immediately obvious.
- When a previously passing test starts failing after changes.

## Anti-Rationalization Table

| Temptation | Why it fails |
|------------|-------------|
| "Let me just try a quick fix" | Quick fixes without understanding the root cause introduce new bugs or mask the real issue. |
| "The error message is clear enough" | Error messages describe symptoms, not causes. The root cause is often elsewhere. |
| "It is probably a flaky test" | Flaky tests have deterministic root causes (race conditions, shared state, ordering dependencies). Find them. |
| "I will add a try/except to handle it" | Swallowing exceptions hides bugs. Fix the cause, not the symptom. |
| "The test is wrong, not the code" | Verify this hypothesis before changing the test. Tests that were passing are probably correct. |
| "It works locally so CI is broken" | Environment differences are real bugs. Reproduce the CI environment locally. |

## Red Flags

- Applying a fix without first reproducing the failure.
- Changing multiple files simultaneously to "fix" a single test failure.
- Adding exception handlers without understanding what exception occurs and why.
- Modifying generated GoBuildMe artifacts in the target repo instead of tracing to the source.
- Dismissing a failure as "flaky" without investigating the root cause.
- Skipping the confirmation step after applying a fix.

## Verification / Exit Criteria

Since this is a reactive skill, verification is embedded in the methodology:

1. The failure has been reproduced in isolation.
2. The root cause has been identified and classified (target-repo, GoBuildMe product, or environment).
3. A single hypothesis has been verified with a targeted experiment.
4. The fix is minimal and addresses the root cause, not symptoms.
5. The original failing command passes after the fix.
6. No regressions have been introduced (related tests still pass).

## Non-Mutation Contract

Do not create, update, or delete files as part of this skill.

Debugging guidance only. When code changes are needed to fix the identified issue, they are made by the agent operating under the current workflow command (e.g., `/gbm.implement`, `/gbm.verify`), not by this skill directly.
