---
name: gbm-plan-review
description: >
  Reviews and validates a GoBuildMe implementation plan for quality, correctness,
  pattern alignment, and spec coverage. Runs a bounded planner-checker revision
  loop (max 3 iterations) before plan lock. Invoked by /gbm.plan after
  gbm-design-quality passes (and by /gbm.lite.plan in strict-lite mode), or
  when the user asks to review or validate a plan in plan.md. Checks spec
  coverage, pattern consistency, task feasibility, and plan focus.
user-invocable: false
allowed-tools:
  - Read
  - Glob
  - Grep
---

## GoBuildMe Context

> **Role**: Plan quality gate for `/gbm.plan`.
> Runs after `gbm-design-quality` passes.
> Analysis-only skill: canonical checker persistence is handled by `/gbm.plan`.
> Up to 3 revision iterations before emitting final status.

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
| Feature plan | `$FEATURE_DIR/plan.md` |
| Feature architecture context | `$FEATURE_DIR/docs/technical/architecture/feature-context.md` |
| Feature architecture impact | `$FEATURE_DIR/docs/technical/architecture/impact-analysis.md` |
| Feature architecture decisions | `$FEATURE_DIR/docs/technical/architecture/decisions.md` |
| Feature patterns | `$FEATURE_DIR/patterns.md` |
| Locked decisions | `$FEATURE_DIR/decisions.md` |

**Feature dir resolution**: Use preflight-provided `FEATURE_DIR` when available. Otherwise read `Feature directory:` from session-state.md. If unresolved, emit:
`"⚠️ FEATURE_DIR unresolved — plan review scope confidence is reduced."`
and continue (non-blocking).

---

## Skill: Plan Generation Reviewer

Purpose: validate a generated plan before implementation starts. Catch structural problems, spec gaps, and pattern mismatches early.

### Prerequisite checks

1. If `$FEATURE_DIR/plan.md` is missing, emit:
   `"❌ plan.md missing. Run /gbm.plan to generate a plan before review."`
   and return `PLAN_NEEDS_REVISION`.
2. If `$FEATURE_DIR/spec.md` is missing, emit:
   `"❌ spec.md missing. Cannot validate spec coverage without spec."`
   and return `PLAN_NEEDS_REVISION`.

### Review dimensions

**1. Spec coverage**
- Every AC in spec.md is addressed by at least one task.
- No tasks that implement features not in spec scope.

**2. Pattern alignment**
- Implementation approach matches patterns documented in `grounding-context.md` and `patterns.md`.
- Proposed structure aligns with boundaries in `component-architecture.md` and `integration-landscape.md`.
- No unexplained deviations from established patterns.
- If deviating, explicit rationale is stated in the plan.
- If the plan introduces or changes multi-step flows, state transitions, deployment/runtime topology, or component boundaries, require either a Mermaid diagram in `plan.md` or an explicit citation to the authoritative existing architecture diagram that already covers the unchanged flow.

**3. Task feasibility**
- Tasks are implementable by a single engineer in a bounded session.
- No tasks with hidden "load-bearing" assumptions (undocumented external dependencies).

**4. Plan focus**
- Plan must not contain full function/class bodies (signatures and shapes only).
- Plan should stay design-oriented and reviewer-readable rather than expanding into implementation prose.

**5. Risk identification**
- High-risk implementation areas are flagged.
- Mitigation approach is stated for each HIGH risk.
- Cross-reference `lessons-learned.md` for known failure modes relevant to the planned approach.

### Revision loop

If the plan fails any dimension:
1. List specific failing checks with evidence.
2. Propose targeted corrections (do not rewrite the entire plan).
3. Ask the caller command to apply corrections, then re-review the revised draft. Max 3 iterations.
4. If still failing after 3 iterations, emit `PLAN_NEEDS_REVISION` and surface to user.

## When to Use

**Positive triggers** — run this skill when:
- A plan draft has been generated by `/gbm.plan` or `/gbm.lite.plan`.
- `gbm-design-quality` has passed and the plan is ready for structural review.
- The plan has been revised after a previous `PLAN_NEEDS_REVISION` and needs re-review.
- The user explicitly asks to validate or review a plan in `plan.md`.

**Negative exclusions** — do NOT run this skill when:
- No `plan.md` exists yet (the feature is still in spec or design phase).
- `gbm-design-quality` has not yet run (design quality is a prerequisite).
- The change is to `spec.md` only (use `gbm-spec-quality` instead).
- Implementation is already in progress and the plan is locked (review is a pre-lock gate).

## Anti-Rationalization Table

| Excuse | Factual rebuttal |
|--------|-----------------|
| "We do not need alternatives, the approach is obvious." | Single-option plans optimize for the first idea, not the best idea. Even when the chosen approach seems clear, documenting why alternatives were rejected strengthens the decision and prevents revisiting it during implementation. |
| "The plan maps to the spec, so it must be correct." | A plan can map to every AC and still have structural problems: wrong task granularity, hidden dependencies, pattern mismatches, or infeasible single-session tasks. Spec coverage is necessary but not sufficient. |
| "Line caps are too restrictive." | Line caps prevent plans from containing full implementations disguised as plans. Signatures and shapes only. A plan that needs more lines is embedding implementation detail that belongs in code. |
| "AI-generated plans are thorough." | AI-generated plans are prone to AI slop: kitchen-sink architectures that propose unnecessary layers, unjustified technology choices ("let us add Redis for caching" without load evidence), and over-complicated plans that could be simpler. |
| "Risk identification slows us down." | Unidentified risks surface as implementation blockers, which slow you down far more. Flagging HIGH risks with mitigations upfront prevents mid-implementation pivots. |

## Red Flags

Observable signs this skill is being bypassed or undermined:

1. **PLAN_APPROVED on first iteration with zero findings** — a non-trivial plan that passes all 5 dimensions with no advisory items on first review is unusual.
2. **Spec coverage check does not enumerate ACs** — the review must trace each AC to at least one task; a generic "all ACs covered" without enumeration is not verified.
3. **Pattern alignment check skipped** — if grounding-context.md and patterns.md were not loaded, pattern alignment (dimension 2) was not performed.
4. **Line-cap compliance not checked per mode** — each mode has different limits; applying the wrong mode's limit is a misconfiguration.
5. **Risk identification lists zero HIGH risks** — for any non-trivial feature, zero high-risk areas is likely incomplete analysis rather than a genuinely risk-free plan.
6. **Revision loop suggests rewriting the entire plan** — the skill must propose targeted corrections, not wholesale rewrites; a full rewrite signal indicates the review is overstepping.
7. **Task feasibility not checked against session bounds** — tasks that require multiple sessions or have undocumented external dependencies violate feasibility.

## Verification / Exit Criteria

The plan review is complete when ALL of the following are true:

- [ ] All 5 review dimensions have been evaluated (spec coverage, pattern alignment, task feasibility, plan focus, risk identification).
- [ ] Every AC in spec.md has been traced to at least one task in plan.md.
- [ ] Pattern alignment was checked against grounding-context.md and patterns.md (or missing-context noted).
- [ ] Plan should stay design-oriented and reviewer-readable, with no oversized implementation code blocks.
- [ ] HIGH risks have explicit mitigations stated.
- [ ] Revision loop has converged (PLAN_APPROVED) or exhausted max 3 iterations (PLAN_NEEDS_REVISION).
- [ ] Output is one of: `PLAN_APPROVED` or `PLAN_NEEDS_REVISION`.
- [ ] All failing checks include specific evidence and targeted correction proposals.

### Output contract

Emit: `PLAN_APPROVED` or `PLAN_NEEDS_REVISION`.

Return in command response only. Do not create, update, or delete files as part of this skill.

`/gbm.plan` and `/gbm.lite.plan` own persistence of checker state:
- Success: persist `validation/plan-checker.json` via `gobuildme harness write-stage-checker plan`
- Non-converged failure: persist the failed `validation/plan-checker.json` payload through that same canonical harness writer
