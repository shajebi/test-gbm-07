---
name: gbm-assumption-extractor
description: >
  Surfaces and classifies implicit assumptions from GoBuildMe feature artifacts
  as HIGH, MEDIUM, or LOW risk. Invoked by /gbm.specify before the requirements
  interview to seed Category A elicitation with unstated dependencies and
  knowledge gaps. Also user-invocable as a standalone read-only analysis step.
  Use /gbm.assumptions to persist assumptions.md and run the pre-plan gate.
user-invocable: true
allowed-tools:
  - Read
  - Glob
  - Grep
---

## GoBuildMe Context

> **Role**: Read-only pre-specification assumption surface for `/gbm.specify`.
> Runs before the requirements interview. Output seeds Category A elicitation items.
> `/gbm.assumptions` is the command responsible for writing `assumptions.md` and enforcing pre-plan readiness.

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
| Integration landscape | `<arch_dir>/integration-landscape.md` |
| Data architecture | `<arch_dir>/data-architecture.md` |
| Architecture summary | `<arch_dir>/architecture-summary.md` |
| Grounding context | `<arch_dir>/grounding-context.md` |
| Lessons learned | `<arch_dir>/lessons-learned.md` |
| Feature request | `$FEATURE_DIR/request.md` |
| Feature spec | `$FEATURE_DIR/spec.md` |
| Clarifications | `$FEATURE_DIR/clarifications.md` |
| Existing assumptions | `$FEATURE_DIR/assumptions.md` |
| Pattern matches | `$FEATURE_DIR/patterns.md` |
| Locked decisions | `$FEATURE_DIR/decisions.md` |
| Feature architecture context | `$FEATURE_DIR/docs/technical/architecture/feature-context.md` |

**Feature dir resolution**: Read `Feature directory:` from session-state.md, or derive from `git branch --show-current`.

---

## Skill: Assumption Extractor

Purpose: surface implicit assumptions before they become blocking surprises in specification and planning.

### Prerequisite checks

1. If `$FEATURE_DIR/request.md` is missing, emit:
   `"❌ request.md missing. Run /gbm.request before /gbm.specify assumption extraction."`
   and stop.
2. If architecture docs are absent for an existing codebase, emit:
   `"⚠️ Architecture context missing or partial. Assumption extraction confidence is reduced; run /gbm.architecture for stronger evidence."`
   and continue (non-blocking).

### Extraction process

**1. Scan all feature artifacts**
- Read `request.md`, `spec.md`, and `clarifications.md` (if present).
- Cross-reference against constitution, architecture docs, and grounding context to spot unstated dependencies.
- Identify every statement that assumes something not explicitly verified.

**2. Canonical assumption categories** (align with `/gbm.assumptions`)

| Category | Examples |
|----------|---------|
| Technical Approach | Framework/runtime capabilities, language constraints, implementation pattern fit |
| Implementation Order | Dependency sequencing, migration order, rollout ordering constraints |
| Scope Boundaries | Out-of-scope assumptions, edge-case exclusions, compatibility assumptions |
| Risk Areas | External APIs, performance assumptions, security constraints, failure handling |
| Dependencies | Upstream/downstream services, contracts, data sources, handoffs |

**3. Classification**

For each assumption assign:
- `confidence`: `fairly_confident` | `assuming` | `unclear`
- `risk`: `HIGH` | `MEDIUM` | `LOW`

Risk guide:
- `HIGH`: likely invalidates approach or blocks planning if wrong
- `MEDIUM`: likely causes meaningful rework if wrong
- `LOW`: limited impact if wrong

**4. Contradiction and gap detection**

- Flag contradictions across `request.md`, `spec.md`, `decisions.md`, and architecture docs.
- Mark claims as `[INFERRED]` when implied but not explicit.
- Prefer unresolved/high-impact items as interview seeds.

**5. Handoff focus for `/gbm.specify`**

- Prioritize Category A interview seeds (unclear or contradictory assumptions).
- Surface high-risk unresolved assumptions that should be carried into `/gbm.assumptions`.

### Output contract

Return in command response only:
- `Assumption Seeds (by Category)` with entries tagged `[confidence/risk]` and `file:line` evidence
- `High-Risk Queue` with recommended user question prompts for each unresolved HIGH item
- `Contradictions and Gaps` showing conflicting statements or missing constraints
- `Handoff Note` indicating whether `/gbm.assumptions` should be run immediately

### Gate note

This skill is read-only and does not persist `assumptions.md` or enforce plan gates.
Use `/gbm.assumptions` to capture corrections in `assumptions.md` and determine BLOCKED vs READY TO PLAN.

### Return-to-caller contract

- This skill output is an intermediate analysis result, not command completion.
- After returning the analysis, the calling `/gbm.*` command must continue its own checklist immediately.
- If the caller is `/gbm.request`, it must write the `gbm-assumption-extractor` receipt, finish the remaining request-stage skill dispositions, run request validation, run the post-command hook, and continue according to execution mode.
- Do not phrase the final note as if the user must manually resume. Say that persistence belongs to `/gbm.assumptions`, then return control to the active command.

### Discovery rules

- Never fabricate assumptions. Every claim must include `file:line` evidence.
- Mark uncertain claims as `[INFERRED]` with rationale.
- Do not create, update, or delete files as part of this skill.
- Avoid re-raising assumptions already resolved in `assumptions.md` unless contradicted by newer context.

---

## When to Use

| Situation | Action |
|-----------|--------|
| `/gbm.specify` is about to start the requirements interview | Invoke this skill to seed Category A elicitation items with surfaced assumptions before the interview begins. |
| User asks "what assumptions are we making?" | Run directly as a user-invocable standalone analysis step. |
| `request.md` was updated with new context or constraints | Re-run to surface assumptions from the new material that may not have been caught before. |
| Architecture docs were refreshed via `/gbm.architecture` | Re-run to cross-reference updated architecture context against feature artifacts for new implicit dependencies. |
| Contradictions appear between spec, request, and decisions | Run to systematically catalog contradictions with `file:line` evidence. |

## Anti-Rationalization Table

| Rationalization | Rebuttal |
|----------------|----------|
| "We don't have assumptions, everything is specified" | Every spec has implicit assumptions. Surfacing them prevents late-stage surprises. |
| "Assumptions are obvious, no need to document them" | What is obvious to the spec author is not obvious to the implementer. Documented assumptions align all parties. |
| "We'll catch wrong assumptions during implementation" | Catching assumptions during implementation means rework. Catching them before planning means a course correction on paper. |
| "The architecture docs cover all dependencies" | Architecture docs describe the system as-is. Feature assumptions are about what the system needs to become — a different question entirely. |
| "This is a small change, no hidden assumptions" | Small changes in complex systems often carry implicit ordering, compatibility, and rollback assumptions that only surface under failure. |
| "We already discussed assumptions in the kickoff" | Verbal discussions are lossy. This skill produces evidence-backed, categorized, risk-rated assumptions that persist across sessions. |

## Red Flags

- **Zero HIGH-risk assumptions surfaced for a non-trivial feature**: Complex features always carry high-risk assumptions. If none are found, the extraction was too shallow.
- **Assumptions without `file:line` evidence**: Every assumption must cite its source. Unsourced assumptions are fabrications, not discoveries.
- **All assumptions classified as LOW risk**: A uniformly low-risk assessment suggests the extractor is under-rating. Re-examine MEDIUM and HIGH thresholds.
- **Assumptions that duplicate resolved entries in `assumptions.md`**: Already-resolved assumptions should not be re-raised unless contradicted by newer context.
- **Missing contradiction detection between `request.md` and `spec.md`**: If the request and spec disagree on a point and no contradiction is flagged, the extractor missed it.
- **No handoff note for `/gbm.assumptions`**: The output must indicate whether `/gbm.assumptions` should be run immediately to persist and gate-check the findings.
- **Assumptions about external APIs without checking `integration-landscape.md`**: Integration assumptions must be cross-referenced against known integration documentation.

## Verification / Exit Criteria

- All surfaced assumptions include `file:line` evidence from actual feature artifacts.
- Assumptions are categorized using the canonical five categories (Technical Approach, Implementation Order, Scope Boundaries, Risk Areas, Dependencies).
- Each assumption has both `confidence` and `risk` classifications assigned.
- Contradictions between feature artifacts are flagged with specific file references.
- HIGH-risk unresolved assumptions include recommended user question prompts.
- Output includes a Handoff Note indicating whether `/gbm.assumptions` should be run.
- No files are created, updated, or deleted by this skill.
