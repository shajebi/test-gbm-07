---
name: gbm-clarification-questions
description: >
  Generates structured, high-signal clarification questions for GoBuildMe feature
  requests with ambiguous or high-risk assumptions. Produces 2–4 focused options
  per question with decision gates and mandatory answer schema. Invoked by
  /gbm.clarify to generate or validate the question set. Also user-invocable as
  a standalone read-only analysis step when spec.md contains unresolved HIGH
  assumptions or ambiguous acceptance criteria that would block implementation
  without explicit answers.
user-invocable: true
allowed-tools:
  - Read
  - Glob
  - Grep
---

## GoBuildMe Context

> **Role**: Clarification question generator for `/gbm.clarify`.
> Produces the minimum question set that removes all HIGH-risk ambiguity before planning.
> Output is iterated up to 2 times until skill returns no rewrites (convergence).
> `/gbm.clarify` persists accepted clarifications into `spec.md` and `decisions.md`.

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
| Assumptions | `$FEATURE_DIR/assumptions.md` |
| Locked decisions | `$FEATURE_DIR/decisions.md` |
| Feature architecture context | `$FEATURE_DIR/docs/technical/architecture/feature-context.md` |

**Feature dir resolution**: Read `Feature directory:` from session-state.md, or derive from `git branch --show-current`.

---

## Skill: Clarification Question Generator

Purpose: produce the minimum set of questions that, when answered, remove all HIGH-risk ambiguity before planning.

### Prerequisite checks

1. If `$FEATURE_DIR/spec.md` is missing, emit:
   `"❌ spec.md missing. Run /gbm.specify before /gbm.clarify question generation."`
   and stop.
2. If `$FEATURE_DIR/request.md` is missing, emit:
   `"⚠️ request.md missing — clarification confidence reduced."`
   and continue (non-blocking).
3. If architecture docs are missing for an existing codebase, emit:
   `"⚠️ Architecture context missing or partial. Clarification quality may degrade; run /gbm.architecture for stronger context."`
   and continue (non-blocking).

### Generation process

**1. Load ambiguity sources**
- HIGH assumptions from `assumptions.md` (if present)
- Ambiguous ACs in `spec.md` (vague verbs: "handle", "support", "manage")
- Conflicting requirements in `request.md`
- Conflicts between `spec.md` and locked entries in `decisions.md`
- Underspecified non-functional requirements (performance targets, SLAs)
- Technology constraint gaps against `technology-stack.md` (e.g., incompatible runtime assumptions)

**2. Question selection criteria**
- Only generate questions for items that would block or significantly reshape implementation
- Prioritize: security model > data model > API contracts > performance > UX details
- Skip questions already answered in `spec.md`, `decisions.md`, `assumptions.md`, or grounding context

**3. Question structure**
For each question:
- **Decision**: short decision label
- **Context**: why this matters (1–2 sentences)
- **Options**: 2–4 concrete options with trade-off summary
- **Default**: recommended option if user doesn't respond (with rationale)
- **Impact**: what changes if each option is chosen
- **Checkpoint Type**: `human-verify` | `decision` | `human-action`
- **Answerability**: `context_answerable` | `user_required`

**4. Response schema**
Each question must have a clear answer format:
- Single-choice option selection
- Or: free-text with required fields (e.g., "Provide target P99 latency")
- Persisted by `/gbm.clarify`:
  - `decision`
  - `rationale`
  - `owner`
  - `follow_up`

### Output contract

Return in command response only:

```markdown
CLARIFY_QUALITY: ACCEPTED | NEEDS_REVISION

## Proposed Clarification Questions
1. [Q-ID] [Decision label]
   - Checkpoint: decision
   - Context: ...
   - Options: A|B|C...
   - Default: ...
   - Impact: ...

## Blocking Set
- [Q-ID, reason]

## Inference Notes
- [INFERRED] ... (file:line evidence)

## Rewrite Guidance (if NEEDS_REVISION)
- ...
```

Convergence target:
- `ACCEPTED` when no rewrites are needed for scope/quality/gating.
- `NEEDS_REVISION` when questions are redundant, non-blocking, under-specified, or missing required context.

### Gate note

This skill generates and validates a transient question set. The `/gbm.clarify` command is responsible for enforcing the gate and persisting outcomes in `spec.md` and `decisions.md`. The skill does not enforce the gate itself.

### Discovery rules

- Never fabricate ambiguity claims. Every blocking claim must include `file:line` evidence.
- Mark uncertain interpretations as `[INFERRED]` with rationale.
- Do not create, update, or delete files as part of this skill.

---

## When to Use

| Situation | Action |
|-----------|--------|
| `/gbm.clarify` needs to generate or validate the question set | Invoke this skill to produce the minimum question set that removes all HIGH-risk ambiguity. |
| `spec.md` contains unresolved HIGH assumptions | Run to generate targeted clarification questions for the blocking assumptions. |
| Ambiguous acceptance criteria would block implementation | Run to surface vague requirements and produce structured options for resolution. |
| After assumption extraction reveals contradictions | Run to convert contradictions into actionable decision questions with concrete options. |
| User asks "what do we still need to clarify?" | Invoke directly as a user-invocable standalone analysis step. |

## Anti-Rationalization Table

| Rationalization | Rebuttal |
|----------------|----------|
| "The requirements are clear enough" | Clear to you is not clear to the implementation. Ambiguity caught now saves days later. |
| "We can clarify during implementation" | Clarifying during implementation means the implementer guesses first, then waits for answers. Front-loading questions prevents wasted cycles. |
| "Too many questions will annoy the stakeholder" | This skill produces the minimum set of blocking questions, not an exhaustive interview. Fewer questions is the goal, not more. |
| "The spec already answers everything" | If the spec answered everything, there would be no HIGH assumptions or vague ACs. The skill only generates questions for genuine gaps. |
| "We'll just use our best judgment" | Best judgment without explicit decisions creates implicit assumptions that diverge across team members. Explicit answers create alignment. |

## Red Flags

- **Questions generated for items already answered in `decisions.md`**: The skill must check locked decisions before generating questions. Redundant questions waste stakeholder time.
- **Questions without concrete options (just open-ended prompts)**: Each question must offer 2-4 specific options with trade-off summaries. Open-ended questions delay resolution.
- **No blocking set identified when HIGH assumptions exist**: If the assumptions extractor found HIGH-risk items, at least some should appear in the blocking set.
- **All questions marked `context_answerable` with no `user_required` items**: If every question can be answered from context alone, the skill is not surfacing the genuinely ambiguous items that need human input.
- **Questions about LOW-risk or non-blocking items**: The skill should only generate questions for items that would block or significantly reshape implementation. Low-risk items waste decision bandwidth.
- **Missing default recommendation on any question**: Every question must have a recommended default option with rationale, so work can proceed even without an immediate answer.
- **NEEDS_REVISION returned without specific rewrite guidance**: If the output quality is insufficient, the revision guidance must name exactly what to fix.
- **Questions that contradict locked entries in `decisions.md`**: A question that re-opens a settled decision undermines governance. Check `decisions.md` before generating.

## Verification / Exit Criteria

- Every generated question has: Decision label, Context, Options (2-4), Default with rationale, Impact, Checkpoint Type, and Answerability.
- Questions only target items that would block or significantly reshape implementation.
- No questions duplicate information already in `spec.md`, `decisions.md`, or `assumptions.md`.
- The blocking set is non-empty when HIGH assumptions or ambiguous ACs exist.
- Output status is `ACCEPTED` or `NEEDS_REVISION` with specific rewrite guidance.
- Convergence target: no rewrites needed after at most 2 iterations.
- No files are created, updated, or deleted by this skill.
