---
description: "Deterministic tri-state pre-plan quality gate. Validates spec quality, assumption completeness, AC clarity, and architecture linkage. Outputs pass|concerns|block with machine-readable JSON."
artifacts:
  - path: "$FEATURE_DIR/validation/spec-quality.json"
    description: "Machine-readable tri-state validation output (pass|concerns|block) with per-check results and severity"
  - path: "$FEATURE_DIR/validation/spec-quality.md"
    description: "Human-readable validation report summarizing checks, findings, and next action"
scripts:
  sh: scripts/bash/validate-spec-quality.sh --json "{ARGS}"
  ps: scripts/powershell/validate-spec-quality.ps1 -Json "{ARGS}"
---
## Output Style Requirements (MANDATORY)

- Always print tri-state verdict first: `PASS` / `CONCERNS` / `BLOCK`
- Per-check table: id | result | severity | message
- JSON output to `$FEATURE_DIR/validation/spec-quality.json`
- See `$GBM_ROOT/.gobuildme/templates/_concise-style.md` for full style guide

User input (optional — scope override or explicit check flags):

$ARGUMENTS

---

## Context Load Summary (print before steps)

Before running any steps, print:

```
Context Loaded:
  strategy  : selective_load
  loaded    : constitution, request.md, spec.md, assumptions.md (if available), architecture (if available)
  omitted   : plan, tasks (not yet created)
```

---

## Step 1: Run prerequisites

Run `{SCRIPT}`. Parse workspace-aware paths from the JSON output:
- `WORKSPACE_ROOT`, `GBM_ROOT`, `FEATURE_DIR`, `CONSTITUTION_PATH`, `ARCHITECTURE_DIRS`

Initialize: `errors = 0`, `warnings = 0`, `infos = 0`, `checks = []`.

---

## Step 2: Load artifacts for validation

Load each artifact (skip missing — note missing as `INFO` finding):
1. `$FEATURE_DIR/request.md`
2. `$FEATURE_DIR/spec.md`
3. `$FEATURE_DIR/assumptions.md` (if available)
4. Architecture docs from `$ARCHITECTURE_DIRS`
5. `$CONSTITUTION_PATH`

---

## Step 3: Run validation checks

Run all checks. Each check produces: `id`, `result` (pass/warn/fail), `severity` (INFO/WARNING/ERROR), `message`, `evidence` (list of path:line).

| Check ID | What is validated | Fail condition | Severity |
|---|---|---|---|
| `ac_clarity` | Acceptance criteria are Given/When/Then or equivalent testable format | AC missing or non-testable | ERROR |
| `assumptions_completeness` | assumptions.md exists with no unresolved HIGH-risk items | Missing file or blocking items | ERROR |
| `architecture_linkage` | Spec references at least one architecture component or file | No architecture reference | WARNING |
| `pattern_evidence` | patterns.md exists with at least one HIGH/MEDIUM confidence pattern match | Existing codebase (source files detected outside `.gobuildme/`) with no patterns.md or zero HIGH/MEDIUM matches | ERROR |
| `scope_boundaries` | Spec explicitly states what is out of scope | No out-of-scope section | WARNING |
| `constitution_alignment` | No spec AC or approach contradicts constitution constraints | Constitution conflict detected | ERROR |
| `request_coverage` | All success criteria in request.md appear in spec ACs | Uncovered success criteria | WARNING |

---

## Step 4: Compute verdict

```
BLOCK   — any check with result=fail and severity=ERROR
CONCERNS — any check with result=warn and severity=WARNING (and no ERRORs)
PASS    — all checks pass
```

Count: `errors = count(fail+ERROR)`, `warnings = count(warn+WARNING)`, `infos = count(INFO)`.

---

## Step 5: Write artifacts

### $FEATURE_DIR/validation/spec-quality.json

```json
{
  "status": "pass|concerns|block",
  "checks": [
    {
      "id": "ac_clarity",
      "result": "pass|warn|fail",
      "severity": "INFO|WARNING|ERROR",
      "message": "string",
      "evidence": ["path:line"]
    }
  ],
  "summary": {
    "errors": 0,
    "warnings": 0,
    "infos": 0
  },
  "next_action": "string"
}
```

### $FEATURE_DIR/validation/spec-quality.md

Concise human-readable version of the report (max 30 lines).

---

## Step 6: Print verdict and next action

### On PASS:

```
Spec Quality Gate: PASS
  Checks: <N> passed, 0 errors, 0 warnings
  → Ready for /gbm.plan
```

### On CONCERNS:

```
Spec Quality Gate: CONCERNS
  Checks: <N> passed, <W> warnings, 0 errors
  Warnings (non-blocking):
    [architecture_linkage] No architecture reference in spec — link to at least one component
    [scope_boundaries]     No out-of-scope section — add explicit scope boundary to spec
  → Proceeding to /gbm.plan is allowed but resolve warnings before implementation.
```

### On BLOCK:

```
Spec Quality Gate: BLOCK
  Checks: <E> errors found — /gbm.plan is blocked until resolved.
  Errors:
    [ac_clarity]              ACs at spec.md:45 are not testable (missing Given/When/Then)
    [assumptions_completeness] 2 unresolved HIGH-risk items in assumptions.md
    [pattern_evidence]        Existing codebase but no patterns.md — run /gbm.patterns first
  Remediation:
    1. Fix ACs in spec.md to use Given/When/Then format
    2. Resolve HIGH-risk assumptions — run /gbm.assumptions with corrections
    3. Run /gbm.patterns to document reuse candidates before planning
  Re-run /gbm.validate after fixes.
```

**BLOCK status prevents progression to `/gbm.plan`.**

---

## Not ready?

- AC clarity fails → fix spec.md ACs to use Given/When/Then or equivalent testable format
- Assumptions incomplete → run `/gbm.assumptions` and resolve HIGH-risk items
- Architecture linkage warning → run `/gbm.architecture` or reference components explicitly in spec
- Pattern evidence missing (existing codebase) → run `/gbm.patterns` first, then re-run `/gbm.validate` — this is a BLOCK for existing codebases

---

## Validation Surfaces

`/gbm.validate` is a **multi-artifact pre-plan quality gate** — it checks AC clarity, assumptions, architecture linkage, pattern evidence, scope boundaries, constitution alignment, and request coverage (Steps 2-3 above). It persists results to `$FEATURE_DIR/validation/spec-quality.json`.

In addition, workflow templates run `validate-early-artifacts.sh` at each phase for deterministic structural checks (placeholders, required sections, orphan requirements). These are complementary surfaces:

| Surface | What It Checks | When | Type |
|---|---|---|---|
| `/gbm.validate` | AC clarity, assumptions, architecture linkage, patterns, constitution alignment, request coverage | Before `/gbm.plan` | AI-driven + structural |
| `validate-early-artifacts.sh --phase request` | Request structure, prospective spec frontmatter, references capture | After `/gbm.request` | Deterministic |
| `validate-early-artifacts.sh --phase specify` | Placeholders, required sections (generic + persona), AC testability | After `/gbm.specify` | Deterministic |
| `validate-early-artifacts.sh --phase plan` | Placeholders, code blocks, clarification staleness, **policy compliance** (`gobuildme policies validate --stage plan`) | After `/gbm.plan` | Deterministic |
| `validate-early-artifacts.sh --phase tasks` | Orphan requirements (AC-ID coverage) | After `/gbm.tasks` | Deterministic |
| `ready-to-push.sh` | **Policy compliance** (`gobuildme policies validate --json`) | At push time | Deterministic |

**Harness CLI** (current contract):
```bash
gobuildme harness spec-validate <feature> --json [--phase <phase>]
```
Supports: `feature` (required), `--json` (optional), `--phase` (optional).

> **Future work**: Unify into a single `/gbm.validate` entry point that aggregates all validation surfaces with bulk and CI support.
