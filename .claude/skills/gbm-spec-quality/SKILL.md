---
name: gbm-spec-quality
description: >
  Scores spec readiness for GoBuildMe Spec-Driven Development using deterministic
  checks for acceptance criteria clarity, assumption completeness, and architecture
  linkage in spec.md. Invoked by /gbm.specify after spec.md is written and before
  architecture compliance validation. Runs in a checker loop (max 2 iterations).
  Analysis-only skill: emits tri-state status (PASS|CONCERNS|BLOCK) in command
  response; canonical persisted validation artifacts are produced by /gbm.validate.
user-invocable: false
allowed-tools:
  - Read
  - Glob
  - Grep
---

## GoBuildMe Context

> **Role**: Spec quality gate for `/gbm.specify`.
> Runs after `spec.md` is written. Output drives a convergence loop (max 2 iterations).
> `BLOCK` findings cause `/gbm.specify` to revise `spec.md` and re-check.
> Analysis-only skill: `/gbm.validate` persists canonical spec quality artifacts.

**Path resolution (workspace-aware):**
- Use preflight-resolved variables when available: `GBM_ROOT`, `ARCHITECTURE_DIRS`, `CONSTITUTION_PATH`, `FEATURE_DIR`.
- Architecture search order is module-level then root-level via `ARCHITECTURE_DIRS`.
- Fall back to nearest `.gobuildme/` only when preflight variables are unavailable.

Load before executing (skip silently if not found):

| Resource | Path |
|----------|------|
| Session state | `$GBM_ROOT/.gobuildme/session-state.md` |
| Constitution | `$CONSTITUTION_PATH` |
| Architecture meta | `<arch_dir>/.architecture-meta.yaml` for each `<arch_dir>` in `ARCHITECTURE_DIRS` |
| System analysis | `<arch_dir>/system-analysis.md` |
| Technology stack | `<arch_dir>/technology-stack.md` |
| Security architecture | `<arch_dir>/security-architecture.md` |
| Component architecture | `<arch_dir>/component-architecture.md` for each `<arch_dir>` in `ARCHITECTURE_DIRS` |
| Integration landscape | `<arch_dir>/integration-landscape.md` |
| Data architecture | `<arch_dir>/data-architecture.md` |
| Flow diagrams | `<arch_dir>/flow-diagrams.md` |
| Dependency graph | `<arch_dir>/dependency-graph.md` |
| Module architecture (monorepo) | `<arch_dir>/module-architecture/*.md` |
| Architecture summary | `<arch_dir>/architecture-summary.md` |
| Grounding context | `<arch_dir>/grounding-context.md` |
| Lessons learned | `<arch_dir>/lessons-learned.md` |
| Feature request | `$FEATURE_DIR/request.md` |
| Feature spec | `$FEATURE_DIR/spec.md` |
| Assumptions | `$FEATURE_DIR/assumptions.md` |
| Clarifications | `$FEATURE_DIR/clarifications.md` |
| Pattern matches | `$FEATURE_DIR/patterns.md` |
| Locked decisions | `$FEATURE_DIR/decisions.md` |
| Feature architecture context | `$FEATURE_DIR/docs/technical/architecture/feature-context.md` |

**Feature dir resolution**: Use preflight-provided `FEATURE_DIR` when available. Otherwise read `Feature directory:` from session-state.md. If unresolved, emit:
`"⚠️ FEATURE_DIR unresolved — spec quality scope confidence is reduced."`
and continue (non-blocking).

---

## Skill: Spec Quality Score

Purpose: gate entry to planning. A spec that fails quality checks will produce a weak plan and ambiguous implementation.

### Prerequisite checks

1. If `$FEATURE_DIR/spec.md` is missing, emit:
   `"❌ spec.md missing. Run /gbm.specify to generate a spec before quality scoring."`
   and return `BLOCK`.

### Scoring dimensions

**1. Acceptance Criteria clarity** (0–100)
- Each AC is testable (Given/When/Then or equivalent)
- No vague language ("should work", "handle errors gracefully")
- Each AC maps to a specific observable behavior
- When citing an AC count, count every AC heading in `spec.md` matching the current full-spec convention (for example `#### AC-...`, `#### AC-E...`, `#### AC-B...`, `#### AC-S...`). Do not guess or report a rounded count.

**2. Assumption completeness** (0–100)
- All assumptions are listed (not just implicit) — cross-check against `assumptions.md` if present
- HIGH-risk assumptions have explicit resolution or sign-off note in `assumptions.md` or `clarifications.md`
- No unresolved blockers remaining from clarification session

**3. Architecture linkage** (0–100)
- Spec references the relevant architectural boundaries or components (verified against `component-architecture.md` and `integration-landscape.md` when present)
- No unexplained dependencies on undocumented services or patterns
- Consistent with constitution constraints and `grounding-context.md` established patterns

**4. Scope clarity** (0–100)
- In-scope and out-of-scope are explicit
- No scope creep indicators (unrelated user stories mixed in)

### Gate thresholds

| Score | Action |
|-------|--------|
| ≥ 80 all dimensions | `PASS` |
| 60–79 any dimension | `CONCERNS` — flag weaknesses, continue with caution |
| < 60 any dimension | `BLOCK` — list specific failing checks |

### Output

Return in command response only:
- `SPEC_QUALITY: PASS | CONCERNS | BLOCK`
- Per-dimension scores: `ac_clarity`, `assumptions`, `architecture`, `scope`
- `blocking_items` (for BLOCK)
- `advisory_items` (for CONCERNS)
- Evidence pointers (`file:line`) for each blocking/advisory finding

## When to Use

**Positive triggers** — run this skill when:
- `spec.md` has been written or revised as part of `/gbm.specify`.
- The spec is entering the convergence loop for quality validation.
- A spec has been revised after `/gbm.clarify` and needs re-scoring.
- The user explicitly asks to validate or score spec quality.

**Negative exclusions** — do NOT run this skill when:
- No `spec.md` exists yet (the feature is still in request phase).
- The change is to `plan.md` or `tasks.md` only (use `gbm-plan-review` instead).
- The spec is being archived as part of post-merge spec semantics (read-only lifecycle).
- Only non-spec artifacts changed (scope.json, patterns.md, decisions.md).

## Anti-Rationalization Table

| Excuse | Factual rebuttal |
|--------|-----------------|
| "Spec is detailed enough to code from." | If you find ambiguities during implementation, the spec was incomplete. The quality gate exists to catch gaps before they become expensive plan/code rework. |
| "We will clarify during implementation." | Clarification during implementation means the spec failed its purpose. Ambiguity discovered at code time costs 5-10x more than resolving it at spec time. |
| "The ACs are obvious from the request." | Obvious ACs still need to be explicit, testable, and observable. Implicit acceptance criteria are the primary source of "it works but not what I wanted." |
| "AI-generated specs are comprehensive enough." | AI-generated specs are prone to AI slop: vague ACs ("handle errors gracefully"), generic NFRs ("system should be performant"), and aspirational but immeasurable language ("highly available"). Each AC must be Given/When/Then testable. |
| "Too many ACs slow us down." | Missing ACs cause implementation rework, which slows you down far more. Quality gating prevents the false economy of skipping spec rigor. |

## Red Flags

Observable signs this skill is being bypassed or undermined:

1. **All dimensions score 80+ on first pass** — a perfect first-pass score on a non-trivial spec is unusual; it may indicate scoring inflation rather than genuine quality.
2. **CONCERNS findings have no evidence pointers** — advisory items without `file:line` references cannot be verified and may be fabricated.
3. **AC count is round or estimated** — the skill requires counting every AC heading matching the convention; a rounded number ("about 10 ACs") indicates the count was not performed.
4. **Architecture linkage scored without loading architecture docs** — if component-architecture.md and integration-landscape.md were not loaded, the architecture dimension cannot be accurately scored.
5. **Scope clarity dimension passes despite missing in-scope/out-of-scope sections** — explicit scope boundaries are required; passing without them is a false positive.
6. **Assumption completeness scored without checking assumptions.md** — the cross-check against assumptions.md is required when the file exists.

## Verification / Exit Criteria

The spec quality scoring is complete when ALL of the following are true:

- [ ] All 4 scoring dimensions have been evaluated with numeric scores (0-100).
- [ ] Every blocking item includes `file:line` evidence.
- [ ] AC count was determined by counting actual headings, not estimated.
- [ ] Architecture linkage was checked against available architecture docs (or reduced-confidence noted).
- [ ] Assumptions were cross-checked against `assumptions.md` and `clarifications.md` when present.
- [ ] Output includes the tri-state status (`SPEC_QUALITY: PASS | CONCERNS | BLOCK`).
- [ ] Gate thresholds were applied correctly (>=80 PASS, 60-79 CONCERNS, <60 BLOCK).
- [ ] No vague or aspirational language remains unflagged in acceptance criteria.

Do not create, update, or delete files as part of this skill.

Canonical persistence is handled by `/gbm.validate`, which writes:
- `$FEATURE_DIR/validation/spec-quality.json`
- `$FEATURE_DIR/validation/spec-quality.md`
