---
name: gbm-context-probe
description: >
  Lightweight Tier 0 context probe for the request phase in GoBuildMe
  Spec-Driven Development. Performs quick existence checks against memory,
  lessons, connectors, codebase, and policy scope to produce a short context
  summary in seconds. Invoked by /gbm.request when discovery is opted-in.
  Non-mutating: returns context summary in command response only.
classification: conditional
user-invocable: false
allowed-tools:
  - Read
  - Glob
  - Grep
  - Bash
---

## GoBuildMe Context

> **Role**: Lightweight Tier 0 context probe for `/gbm.request`.
> Activated only when `discovery_requested: true`. Produces a quick context
> summary (seconds, not minutes) to inform early-phase decisions.
> Does not create, update, or delete files.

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
| Architecture meta | `<arch_dir>/.architecture-meta.yaml` for each `<arch_dir>` in `ARCHITECTURE_DIRS` |
| Architecture summary | `<arch_dir>/architecture-summary.md` |
| Grounding context | `<arch_dir>/grounding-context.md` |
| Lessons learned | `<arch_dir>/lessons-learned.md` |
| Connector config | `$GBM_ROOT/.gobuildme/config/connectors.yaml` |

**Feature dir resolution**: Use preflight-provided `FEATURE_DIR` when available. Otherwise read `Feature directory:` from session-state.md. If unresolved, emit:
`"Warning: FEATURE_DIR unresolved -- context probe will use root-level context only."`
and continue (non-blocking).

---

## Skill: Context Probe (Tier 0)

Purpose: fast existence-based context scan that surfaces what is already known before the request phase commits to a direction. Designed to run in seconds, not minutes.

### Prerequisite checks

1. If `discovery_requested` is not `true`, emit:
   `"Context probe skipped: discovery not requested."`
   and return `CONTEXT_PROBE: SKIPPED`.
2. If `$GBM_ROOT/.gobuildme/` does not exist, emit:
   `"Context probe skipped: GoBuildMe not initialized. Run gobuildme init --here first."`
   and return `CONTEXT_PROBE: BLOCKED`.

### Core workflow

Run each check independently. Each check produces a single-line status. Fail-open: if a check errors, report the error and continue.

**Check 1: Memory Probe**
- Scan `<arch_dir>/grounding-context.md` for keywords from the request.
- Report: `MEMORY: <found N relevant entries | no matches | file missing>`

**Check 2: Lessons Scan**
- Scan `<arch_dir>/lessons-learned.md` for keywords from the request.
- Report: `LESSONS: <found N relevant entries | no matches | file missing>`

**Check 3: Connector Preflight**
- Check existence of `$GBM_ROOT/.gobuildme/config/connectors.yaml`.
- If present, list configured connector names (do not invoke them).
- Report: `CONNECTORS: <N configured (list names) | not configured | file missing>`

**Check 4: Codebase Existence**
- Use Glob/Grep to check whether files or patterns related to the request topic already exist in the codebase.
- Report: `CODEBASE: <found N related files/patterns | no matches>`

**Check 5: Policy Scope Reminder**
- Read `$CONSTITUTION_PATH` and check for any policy clauses that mention the request topic.
- Report: `POLICY: <N relevant clauses found | no matches | constitution missing>`

### When to Use

- During `/gbm.request` when discovery is opted-in (`discovery_requested: true`).
- As the first probe before `gbm-idea-refine` runs, to provide grounding data.
- When the agent needs a fast inventory of what context already exists for a topic.

### Anti-Rationalization Table

| Rationalization | Why it fails | Correct behavior |
|----------------|--------------|------------------|
| "I already know the codebase" | Agent knowledge is stale across sessions; existence checks are cheap insurance | Always run the probe; it takes seconds |
| "The user will tell me what exists" | Users rarely enumerate all relevant prior art; automated scanning catches what humans forget | Run all 5 checks regardless of user input |
| "Connectors are not relevant here" | Connector availability affects what external context can be fetched in later tiers | Always report connector status, even if unused |
| "This slows down the request phase" | The probe is designed to complete in seconds; skipping it risks minutes of wasted work later | Run it; if it genuinely takes too long, report timing and continue |
| "Policy does not apply to requests" | Policy scope constraints discovered late cause rework at review/push gates | Surface policy relevance early |
| "The codebase check is redundant with architecture docs" | Architecture docs may be stale; codebase existence is ground truth | Always run codebase existence check independently |

### Red Flags

1. **Probe takes more than 30 seconds**: The probe is too broad; narrow keyword extraction from the request.
2. **All checks return "file missing"**: GoBuildMe may not be properly initialized; recommend `gobuildme init --here` (or `/gbm.setup` for compatibility repair).
3. **Lessons contain HIGH-severity entries matching the request topic**: Prior pain points exist; surface them prominently.
4. **Policy clauses in BLOCK mode match the request topic**: The request may be constrained by governance; flag immediately.

### Verification / Exit Criteria

The skill output is complete when all of the following are present:

- [ ] All 5 checks executed (or reported as skipped with reason)
- [ ] Each check produces a single-line status report
- [ ] Any errors are reported inline (fail-open, not fail-closed)
- [ ] Summary clearly indicates what context exists vs. what is missing
- [ ] No files created, updated, or deleted

### Output contract

Return in command response only:

- `CONTEXT_PROBE: COMPLETE | SKIPPED | BLOCKED`
- `Context Summary` (5-line status report, one per check)
- `Notable Findings` (any HIGH-severity lessons, BLOCK-mode policies, or significant codebase matches)
- `Recommendation` (whether additional context gathering is needed before proceeding)

### Discovery rules

- Never fabricate findings. Report only what the existence checks actually return.
- Mark uncertain matches as `[PARTIAL_MATCH]` with rationale.
- Do not create, update, or delete files as part of this skill.
- Return in command response only. Do not create, update, or delete files.
