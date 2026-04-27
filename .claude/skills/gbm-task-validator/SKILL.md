---
name: gbm-task-validator
description: >
  Validates task decomposition in GoBuildMe tasks.md for completeness,
  parallelizability, and proper acceptance criteria traceability. Catches
  over-broad or under-specified tasks before implementation starts. Invoked
  by /gbm.tasks after task breakdown is generated, before /gbm.analyze.
  Runs in a checker loop (max 2 iterations). Checks that every AC is covered,
  tasks are atomic, and task numbering is consistent with plan phases.
user-invocable: false
allowed-tools:
  - Read
  - Glob
  - Grep
---

## GoBuildMe Context

> **Role**: Task decomposition validator for `/gbm.tasks`.
> Runs after `tasks.md` is generated. Output drives a convergence loop (max 2 iterations).
> `TASKS_NEED_REVISION` findings cause `/gbm.tasks` to revise `tasks.md` and re-check.
> Analysis-only skill: `/gbm.tasks` persists canonical task artifacts.

**Path resolution (workspace-aware):**
- Use preflight-resolved variables when available: `GBM_ROOT`, `ARCHITECTURE_DIRS`, `CONSTITUTION_PATH`, `FEATURE_DIR`.
- Architecture search order is module-level then root-level via `ARCHITECTURE_DIRS`.
- Fall back to nearest `.gobuildme/` only when preflight variables are unavailable.

Load before executing (skip silently if not found):

| Resource | Path |
|----------|------|
| Session state | `$GBM_ROOT/.gobuildme/session-state.md` |
| Constitution | `$CONSTITUTION_PATH` |
| Feature spec | `$FEATURE_DIR/spec.md` |
| Feature plan | `$FEATURE_DIR/plan.md` |
| Feature tasks | `$FEATURE_DIR/tasks.md` |
| Feature scope | `$FEATURE_DIR/scope.json` |

**Feature dir resolution**: Use preflight-provided `FEATURE_DIR` when available. Otherwise read `Feature directory:` from session-state.md. If unresolved, emit:
`"⚠️ FEATURE_DIR unresolved — task validation scope confidence is reduced."`
and continue (non-blocking).

---

## Skill: Task Decomposition Validator

Purpose: ensure tasks.md is complete, traceable, and safe to implement before /gbm.analyze and /gbm.implement begin.

### Prerequisite checks

1. If `$FEATURE_DIR/tasks.md` is missing, emit:
   `"❌ tasks.md missing. Run /gbm.tasks to generate a task breakdown before validating."`
   and return `TASKS_NEED_REVISION`.
2. If `$FEATURE_DIR/spec.md` is missing, emit:
   `"❌ spec.md missing. Cannot validate AC traceability without spec."`
   and return `TASKS_NEED_REVISION`.
3. If `$FEATURE_DIR/plan.md` is missing, emit:
   `"⚠️ plan.md missing — phase coverage check will be skipped."`
   and continue (non-blocking).

### Validation checks

**1. AC traceability** (mandatory)
- Every acceptance criterion in spec.md is referenced by at least one task.
- Tasks that span multiple ACs are flagged for potential split.

**2. Atomicity**
- Each task can be completed in a single bounded session.
- No tasks with implicit sequential sub-dependencies (these must be explicit subtasks).

**3. Parallelizability**
- Tasks that can run in parallel are identified.
- Tasks with blocking dependencies are explicitly linked.

**4. Completeness**
- All phases from plan.md are covered by at least one task.
- No orphan tasks (tasks that don't map to any plan phase or AC).

**5. Numbering consistency**
- Task IDs follow the hierarchical scheme used in `tasks.md` (for example: `1`, `1-1`, `1-1-1`).
- No duplicate IDs.

### Scope check

If `$FEATURE_DIR/scope.json` exists, verify that each task only touches files/patterns listed in `allowed_files` or `allowed_patterns`.

### Output contract

Return in command response: status and failing checks — for use by the `/gbm.tasks` convergence loop.

- `TASKS_APPROVED` — all checks pass; `/gbm.tasks` may proceed to lock tasks.
- `TASKS_NEED_REVISION` — list specific failing tasks with check names and required fixes; `/gbm.tasks` revises and re-checks (max 2 iterations).

Return in command response only. Do not create, update, or delete files as part of this skill.

---

## When to Use

| Situation | Action |
|-----------|--------|
| `/gbm.tasks` just generated `tasks.md` | Invoke this skill as part of the checker loop (max 2 iterations) before proceeding to `/gbm.analyze`. |
| Task breakdown feels too coarse or too fine | Run to detect over-broad tasks (multi-AC) or under-specified tasks (no clear completion criteria). |
| Spec ACs were updated after task decomposition | Re-validate to catch new ACs that lack task coverage. |
| Plan phases changed and tasks may be orphaned | Run to detect orphan tasks or uncovered plan phases. |
| Scope.json was tightened and tasks may reference out-of-scope files | Run to verify each task only touches allowed files/patterns. |

## Anti-Rationalization Table

| Rationalization | Rebuttal |
|----------------|----------|
| "Tasks are just internal notes" | Poorly decomposed tasks lead to integration failures and scope creep. |
| "The developer will figure out the right granularity" | Ambiguous task boundaries cause parallel work collisions and duplicate effort. Explicit validation prevents this. |
| "We already validated tasks by reading them" | Human review misses numbering gaps, orphan tasks, and AC coverage holes that mechanical checks catch reliably. |
| "Validation slows us down" | Two iterations max. Catching a missing AC link now saves a full rework cycle during `/gbm.implement`. |
| "The tasks match the plan, that's good enough" | Tasks must trace to both plan phases and spec ACs. Plan coverage alone misses acceptance criteria that no task addresses. |
| "This is a small feature, validation is overkill" | Small features with poorly decomposed tasks are the ones most likely to silently miss an AC during implementation. |

## Red Flags

- **ACs in `spec.md` with no corresponding task**: Every acceptance criterion must be traceable to at least one task. Missing links mean untested requirements.
- **Tasks spanning multiple ACs without explicit subtasks**: A task that covers AC-001 and AC-003 is likely too broad and should be split.
- **Duplicate task IDs**: Numbering collisions cause confusion in progress tracking and verification matrix references.
- **Orphan tasks with no plan phase or AC mapping**: Tasks that exist but don't trace to any plan phase or AC are scope creep or leftover artifacts.
- **Tasks referencing files outside `scope.json` allowed patterns**: Indicates scope violation that will be caught later at review — better to catch it here.
- **Circular or implicit sequential dependencies**: Tasks that depend on each other without explicit linking create hidden blocking chains.
- **All tasks marked as parallelizable**: Real task graphs have dependencies. If every task is independent, the decomposition likely missed integration points.

## Verification / Exit Criteria

- Every AC in `spec.md` is referenced by at least one task.
- Every plan phase has at least one covering task.
- No duplicate task IDs exist.
- No orphan tasks (tasks without plan phase or AC mapping).
- Tasks referencing files stay within `scope.json` allowed patterns (when scope.json exists).
- Skill returns `TASKS_APPROVED` or `TASKS_NEED_REVISION` with specific failing checks.
- No files are created, updated, or deleted by this skill.
