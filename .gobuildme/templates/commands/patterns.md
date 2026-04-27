---
description: "Discover and catalog existing codebase patterns before planning. Surfaces closest implementations, naming conventions, and reuse opportunities with file-level evidence."
artifacts:
  - path: "$FEATURE_DIR/patterns.md"
    description: "Pattern discovery report: closest implementations, naming conventions, and reuse opportunities with file-level evidence"
scripts:
  sh: scripts/bash/setup-plan.sh --json "{ARGS}"
  ps: scripts/powershell/setup-plan.ps1 -Json "{ARGS}"
---
## Output Style Requirements (MANDATORY)

- Pattern table: pattern | file:line | confidence | relevance — max 20 rows
- One line per pattern, no prose descriptions of why patterns matter
- Missing evidence → state "No match found" explicitly, do not omit
- See `$GBM_ROOT/.gobuildme/templates/_concise-style.md` for full style guide

User input (scope hint, optional):

$ARGUMENTS

---

## Context Load Summary (print before steps)

Before running any steps, print:

```
Context Loaded:
  strategy  : selective_load
  loaded    : constitution, architecture (if available), request.md
  omitted   : spec, plan, tasks (not yet created)
```

---

## Step 1: Run prerequisites

Run `{SCRIPT}`. Parse workspace-aware paths from the JSON output:
- `WORKSPACE_ROOT`, `GBM_ROOT`, `FEATURE_DIR`, `CONSTITUTION_PATH`, `ARCHITECTURE_DIRS`, `SKILLS_DIR`

If prerequisites fail, print a one-line error and stop.

---

## Step 2: Load context

Load in this order (skip missing files — never block on missing context):
1. `$CONSTITUTION_PATH` — constraints and naming rules
2. Architecture docs from `$ARCHITECTURE_DIRS` — existing component map
3. `$FEATURE_DIR/request.md` — feature scope for relevance filtering

---

## Step 2.5: Run gbm-pattern-discovery skill (analysis-only)

- Load `gbm-pattern-discovery` from either:
  - `$SKILLS_DIR/gbm-pattern-discovery/SKILL.md`
  - `skills/gbm-pattern-discovery/SKILL.md`
- Run it against loaded context as the primary analysis engine for pattern evidence.
- This skill is analysis-only; it MUST NOT create, update, or delete files.
- This command (`/gbm.patterns`) owns persistence to `$FEATURE_DIR/patterns.md` and `Evidence Quality Verdict`.
- **If both skill paths are missing**:
  - **full mode**: stop and display `❌ gbm-pattern-discovery skill is required in full mode. Install/create $SKILLS_DIR/gbm-pattern-discovery/SKILL.md (or skills/gbm-pattern-discovery/SKILL.md) and re-run /gbm.patterns.`
  - **lite mode**: stop and display `❌ gbm-pattern-discovery skill is required in strict lite. Install/create $SKILLS_DIR/gbm-pattern-discovery/SKILL.md (or skills/gbm-pattern-discovery/SKILL.md) and re-run /gbm.patterns.`
  - **quickfix mode**: skip silently.

---

## Step 3: Discover patterns

Scan the codebase for patterns relevant to the feature scope from `request.md`. For each pattern category, produce file-level evidence (path:line):

| Category | What to find |
|---|---|
| Closest implementations | Functions, classes, modules that do similar work |
| Naming conventions | Variable, function, class, file naming patterns in the relevant area |
| Structural patterns | Directory layout, module organization, layering conventions |
| Error-handling patterns | How errors are propagated and surfaced in nearby code |
| Test patterns | Test file structure, fixture conventions, assertion style |

Confidence levels: `HIGH` (exact match), `MEDIUM` (partial/adjacent), `LOW` (adjacent domain only).

---

## Step 4: Write $FEATURE_DIR/patterns.md

Write the discovery results using this structure:

```markdown
# Pattern Discovery Report

Feature: <feature name>
Scanned: <timestamp>
Strategy: selective_load

## Closest Existing Implementations

| Pattern | File:Line | Confidence | Relevance |
|---|---|---|---|
| <pattern> | <file>:<line> | HIGH/MEDIUM/LOW | <one line> |

## Naming Conventions

| Convention | Example | File:Line |
|---|---|---|
| <naming pattern> | <example> | <file>:<line> |

## Structural Patterns

| Pattern | Location | Notes |
|---|---|---|

## Error-Handling Patterns

| Pattern | File:Line | Notes |
|---|---|---|

## Test Patterns

| Pattern | File:Line | Notes |
|---|---|---|

## Reuse Opportunities

- [ ] <specific function/class> at <file:line> — can be reused or extended for this feature
- [ ] <specific utility> at <file:line> — handles <aspect> already

## Gaps / No Match Found

List pattern categories where no match exists in the codebase. Do not omit — "No match found" is useful signal.
```

---

## Step 5: Compute Evidence Quality Verdict

After writing patterns.md, evaluate evidence quality and produce a machine-readable verdict:

**Evidence quality rules** (apply in order; first matching rule wins):

| Verdict | Condition |
|---|---|
| `FAIL` | `patterns.md` is absent OR all 5 categories returned "No match found" |
| `CONCERNS` | ≥3 of 5 categories returned "No match found" OR all Closest Implementations are LOW confidence |
| `CONCERNS` | ≥2 HIGH-priority reuse opportunities exist but are all unresolved |
| `PASS` | ≤2 categories with "No match found" AND at least one HIGH or MEDIUM closest implementation |

Append this verdict block to `$FEATURE_DIR/patterns.md` (required for downstream gate checks):

```markdown
## Evidence Quality Verdict

verdict: PASS | CONCERNS | FAIL
categories_with_no_match: <N>
closest_impl_min_confidence: HIGH | MEDIUM | LOW | NONE
reuse_opportunities: <N>
assessed_at: <ISO timestamp>

<!-- verdict: PASS — proceed to /gbm.specify -->
<!-- verdict: CONCERNS — review gaps before /gbm.specify; run /gbm.architecture if evidence is thin -->
<!-- verdict: FAIL — do not proceed to /gbm.specify; run /gbm.architecture first -->
```

---

## Step 6: Print summary

Print a concise summary (max 12 lines):

```
Pattern Discovery: DONE  [PASS | CONCERNS | FAIL]
  Closest impl    : <N> found — see patterns.md
  Reuse candidates: <N> items
  Naming conflicts: <N or "none">
  Coverage gaps   : <N or "none">
  Verdict         : PASS | CONCERNS | FAIL

Artifact: $FEATURE_DIR/patterns.md

Next steps:
  PASS     → /gbm.specify      — use patterns as implementation constraints
  PASS     → /gbm.assumptions  — surface and validate assumptions before planning
  CONCERNS → /gbm.architecture (if evidence thin) then re-run /gbm.patterns
  FAIL     → /gbm.architecture first — evidence insufficient for safe specification
```

---

## Not ready?

- Pattern evidence is weak (verdict=FAIL) → run `/gbm.architecture` first, then re-run `/gbm.patterns`
- Pattern evidence is thin (verdict=CONCERNS) → review gaps above, optionally run `/gbm.architecture` for additional context
- Request scope is unclear → complete `/gbm.request` before running this command
- Re-run `/gbm.patterns` with a refined scope hint: `/gbm.patterns <scope hint>`

> **Downstream gate**: `/gbm.specify` and `/gbm.plan` check `patterns.md → Evidence Quality Verdict`. A `FAIL` verdict blocks progression and requires re-running `/gbm.patterns` until PASS or CONCERNS is achieved.
