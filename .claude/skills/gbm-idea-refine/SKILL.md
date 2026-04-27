---
name: gbm-idea-refine
description: >
  Divergent/convergent thinking skill for early-phase idea refinement in
  GoBuildMe Spec-Driven Development. Explores alternatives, challenges
  assumptions, and widens the solution space (divergent) then narrows to the
  strongest options with demand-validation questions (convergent). Invoked by
  /gbm.request and pm.discover when discovery is opted-in. Non-mutating:
  returns analysis in command response only.
classification: conditional
user-invocable: true
allowed-tools:
  - Read
  - Glob
  - Grep
---

## GoBuildMe Context

> **Role**: Divergent/convergent idea refinement for `/gbm.request` and `pm.discover`.
> Activated only when `discovery_requested: true`. Produces structured analysis
> returned in the command response. Does not create, update, or delete files.

**Classification**: `conditional` -- only when `discovery_requested: true` in session state or command arguments.

**Path resolution (workspace-aware):**
- Use preflight-resolved variables when available: `GBM_ROOT`, `ARCHITECTURE_DIRS`, `CONSTITUTION_PATH`, `FEATURE_DIR`.
- Architecture search order is module-level then root-level via `ARCHITECTURE_DIRS`.
- Fall back to nearest `.gobuildme/` only when preflight variables are unavailable.

Load before executing (skip silently if not found):

| Resource | Path |
|----------|------|
| Session state | `$GBM_ROOT/.gobuildme/session-state.md` |
| Constitution | `$CONSTITUTION_PATH` |
| Architecture summary | `<arch_dir>/architecture-summary.md` |
| Grounding context | `<arch_dir>/grounding-context.md` |
| Lessons learned | `<arch_dir>/lessons-learned.md` |
| Feature request | `$FEATURE_DIR/request.md` |

**Feature dir resolution**: Use preflight-provided `FEATURE_DIR` when available. Otherwise read `Feature directory:` from session-state.md. If unresolved, emit:
`"Warning: FEATURE_DIR unresolved -- idea refinement will use request text only."`
and continue (non-blocking).

---

## Skill: Idea Refinement (Divergent/Convergent)

Purpose: challenge the initial idea framing, explore the solution space, then converge on the strongest options with demand-validation evidence before committing to specification.

### Prerequisite checks

1. If no request text is available (no `$FEATURE_DIR/request.md` and no inline request), emit:
   `"Cannot refine: no request context available. Provide a request or run /gbm.request first."`
   and return `IDEA_REFINE: BLOCKED`.
2. If `discovery_requested` is not `true`, emit:
   `"Idea refinement skipped: discovery not requested."`
   and return `IDEA_REFINE: SKIPPED`.

### Core workflow

**Phase 1: Divergent Thinking (Explore)**

Widen the solution space before narrowing:

1. **Alternative framing** -- Restate the problem from at least 2 different perspectives (e.g., user-centric, system-centric, business-centric). Ask: "What if the real problem is not X but Y?"
2. **Challenge assumptions** -- Identify 3-5 implicit assumptions in the request. For each, ask what happens if the assumption is wrong.
3. **Adjacent solutions** -- Scan grounding context and lessons learned for prior art, related patterns, or existing capabilities that partially address the need.
4. **Widen the wedge** -- Propose at least 2 alternative approaches that differ meaningfully from the initial request framing (not variations on the same theme).

**Phase 2: Demand Validation (Evidence of Need)**

Before converging, answer these questions with evidence:

| Question | What to check |
|----------|---------------|
| **Evidence of need** | Is there a bug report, user complaint, metric, or stated goal that motivates this? Or is it speculative? |
| **Current workaround** | How is the need met today (even poorly)? What is the status-quo cost of inaction? |
| **Narrowest wedge** | What is the smallest possible change that would deliver value? Can the scope be reduced further? |
| **Affected user/workflow** | Which specific user role or workflow is impacted? Is it broad or niche? |

Flag any request where demand-validation evidence is absent or weak: `"Demand validation: WEAK -- <reason>. Consider narrowing scope or gathering evidence before /gbm.specify."`

**Phase 3: Convergent Thinking (Narrow)**

1. **Rank alternatives** -- Score each option (initial + divergent alternatives) against: feasibility, value, risk, and scope.
2. **Identify the strongest 1-2 options** -- Provide a brief rationale for each.
3. **Surface blockers** -- Note any unresolved assumptions or missing evidence that would block specification.
4. **Recommend next step** -- Either proceed to `/gbm.specify` with the refined framing, or gather more evidence first.

### When to Use

- During `/gbm.request` when the user opts in to discovery (`discovery_requested: true`).
- During `pm.discover` as the structured ideation step.
- When a request is vague, speculative, or lacks clear demand evidence.
- When the user explicitly invokes `/gbm.idea-refine` for standalone analysis.

### Anti-Rationalization Table

| Rationalization | Why it fails | Correct behavior |
|----------------|--------------|------------------|
| "The user already knows what they want" | Users often anchor on the first solution they imagine; divergent thinking surfaces better options | Always run divergent phase; skip only if `discovery_requested: false` |
| "We can figure out demand later" | Weak demand leads to features no one uses; catching it early saves entire spec/plan/implement cycles | Surface demand-validation gaps before converging |
| "Only one approach makes sense" | Single-option thinking is a bias signal; if you cannot articulate alternatives, you have not explored enough | Produce at least 2 meaningful alternatives regardless |
| "This is too small to need refinement" | Small scope does not mean clear scope; even small changes can be misdirected | Run validation questions even for small requests; if truly trivial, use `/gbm.quickfix` instead |
| "The architecture docs already cover this" | Architecture describes what exists, not whether the proposed change is the right next step | Use architecture as evidence input, not as a substitute for demand validation |

### Red Flags

1. **No evidence of need**: Request has no link to a bug, metric, user complaint, or stated goal.
2. **Solution-first framing**: Request describes an implementation ("add a button that...") without stating the underlying problem.
3. **Scope inflation**: Request bundles multiple unrelated concerns into one feature.
4. **Missing affected user**: No specific user role or workflow is identified as the beneficiary.
5. **Status-quo blindness**: No acknowledgment of how the need is currently met (or why current workarounds are insufficient).
6. **Anchoring on one option**: Requestor has pre-committed to a specific approach without considering alternatives.

### Verification / Exit Criteria

The skill output is complete when all of the following are present:

- [ ] At least 2 alternative problem framings explored (divergent phase)
- [ ] 3-5 implicit assumptions identified and challenged
- [ ] All 4 demand-validation questions answered (or flagged as unanswerable with reason)
- [ ] At least 2 alternative approaches proposed beyond the initial request
- [ ] Alternatives ranked with brief feasibility/value/risk rationale
- [ ] Strongest 1-2 options identified with recommendation
- [ ] Any blockers or missing evidence noted
- [ ] Clear next-step recommendation (proceed to `/gbm.specify` or gather more evidence)

### Output contract

Return in command response only:

- `IDEA_REFINE: PASS | WEAK_DEMAND | BLOCKED | SKIPPED`
- `Divergent Exploration` (alternative framings, challenged assumptions, adjacent solutions)
- `Demand Validation` (evidence of need, current workaround, narrowest wedge, affected user/workflow)
- `Convergent Ranking` (scored alternatives with recommended option)
- `Blockers and Gaps` (unresolved items that should be addressed before specification)
- `Next Step` (proceed or gather evidence)

### Discovery rules

- Never fabricate evidence. Every claim must cite a specific source (file, line, or stated user input).
- Mark uncertain claims as `[INFERRED]` with rationale.
- Do not create, update, or delete files as part of this skill.
- Return in command response only. Do not create, update, or delete files.
