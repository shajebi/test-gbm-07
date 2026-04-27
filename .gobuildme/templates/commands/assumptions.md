---
description: "Surface, validate, and correct AI assumptions before planning. Groups assumptions by category, labels confidence, and blocks progression on unresolved HIGH-risk items."
artifacts:
  - path: "$FEATURE_DIR/assumptions.md"
    description: "Surfaced assumptions grouped by category with confidence labels and user-correction tracking"
scripts:
  sh: scripts/bash/setup-plan.sh --json "{ARGS}"
  ps: scripts/powershell/setup-plan.ps1 -Json "{ARGS}"
---
## Output Style Requirements (MANDATORY)

- Group assumptions into exactly 5 categories (see Step 3)
- Each assumption: one line with confidence label and risk rating
- User corrections must be captured inline before plan block is lifted
- See `$GBM_ROOT/.gobuildme/templates/_concise-style.md` for full style guide

User input (corrections, constraints, or scope override — optional):

$ARGUMENTS

---

## Context Load Summary (print before steps)

Before running any steps, print:

```
Context Loaded:
  strategy  : selective_load
  loaded    : constitution, request.md, spec.md (if available), patterns.md (if available)
  omitted   : plan, tasks (not yet created)
```

---

## Step 1: Run prerequisites

Run `{SCRIPT}`. Parse workspace-aware paths from the JSON output:
- `WORKSPACE_ROOT`, `GBM_ROOT`, `FEATURE_DIR`, `CONSTITUTION_PATH`, `ARCHITECTURE_DIRS`

If prerequisites fail, print a one-line error and stop.

---

## Step 2: Load context

Load in this order (skip missing — never block):
1. `$CONSTITUTION_PATH` — project constraints
2. `$FEATURE_DIR/request.md` — feature scope and success criteria
3. `$FEATURE_DIR/spec.md` — acceptance criteria (if available)
4. `$FEATURE_DIR/patterns.md` — discovered patterns (if available)

---

## Step 3: Surface assumptions by category

Analyze the loaded context and identify implicit assumptions in five categories:

**1. Technical Approach** — How the feature will be built (language, library, pattern choice)
**2. Implementation Order** — Which parts are built first, dependencies within the feature
**3. Scope Boundaries** — What is explicitly excluded, edge cases not in scope
**4. Risk Areas** — Third-party dependencies, performance constraints, integration points
**5. Dependencies** — External systems, APIs, data sources, team handoffs required

For each assumption, assign:
- **Confidence**: `fairly_confident` | `assuming` | `unclear`
- **Risk**: `HIGH` | `MEDIUM` | `LOW`

HIGH-risk assumptions with `assuming` or `unclear` confidence MUST be resolved before plan proceeds.

---

## Step 4: Materialize assumptions without reopening questions

Do **not** present a new user questionnaire here. The normal feature-owned question window closes during request intake.

Instead:
- mark each surfaced assumption as `Confirmed`, `Agent assumption`, or `Blocked`
- resolve HIGH-risk items from evidence and targeted research whenever possible
- leave only true human-action blockers unresolved
- capture any remaining blocker with a concrete remediation note rather than a new feature question

---

## Step 5: Write $FEATURE_DIR/assumptions.md

```markdown
# Assumptions

Feature: <feature name>
Phase: request|specify|plan
Surfaced: <timestamp>

## Technical Approach

| Assumption | Confidence | Risk | Status |
|---|---|---|---|
| <assumption> | fairly_confident | MEDIUM | Confirmed |
| <assumption> | assuming | HIGH | **Corrected: <correction>** |

## Implementation Order

...

## Scope Boundaries

...

## Risk Areas

...

## Dependencies

...

## Blocking Items

List all unresolved HIGH-risk items (if any):
- [ ] <item> — must be resolved before /gbm.plan

## Corrections Log

| From | To | Owner |
|---|---|---|
| <original assumption> | <correction> | user |
```

---

## Step 6: Gate check

After assumption outcomes are recorded:

- If **zero unresolved HIGH-risk items** → print:
  ```
  Assumptions: READY TO PLAN
  All HIGH-risk assumptions resolved without reopening request-stage questions.
  → /gbm.plan
  ```

- If **unresolved HIGH-risk items remain** → print:
  ```
  Assumptions: BLOCKED
  <N> HIGH-risk assumptions require resolution:
    - <item 1>
    - <item 2>
  Resolve these before running /gbm.plan.
  Re-run /gbm.assumptions with additional evidence or unblock the stated human-action requirement.
  ```
  Do NOT proceed to plan.

---

## Continuation Routing

Read `.gobuildme/config.yaml` and inspect `harness.execution_mode` before ending.

**Autonomous mode**:
- If the gate result is `Assumptions: READY TO PLAN`, load `/gbm.plan` from the generated command pack or `.gobuildme/templates/commands/plan.md` and execute it immediately in this same turn.
- Do **not** ask `Want me to continue?`, `continue or review first?`, or equivalent human-mode confirmation when the assumptions gate is ready.
- If the gate result is `Assumptions: BLOCKED`, stop with only the concrete blocker list and remediation path.

**Human-in-the-loop mode**:
- Print the gate result and next command. Running `/gbm.plan` counts as acceptance of the assumptions record.

---

## Not ready?

- Unresolved HIGH-risk assumptions → provide corrections and re-run `/gbm.assumptions`
- Request/spec unclear → run `/gbm.specify` first to sharpen acceptance criteria
- New assumptions discovered during planning → re-run `/gbm.assumptions` with updated scope
