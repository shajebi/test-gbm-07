---
name: gbm-vertical-slicing
description: >
  Enforces vertical over horizontal task decomposition in GoBuildMe Spec-Driven
  Development. Validates that each task in tasks.md delivers end-to-end value
  (vertical slice) rather than layer-by-layer work (horizontal slice). Invoked
  by /gbm.tasks in full mode. Non-mutating: returns validation results in
  command response only.
classification: always
user-invocable: false
allowed-tools:
  - Read
  - Glob
  - Grep
---

## GoBuildMe Context

> **Role**: Vertical slicing enforcer for `/gbm.tasks` in full mode.
> Runs after task decomposition is generated. Validates that tasks are vertical
> slices (end-to-end value) not horizontal layers. `SLICING_NEEDS_REVISION`
> findings cause `/gbm.tasks` to revise and re-check.
> Analysis-only skill: does not create, update, or delete files.

**Classification**: `always` -- runs in every full-mode `/gbm.tasks` invocation.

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
| Grounding context | `<arch_dir>/grounding-context.md` |
| Architecture summary | `<arch_dir>/architecture-summary.md` |
| Component architecture | `<arch_dir>/component-architecture.md` |

**Feature dir resolution**: Use preflight-provided `FEATURE_DIR` when available. Otherwise read `Feature directory:` from session-state.md. If unresolved, emit:
`"Warning: FEATURE_DIR unresolved -- vertical slicing validation scope confidence is reduced."`
and continue (non-blocking).

---

## Skill: Vertical Slicing Validator

Purpose: ensure every task in the decomposition delivers end-to-end user-visible value as a vertical slice, preventing horizontal (layer-by-layer) decomposition that delays integration and hides defects.

### Prerequisite checks

1. If `$FEATURE_DIR/tasks.md` is missing, emit:
   `"Cannot validate slicing: tasks.md missing. Run /gbm.tasks to generate tasks first."`
   and return `SLICING_NEEDS_REVISION`.
2. If `$FEATURE_DIR/spec.md` is missing, emit:
   `"Cannot validate slicing: spec.md missing. Cannot verify user-visible outcomes without spec."`
   and return `SLICING_NEEDS_REVISION`.

### Core workflow

**Check 1: User-Visible Outcome**
- For each task in `tasks.md`, verify it has a stated user-visible outcome or end-to-end behavior change.
- A "user-visible outcome" means the task, when completed, produces something a user (or consumer of the system) can observe: a new endpoint responding, a UI element appearing, a CLI command working, a test passing against the full stack, etc.
- Flag tasks that lack a user-visible outcome: `"Task <id>: no user-visible outcome stated."`

**Check 2: No Setup-Only or Layer-Only Tasks**
- Identify tasks that are purely setup, infrastructure, or single-layer work without a corresponding integration task.
- Horizontal anti-patterns to flag:
  - "Set up database schema" without a corresponding API or UI task that uses it
  - "Create service layer" without a consuming endpoint or handler
  - "Add frontend component" without backend integration
  - "Write unit tests" as a standalone task (tests should accompany implementation)
  - "Refactor X" without a stated behavioral change
- Exception: genuine cross-cutting infrastructure tasks (e.g., CI pipeline, monitoring setup) are acceptable when explicitly marked as such in the plan and when they are prerequisites for multiple vertical slices.
- Flag: `"Task <id>: appears to be horizontal (layer-only). Reframe as vertical slice or mark as cross-cutting prerequisite with justification."`

**Check 3: Independent Deployability**
- Each task (or small group of explicitly linked tasks) should be independently deployable -- meaning it could be merged and released without requiring other incomplete tasks to function.
- Flag tasks that create dead code, unused interfaces, or orphaned components: `"Task <id>: not independently deployable -- creates <unused artifact> without consumer."`
- Flag tasks that would leave the system in a broken state if merged alone: `"Task <id>: would break <component> if merged without task <other_id>."`

**Check 4: Slice Completeness**
- Cross-reference tasks against spec.md acceptance criteria.
- Each AC should be fully satisfied by one or more vertical slices (not split across layers).
- Flag ACs that are partially covered by multiple horizontal tasks but not by any single vertical slice: `"AC <id>: covered horizontally across tasks <list> but no single slice delivers it end-to-end."`

### When to Use

- Always during `/gbm.tasks` in full mode after task decomposition is generated.
- When reviewing an existing `tasks.md` that may have horizontal decomposition.
- Before `/gbm.analyze` to catch slicing issues early.

### Anti-Rationalization Table

| Rationalization | Why it fails | Correct behavior |
|----------------|--------------|------------------|
| "We need the database layer first" | Database-first is the canonical horizontal anti-pattern; vertical slicing implements one thin slice through all layers | Reframe as: implement one complete feature path including its schema, service, and endpoint |
| "Tests should be a separate task" | Tests divorced from implementation lose coverage precision and delay feedback | Tests accompany each vertical slice; they are part of the task, not a separate task |
| "Setup tasks are unavoidable" | Most setup can be folded into the first vertical slice that needs it | Fold setup into the first consuming slice; only extract if genuinely cross-cutting with multiple consumers |
| "The tasks are too small to slice vertically" | Small scope does not exempt from vertical discipline; even a small task should deliver observable behavior | If a task is small enough that slicing is trivial, it should already be vertical |
| "Refactoring does not have a user-visible outcome" | Refactoring that does not change observable behavior should be folded into a behavioral task or deferred | Attach refactoring to the vertical slice that benefits from it, or justify as tech debt with explicit scope |
| "This is just how the team works" | Horizontal decomposition is a learned habit, not a necessity; vertical slicing reduces integration risk | Apply vertical slicing discipline regardless of team convention; flag and recommend reframing |

### Red Flags

1. **Tasks named by layer**: "Backend task", "Frontend task", "Database task" -- signals horizontal decomposition.
2. **No user-visible outcome on >50% of tasks**: The decomposition is likely horizontal.
3. **Setup/infrastructure tasks without consumers**: Dead code or orphaned components will result.
4. **AC coverage split across layers**: No single task delivers a complete AC end-to-end.
5. **Sequential layer dependencies**: Task ordering follows layers (DB -> service -> API -> UI) instead of features.
6. **Standalone test tasks**: Tests separated from implementation rather than co-delivered.
7. **"Refactor" tasks without behavioral change**: Refactoring should be attached to a vertical slice.
8. **Tasks that create interfaces without implementations (or vice versa)**: Half of a contract is not deployable.

### Verification / Exit Criteria

The skill output is complete when all of the following are present:

- [ ] Every task in `tasks.md` checked for user-visible outcome
- [ ] No setup-only or layer-only tasks remain unflagged (or justified as cross-cutting)
- [ ] Independent deployability assessed for each task
- [ ] AC coverage cross-referenced: each AC has at least one vertical slice
- [ ] All findings include task ID and specific remediation guidance
- [ ] Clear status returned: `SLICING_APPROVED` or `SLICING_NEEDS_REVISION` with finding list

### Output contract

Return in command response only:

- `VERTICAL_SLICING: APPROVED | NEEDS_REVISION`
- `Findings` (per-task findings with task ID, check name, and required fix)
- `Slice Map` (summary showing which tasks cover which ACs as vertical slices)
- `Horizontal Risk Summary` (count of flagged tasks by category: setup-only, layer-only, non-deployable)
- `Recommendation` (approve, revise specific tasks, or restructure decomposition)

### Discovery rules

- Never fabricate findings. Every claim must reference a specific task ID and its content from `tasks.md`.
- Mark uncertain classifications as `[INFERRED]` with rationale.
- Do not create, update, or delete files as part of this skill.
- Return in command response only. Do not create, update, or delete files.
