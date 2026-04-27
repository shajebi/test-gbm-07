---
name: gbm-governance
description: >
  Gate evaluation, project diagnostics, and enforcement status for GoBuildMe
  projects. Use before /gbm.review or /gbm.push to pre-check which gates
  will pass/fail. Use when something seems wrong with project state or
  artifacts. Analysis-only: does not modify files.
user-invocable: false
allowed-tools:
  - Read
  - Glob
  - Grep
  - Bash
---

## GoBuildMe Context

> **Role**: Governance evaluator and diagnostics runner.
> Evaluates gates, checks project health, and reports enforcement status.
> Does not modify files — results are for the calling command to act on.

**Path resolution (workspace-aware):**
- Use preflight-resolved variables when available: `GBM_ROOT`, `FEATURE_DIR`.
- Fall back to nearest `.gobuildme/` only when preflight variables are unavailable.

Load before executing (skip silently if not found):
1. `.gobuildme/policies/constitution.md` — policy context for gate evaluation
2. `.gobuildme/manifest.json` — gate configuration (workflow_enforcement section)
3. `$FEATURE_DIR/tasks.md` — task completion gate input
4. `$FEATURE_DIR/verification/verification-matrix.json` — evidence gate input
5. `$FEATURE_DIR/verification/resume-state.json` — cached handoff state (may be stale)

## Gate Evaluation

Evaluate gates programmatically before review or push:

```bash
# Evaluate all gates with Python evaluators
gobuildme governance run --feature "$FEATURE" --json

# Evaluate specific gates only
gobuildme governance run --feature "$FEATURE" --gates task_completion_gate,evidence_gate --json

# Respect workflow mode (quickfix is the only workflow that demotes blocking behavior)
gobuildme governance run --feature "$FEATURE" --workflow-mode lite --json
```

**Exit codes**: `0` = all gates passed or warn-only, `1` = at least one blocking gate failed.

**JSON result shape** (per gate):
```json
{
  "gate": "evidence_gate",
  "mode": "warn",
  "status": "fail",
  "severity": "high",
  "blocking": false,
  "summary": "3 passed verification items missing evidence"
}
```

**Gates with Python evaluators**: `task_completion_gate`, `evidence_gate`, `coverage_gate_mode`, `code_quality_gate`, `architecture_gate_mode`.

## Gate Status

View current enforcement levels:

```bash
gobuildme gates status         # Rich table with advisory labels
gobuildme gates status --json  # Machine-readable
```

The "Enforcement" column shows `enforced` or `advisory`. Advisory gates (behavioral/template-only like `dod_mode`) have no script enforcement.

## Project Diagnostics

Check project health when something seems wrong:

```bash
gobuildme diagnose                     # Full health check
gobuildme diagnose --feature auth      # Feature-specific
gobuildme diagnose --json              # Machine-readable
```

**Checks performed**:
- Manifest health (exists, valid JSON, version)
- Script directories (bash + PowerShell presence)
- Feature artifact consistency (request.md, tasks.md presence)
- Verification matrix validity (JSON parse, pass/fail counts)
- Resume-state staleness (cached counts vs actual artifact counts)
- Metadata persistence errors (accumulated write failures)

**Exit codes**: `0` = all checks passed, `1` = at least one failure.

## When to Use

| Situation | Command |
|-----------|---------|
| Pre-check before `/gbm.review` or `/gbm.push` | `gobuildme governance run --feature $FEATURE --json` |
| Debugging why push was blocked | `gobuildme gates status --json` to see enforcement levels |
| Something seems wrong with artifacts | `gobuildme diagnose --feature $FEATURE` |
| After unexpected errors | `gobuildme diagnose` to check manifest and metadata errors |
| Checking if resume state is fresh | `gobuildme diagnose --feature $FEATURE` (checks staleness) |

## Anti-Rationalization Table

| Excuse | Rebuttal |
|--------|----------|
| "Governance slows us down" | Governance prevents the rework that actually slows you down. |
| "We can check gates manually later" | Manual checks are forgotten; automated pre-checks catch failures before they block push. |
| "Quickfix doesn't need governance" | Even quickfix evaluates gates — it only demotes blocking behavior, it does not skip checks. |
| "Diagnostics are only for broken projects" | Diagnostics detect silent drift (stale resume state, metadata errors) before it becomes visible failure. |

## Red Flags

- Skipping `governance run` before `/gbm.review` or `/gbm.push` and being surprised by gate failures.
- Ignoring `gobuildme diagnose` output when artifacts seem inconsistent.
- Treating advisory gates as irrelevant — advisory today may become enforced after a policy change.
- Assuming resume-state.json is fresh without running diagnostics to check staleness.

## Verification / Exit Criteria

- All blocking gates report `pass` or `warn` (no unresolved `fail` with `blocking: true`).
- `gobuildme diagnose` returns exit code `0` with no failures.
- Gate enforcement levels match expected policy (check `gobuildme gates status --json`).
- Resume-state staleness is addressed if diagnostics flag it.

## Constraints

- Do not create, update, or delete files as part of this skill.
- Return in command response only. Let the calling command (`/gbm.review`, `/gbm.push`) own persistence and workflow decisions.
- Gate evaluation is read-only — it reports status, does not enforce. The calling script or command decides what to do with the results.
