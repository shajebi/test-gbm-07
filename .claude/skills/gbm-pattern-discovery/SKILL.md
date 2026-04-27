---
name: gbm-pattern-discovery
description: >
  Discovers reusable implementation patterns and anti-patterns in GoBuildMe
  projects with file-level evidence and confidence scores. Invoked by
  /gbm.specify before spec writing and by /gbm.patterns before pattern
  persistence to surface established conventions, integration points, and
  anti-patterns to avoid. Also user-invocable as a standalone analysis step.
  Analysis-only in this form; canonical persistence is handled by
  /gbm.patterns.
user-invocable: true
allowed-tools:
  - Read
  - Glob
  - Grep
---

## GoBuildMe Context

> **Role**: Pattern discovery surface for `/gbm.specify` and `/gbm.patterns`.
> Runs before spec writing and before persisted pattern report generation.
> Output informs the specification and persisted pattern evidence.
> Analysis-only skill: canonical `patterns.md` persistence is handled by `/gbm.patterns`.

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
| Technology stack | `<arch_dir>/technology-stack.md` for each `<arch_dir>` in `ARCHITECTURE_DIRS` |
| Component architecture | `<arch_dir>/component-architecture.md` |
| Integration landscape | `<arch_dir>/integration-landscape.md` |
| Security architecture | `<arch_dir>/security-architecture.md` |
| Data architecture | `<arch_dir>/data-architecture.md` |
| Flow diagrams | `<arch_dir>/flow-diagrams.md` |
| Dependency graph | `<arch_dir>/dependency-graph.md` |
| Module architecture (monorepo) | `<arch_dir>/module-architecture/*.md` |
| Architecture summary | `<arch_dir>/architecture-summary.md` |
| Grounding context | `<arch_dir>/grounding-context.md` |
| Lessons learned | `<arch_dir>/lessons-learned.md` |
| Feature request | `$FEATURE_DIR/request.md` |
| Feature spec | `$FEATURE_DIR/spec.md` |

**Feature dir resolution**: Use preflight-provided `FEATURE_DIR` when available. Otherwise read `Feature directory:` from session-state.md. If unresolved, emit:
`"⚠️ FEATURE_DIR unresolved — pattern discovery scope confidence is reduced."`
and continue (non-blocking).

---

## Skill: Pattern Discovery

Purpose: find the existing patterns the project already uses so new implementation reuses them instead of creating divergent solutions.

### Prerequisite checks

1. If `$FEATURE_DIR/request.md` is missing, emit:
   `"❌ request.md missing. Run /gbm.request before /gbm.specify pattern discovery."`
   and stop.
2. If architecture docs are missing for an existing codebase, emit:
   `"⚠️ Architecture context missing or partial. Pattern discovery will rely on codebase scanning only; run /gbm.architecture for stronger evidence."`
   and continue (non-blocking).

### Discovery process

**1. Collect feature vocabulary**
- Extract domain terms from `request.md` and `spec.md` (if present).
- Build a search vocabulary: entity names, operation types, data patterns, integration touchpoints.

**2. Scan codebase for pattern evidence**
- Search for existing implementations of similar operations using Grep and Glob.
- Cross-reference against `component-architecture.md` and `integration-landscape.md` to identify structural and integration patterns.
- Check `technology-stack.md` for framework-specific patterns (ORM style, DI container, API layer conventions).
- Identify recurring structural patterns (repositories, services, controllers, handlers, event producers/consumers, etc.).
- Note file locations as evidence.

**3. Identify anti-patterns**
- Load "Non-Patterns (What NOT to Do)" from `grounding-context.md`.
- Load relevant lessons from `lessons-learned.md`.
- Flag any codebase occurrences of known anti-patterns.

**4. Score and rank**
- Confidence scoring: HIGH (3+ examples) / MEDIUM (1–2 examples) / LOW (inferred from architecture docs only)
- Surface top reuse candidates (limit to those relevant to the current feature scope).

### Output

Return in command response only. Do not create, update, or delete files as part of this skill.

Return a summary to the caller (`/gbm.specify`) in the command response:
- Top reuse candidates with confidence and file evidence
- Anti-patterns flagged for this feature scope
- Integration points to align with (from integration-landscape.md)

For canonical persisted pattern evidence (including `Evidence Quality Verdict` used by downstream validation), run `/gbm.patterns`.

---

## When to Use

- **Before specification**: When `/gbm.specify` needs to understand existing implementation patterns before writing a spec that must integrate with them.
- **Before pattern persistence**: When `/gbm.patterns` needs raw discovery results to produce the canonical `patterns.md` with `Evidence Quality Verdict`.
- **Ad-hoc pattern analysis**: When the user wants to understand what conventions the codebase follows before starting new work.
- **Anti-pattern detection**: When there is a need to identify known anti-patterns from grounding context or lessons learned in the current codebase.
- **Integration point discovery**: When a new feature must connect to existing systems and the agent needs to find established integration patterns.

**Do NOT use when**:
- The question requires external sources (use `gbm-research` instead).
- The question is about a specific code section's behavior (use `gbm-research-codebase` instead).
- The question is about verifying claims in a document (use `gbm-fact-check` instead).
- Architecture docs alone answer the question (check grounding context first).

## Anti-Rationalization Table

| Rationalization | Why it is wrong | Correct action |
|----------------|-----------------|----------------|
| "I already know this technology" | Training data may be outdated. The project may use a different version. Verify against current docs. | Scan the actual codebase for patterns. Cite file evidence. |
| "Research takes too long, let's just build" | Building on wrong assumptions takes longer. 10 minutes of research prevents hours of rework. | Discover patterns first. Reuse over reinvention. |
| "The codebase is simple, no patterns to discover" | Every codebase has patterns. Missing them means reinventing existing solutions. | Search systematically. Use architecture docs + codebase scans. |
| "I saw one example, that's the pattern" | One occurrence is an instance, not a pattern. Confidence requires 3+ examples for HIGH. | Score properly: HIGH (3+ examples), MEDIUM (1-2), LOW (inferred only). |
| "Architecture docs describe all the patterns" | Docs may be stale or incomplete. The codebase is the source of truth. | Cross-reference docs with actual code. Flag drift between docs and implementation. |

## Red Flags

Watch for these signs that pattern discovery is being shortcut:

- **No file evidence**: Every pattern claim must cite specific files. Patterns without file evidence are guesses.
- **Architecture docs not loaded**: If architecture docs exist but were not consulted, structural and integration patterns were missed.
- **Anti-patterns not checked**: Grounding context and lessons learned must be consulted for known anti-patterns. Skipping this risks repeating mistakes.
- **Feature vocabulary not extracted**: The search vocabulary must come from `request.md` and `spec.md`. Generic searches produce generic results.
- **No confidence scoring**: Every pattern must have HIGH/MEDIUM/LOW confidence. Missing scores mean the evidence was not assessed.
- **request.md not present**: This skill requires `request.md` to scope the discovery. Missing it is a blocking prerequisite (run `/gbm.request` first).

## Verification / Exit Criteria

The skill is complete when ALL of the following are true:

1. **Feature vocabulary has been extracted** from `request.md` and `spec.md` (if present).
2. **Codebase scan was performed** using the extracted vocabulary with Grep and Glob.
3. **Architecture docs were consulted** (or their absence noted with the appropriate warning).
4. **Anti-patterns were checked** against grounding context and lessons learned.
5. **Every pattern has a confidence score** (HIGH/MEDIUM/LOW) based on evidence count.
6. **Output includes top reuse candidates, anti-patterns, and integration points** relevant to the current feature scope.
7. **No files were created, updated, or deleted** -- output is in command response only.
