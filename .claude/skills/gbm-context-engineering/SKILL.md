---
name: gbm-context-engineering
description: >
  Reference guidance for structuring and managing context in AI agent sessions.
  Covers architecture loading, constitution integration, grounding context
  efficiency, progressive disclosure patterns, and context pressure monitoring.
  Classification: reference. Loaded during /gbm.setup to establish context
  discipline before any feature work begins. Non-mutating: does not create,
  update, or delete files.
user-invocable: false
allowed-tools:
  - Read
  - Glob
  - Grep
---

## GoBuildMe Context

> **Role**: Reference guide for context loading discipline during `/gbm.setup`.
> Provides patterns for efficient context management across AI agent sessions.
> Classification: **reference** -- loaded to establish best practices, not to perform actions.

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
| Manifest | `$GBM_ROOT/.gobuildme/manifest.json` |

---

## Skill: Context Engineering Guidance

Purpose: Establish disciplined context loading so AI agents operate with the right information at the right time without exhausting context windows.

### Context Loading Order

Load context in this priority order -- stop when the context window is adequately primed for the current phase:

1. **Constitution** -- governance constraints that shape all decisions. Always load first.
2. **Architecture summary** -- high-level system shape. Provides orientation without full-document cost.
3. **Grounding context** -- curated patterns, baselines, and conventions. Grounds implementation decisions.
4. **Lessons learned** -- dynamic memory from prior sessions. Prevents repeated mistakes.
5. **Feature artifacts** -- request, spec, plan, tasks, decisions. Load only the artifacts relevant to the current phase.
6. **Architecture deep-dives** -- component, integration, security, data architecture. Load only when the current task touches those dimensions.

### Progressive Disclosure Patterns

Not all context is needed at all times. Use progressive disclosure to manage context pressure:

| Phase | Essential Context | Deferred Context |
|-------|-------------------|------------------|
| Setup | Constitution, architecture summary, grounding context | Feature artifacts, deep architecture |
| Request/Specify | Constitution, grounding, request, spec | Component architecture, data architecture |
| Plan/Tasks | Constitution, grounding, spec, plan, tasks | Security architecture, flow diagrams |
| Implement | Spec, plan, tasks, scope, component architecture | Full architecture suite |
| Verify/Review | Verification matrix, spec, scope, grounding | Request, plan |
| Push | Review artifacts, verification matrix, spec semantics | Architecture docs |

### Context Pressure Monitoring

Watch for these signals that the context window is under pressure:

- **Repetitive re-reading**: The agent re-reads the same file multiple times in one session -- context was not retained.
- **Contradictory outputs**: The agent produces guidance that conflicts with the constitution or grounding context -- those documents were likely evicted.
- **Shallow analysis**: Findings lack file-level evidence or miss obvious patterns -- the codebase context is insufficient.
- **Late-phase amnesia**: The agent forgets early-phase decisions (spec ACs, plan constraints) during implementation -- feature artifacts were not re-loaded.

When pressure is detected:

1. Re-load constitution and grounding context (highest priority).
2. Re-load the feature artifacts relevant to the current phase.
3. Summarize and discard verbose intermediate outputs.
4. Use architecture index or summary instead of full architecture docs.

### Architecture Context Efficiency

- Prefer `architecture-summary.md` over loading all architecture documents individually.
- Use `architecture-index.json` to check which architecture dimensions exist before loading them.
- Load dimension shards (`<arch_dir>/dimensions/*.md`) when only one dimension is needed.
- Load full architecture documents only during `/gbm.architecture` or when the current task requires deep architectural reasoning.

### Constitution Integration

- Constitution is the highest-priority context document. It must be loaded in every session.
- Extract PRINCIPLE tags and enforcement modes (inform/warn/block) to understand which constraints are mandatory.
- When constitution conflicts with other context, constitution wins.
- Re-validate constitution alignment at verify and review phases.

### Session Handoff

When handing off between sessions:

1. Ensure `session-state.md` captures the current phase, feature directory, and next-command recommendation.
2. Use `resume-state.json` for machine-readable handoff data.
3. The receiving session must re-load constitution and grounding context -- do not assume prior session context persists.

---

## When to Use

- During `/gbm.setup` to establish context discipline for the session.
- When an agent session shows signs of context pressure (repetitive reads, contradictory outputs).
- When planning multi-session work to ensure handoff quality.
- When onboarding a new agent to a GoBuildMe-enabled project.

## Anti-Rationalization Table

| Temptation | Why it fails |
|------------|-------------|
| "Load everything upfront to be safe" | Exhausts context window early; later phases lose critical information. |
| "Skip constitution -- I know the rules" | Constitution enforcement modes change per project; skipping it causes policy violations. |
| "Architecture docs are optional" | Without architecture context, implementation diverges from established patterns. |
| "Lessons learned are just nice-to-have" | Lessons capture high-severity corrections; ignoring them repeats known mistakes. |
| "Summarize everything to save space" | Lossy summaries lose file-level evidence and enforcement modes. Load selectively instead. |

## Red Flags

- Agent loads all architecture documents in every phase regardless of relevance.
- Constitution is not loaded or is loaded after feature artifacts.
- Session handoff lacks `session-state.md` or `resume-state.json` updates.
- Agent ignores context pressure signals and continues producing degraded output.
- Grounding context is never consulted during implementation decisions.

## Verification / Exit Criteria

This is a reference skill. There is no completion gate or verification matrix entry. The skill has served its purpose when:

1. The agent session has a clear context loading plan appropriate to the current phase.
2. Constitution is loaded first and consulted for governance constraints.
3. Context pressure signals are understood and mitigation strategies are known.

## Non-Mutation Contract

Do not create, update, or delete files as part of this skill.

Context loading guidance only. When mutation is needed, route to the canonical `/gbm.*` command that owns that artifact.
