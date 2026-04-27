---
description: "Lightweight exploration-to-SDD handoff. Captures codebase findings, surfaces the right entry point, and creates one seed artifact (request or spec) without forcing full upfront ceremony."
artifacts:
  - path: "$FEATURE_DIR/request.md"
    description: "Request seed (if no request exists yet)"
  - path: "$FEATURE_DIR/spec.md"
    description: "Spec seed (if request exists but spec does not)"
scripts:
  sh: scripts/bash/setup-plan.sh --json "{ARGS}"
  ps: scripts/powershell/setup-plan.ps1 -Json "{ARGS}"
---
## Output Style Requirements (MANDATORY)

- Discovery summary: 5–10 bullet findings, each with file:line evidence
- Artifact state table: compact, one row per artifact, ready|blocked|done
- Create at most ONE new artifact per invocation
- See `$GBM_ROOT/.gobuildme/templates/_concise-style.md` for full style guide

User input (exploration topic or question — required):

$ARGUMENTS

---

## Context Load Summary (print before steps)

Before running any steps, print:

```
Context Loaded:
  strategy  : index_guided_load
  loaded    : constitution (if available), architecture index (if available)
  omitted   : spec, plan, tasks (not yet created)
```

---

## Step 1: Run prerequisites

Run `{SCRIPT}`. Parse from JSON output:
- `WORKSPACE_ROOT`, `GBM_ROOT`, `FEATURE_DIR`, `CONSTITUTION_PATH`, `ARCHITECTURE_DIRS`

Missing prerequisites are acceptable for discover — warn and continue.

---

## Step 2: Load minimal context

Load in this order (skip missing — never block):
1. `$CONSTITUTION_PATH` — project constraints and naming rules
2. Architecture index from `$ARCHITECTURE_DIRS` — component map (load index only, not full docs)
3. `$FEATURE_DIR/request.md` — if it exists (determines which artifact to create next)

---

## Step 3: Explore and surface findings

Based on `$ARGUMENTS`, explore the codebase using targeted searches. Surface:

| Finding | File:Line | Relevance |
|---------|-----------|-----------|
| Relevant existing code | `path:line` | Why it matters for the topic |
| Naming / structural patterns | `path:line` | Conventions to follow |
| Potential risk areas | `path:line` | Dependencies, complexity, integration points |
| Unknowns / gaps | — | What is unclear or missing |

Keep findings to 5–10 items. Focus on what is **directly relevant** to `$ARGUMENTS`.

---

## Step 4: Determine artifact state

Check which artifacts exist in `$FEATURE_DIR/`:

| Artifact | Status | Blocked By |
|----------|--------|------------|
| request.md | ready \| blocked \| done | — |
| spec.md | ready \| blocked \| done | request.md |
| plan.md | ready \| blocked \| done | spec.md |
| tasks.md | ready \| blocked \| done | plan.md |

Rules:
- `done` — file exists and has substantive content
- `ready` — all prerequisites are `done`
- `blocked` — one or more prerequisites are not `done`

---

## Step 5: Create the next unblocked artifact (one per invocation)

Based on the artifact state table:

**If `request.md` is ready (no request exists yet)**:
Create a seed `$FEATURE_DIR/request.md` from the exploration findings:
- Goal: 1–3 sentences summarizing what to build and why (from `$ARGUMENTS`)
- Scope: bullet list of what is in/out of scope based on findings
- Open questions: list items that need clarification before specifying
- Mark clearly: `<!-- discover-seed: requires /gbm.request to complete -->`

**If `request.md` is done but `spec.md` is ready**:
Create a seed `$FEATURE_DIR/spec.md` from request + findings:
- Summary: restate request goal
- Acceptance criteria: draft 2–4 Given/When/Then ACs based on findings
- Known constraints: findings that constrain the implementation
- Mark clearly: `<!-- discover-seed: requires /gbm.specify to complete -->`

**If both are done (or blocked for other reasons)**:
Do NOT create a new artifact. Print the artifact state table and recommend:
- The exact next `/gbm.*` command to run
- What is blocking progression (if anything)

---

## Step 6: Print next-action recommendation

Always end with a deterministic next-action block (human-readable summary + machine-readable JSON):

```
Discovery complete.

Findings: <N> items surfaced
Artifact created: <filename | none>

Next Action:
  <BLOCKED: reason> | <READY: /gbm.<command> — what it will do>

Discovery workflow (if starting fresh):
  /gbm.discover → /gbm.request → /gbm.patterns → /gbm.specify
  → /gbm.assumptions → /gbm.validate → /gbm.plan
```

Then emit the **continue-state JSON contract** (canonical v1 output contract #4):

```json
{
  "feature": "<feature-slug from $FEATURE_DIR or $ARGUMENTS>",
  "artifact_state": [
    {"artifact": "request",        "status": "done|ready|blocked", "blocked_by": []},
    {"artifact": "spec",           "status": "done|ready|blocked", "blocked_by": ["request"]},
    {"artifact": "clarifications", "status": "done|ready|blocked", "blocked_by": ["spec"]},
    {"artifact": "plan",           "status": "done|ready|blocked", "blocked_by": ["spec"]},
    {"artifact": "tasks",          "status": "done|ready|blocked", "blocked_by": ["plan"]}
  ],
  "next_best_action": "/gbm.<command> — <one-line description of what it will do>"
}
```

Rules:
- `"done"` — file exists in `$FEATURE_DIR/` with substantive content
- `"ready"` — all prerequisites are `"done"`; this artifact can be created next
- `"blocked"` — one or more `blocked_by` artifacts are not `"done"`
- `next_best_action` — exactly one command; matches the human-readable Next Action above

Do not suggest running multiple commands at once. One next action only.
