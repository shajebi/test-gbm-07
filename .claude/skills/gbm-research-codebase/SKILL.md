---
name: gbm-research-codebase
description: >
  Ad-hoc technical investigation of an existing codebase. Takes a natural language
  question, scans for relevant files, traces data flow, and returns evidence-backed
  findings with file:line citations. Triggered by /gbm.specify (Step 6.5 and Step 9e)
  and /gbm.plan (Step 0a.1). User-invocable for standalone exploration.
user-invocable: true
estimated_token_cost: 3000
allowed-tools:
  - Read
  - Glob
  - Grep
---

## GoBuildMe Context

> **Role**: Ad-hoc codebase investigation for `/gbm.specify` and `/gbm.plan`.
> Resolves unknowns about existing code before asking the user.
> Analysis-only skill: research persistence is handled by the calling command.

**Path resolution (workspace-aware):**
- Use preflight-resolved variables when available: `GBM_ROOT`, `ARCHITECTURE_DIRS`, `CONSTITUTION_PATH`, `FEATURE_DIR`.
- Architecture search order is module-level then root-level via `ARCHITECTURE_DIRS`.
- Fall back to nearest `.gobuildme/` only when preflight variables are unavailable.

Load before executing (all optional per D12 -- load if present, skip if absent):

| Resource | Path | Required |
|----------|------|----------|
| Architecture summary | `<arch_dir>/architecture-summary.md` | Recommended |
| Architecture index | `<arch_dir>/architecture-index.json` (D8) | Recommended |
| Dimension shards | `<arch_dir>/dimensions/*.md` (D14) | Preferred over full docs |
| Constitution | `$CONSTITUTION_PATH` | Optional (enriches scope) |
| Feature request | `$FEATURE_DIR/request.md` | Optional (enriches scope) |
| Feature spec | `$FEATURE_DIR/spec.md` | Optional (enriches scope) |

**Optional-context fallback (D12)**: When invoked standalone or ad-hoc without GBM context (no request.md, spec.md, constitution, or FEATURE_DIR), proceed with question-only + whatever architecture docs are available at `$SOURCE_ROOT`. Missing GBM artifacts reduce search precision but do not block execution.

**Feature dir resolution**: Use preflight-provided `FEATURE_DIR` when available. If unresolved, continue with reduced scope (non-blocking).

---

## Skill: Codebase Research

Purpose: Answer technical questions about an existing codebase with evidence-backed findings so unknowns are resolved before asking the user.

### Prerequisite checks

1. Input question must be non-empty. If empty, emit:
   `"Error: No research question provided."` and stop.
2. If architecture docs are missing, emit:
   `"Warning: Architecture context missing or partial. Codebase research will rely on scanning only."` and continue (non-blocking).
3. If request.md, spec.md, constitution, or FEATURE_DIR are absent: proceed with available context only (D12 fallback).

### Reuse-First check

Before scanning codebase, check grounding-context.md and patterns.md (via D14 shards if available). If the answer is already documented, return it with `[FROM-GROUNDING]` tag instead of scanning.

### Research process (D14 shard-first + D11 dimension-aware)

**1. Parse question**
- Extract domain terms, entity names, operation verbs, integration touchpoints from the question.

**2. Dimension mapping** (see [Architecture Dimensions Reference](../../docs/reference/architecture-dimensions.md))
- Map question to relevant D11 dimensions. E.g., "how should I handle errors?" -> dim 17 (Error Handling) + dim 27 (Resilience). "What database pattern?" -> dim 3 (Data Architecture) + dim 7 (Patterns).

**3. Shard lookup (D14)**
- If `architecture-index.json` exists, query by BOTH extracted terms AND mapped dimensions (using `dimension_name` field).
- For each match, load the **shard file** at `shard_path` (e.g., `dimensions/17-error-handling.md`), NOT the full canonical doc.
- If shards missing, fall back to canonical doc sections via `canonical_lines`.
- If index missing, fall back to architecture-summary.md.

**4. Staleness check**
- If index exists, compare `source_commit` to current HEAD. If different, emit `[STALE-INDEX]` warning but continue (stale shards are better than no shards).

**5. Workspace mode**
- If `ARCHITECTURE_DIRS` contains multiple paths (module + workspace), query each repo's index and load shards.
- Also check dependency repos' shards if `workspace_repos` available from preflight context.

**6. Targeted codebase scan**
- Use scoped Grep/Glob (D10 search efficiency: type/glob scoping, head_limit) for relevant files (limit to top 15-20).
- Glob before Grep: find candidate files first, then search content.
- Use `Read file --offset N --limit 30` for targeted line reads, not whole files.

**7. Read and trace**
- Read relevant code sections with `file:line` tracking.
- Trace call chains when question involves "how does X work."

**8. Synthesize**
- Answer the question with evidence from shards + code.

### Evidence enforcement

Every claim cites `file:line`. Uncertain claims marked `[INFERRED]` with rationale.

### "Documentarian, not critic"

Describe what exists. Do not prescribe changes.

### Output contract

Return structured text in command response only:
- Question
- Findings (with `file:line` per finding)
- Data Flow (if traced)
- Related Patterns
- Confidence (HIGH/MEDIUM/LOW per finding)
- Unresolved (gaps)

Ends with `## Validation Summary` (D9).

**MUST NOT create, update, or delete files.**

### Minimal mode (D10)

When context pressure is at warning threshold (<=35% remaining), reduce output to top 3 findings only, skip Data Flow tracing, skip Related Patterns. Emit `[MINIMAL-MODE]` tag.

### Self-Validation (D9 -- MANDATORY before returning)

Run verify-fix loop (max 3 iterations):

**Tier 1 (deterministic -- tools verify):**
- For each `file:line` citation: verify file exists via Glob, verify line range via Read with offset. If missing: re-search with Grep for correct location; if found, update citation; if not, mark `[UNVERIFIED]`.

**Tier 2 (structural -- count, don't judge):**
- Coverage: if question asked about N components but findings cover <50%, append `[PARTIAL-COVERAGE]` warning.
- Confidence distribution: if >50% LOW, emit `[LOW-CONFIDENCE-WARNING]`.

## Validation Summary

- **Tier 1 checks**: N/N passed (M unfixable after 3 iterations)
- **Tier 1 fixes applied**: N
- **Tier 2 warnings**: (list)
- **Confidence**: HIGH=N, MEDIUM=N, LOW=N
- **Gate status**: PASS|WARN|FAIL

### Gate behavior

Analysis-only, no gate enforcement.

---

## When to Use

- **Before specification**: When `/gbm.specify` or `/gbm.plan` encounters unknowns about existing code -- how something works, where something lives, what patterns are in use.
- **Data flow tracing**: When a question involves "how does X flow through the system" and requires following call chains across files.
- **Ad-hoc codebase investigation**: When the user asks a technical question about the existing codebase that cannot be answered from architecture docs alone.
- **Pre-implementation research**: When an agent needs to understand existing conventions before writing new code that must integrate with them.
- **Dependency mapping**: When the question involves understanding which modules depend on what, or how a change in one area affects others.

**Do NOT use when**:
- The answer requires external sources (use `gbm-research` instead).
- The question is specifically about reusable patterns for a new feature (use `gbm-pattern-discovery` instead).
- The question is about verifying claims in a document (use `gbm-fact-check` instead).
- Architecture docs already answer the question (check grounding context first -- Reuse-First check).

## Anti-Rationalization Table

| Rationalization | Why it is wrong | Correct action |
|----------------|-----------------|----------------|
| "I already know this technology" | Training data may be outdated. The project may use a different version. Verify against current docs. | Scan the actual codebase. Cite `file:line` evidence. |
| "Research takes too long, let's just build" | Building on wrong assumptions takes longer. 10 minutes of research prevents hours of rework. | Trace the code. Return evidence-backed findings. |
| "The codebase is simple, no patterns to discover" | Every codebase has patterns. Missing them means reinventing existing solutions. | Search before assuming. Evidence over intuition. |
| "I read this file before, I remember what it does" | Memory of prior reads may be stale or incomplete. Code changes between sessions. | Re-read with `file:line` tracking. Verify current state. |
| "The function name tells me what it does" | Names can be misleading, especially after refactors. Implementation may diverge from naming. | Read the implementation. Trace the actual behavior. |

## Red Flags

Watch for these signs that codebase research is being skipped or shortcut:

- **No `file:line` citations**: Every claim must reference a specific file and line range. Unsourced claims are speculation, not research.
- **Whole-file reads without targeting**: Reading entire large files wastes context. Use `Read --offset N --limit 30` for targeted reads.
- **Skipped Reuse-First check**: If grounding context or patterns.md exists but was not consulted, documented answers were missed.
- **No dimension mapping**: Questions should be mapped to D11 dimensions for systematic shard lookup. Skipping this produces shallow results.
- **Stale index used without warning**: If `architecture-index.json` exists but `source_commit` differs from HEAD, the `[STALE-INDEX]` warning must be emitted.
- **Partial coverage not flagged**: If the question asked about N components but findings cover fewer than half, the `[PARTIAL-COVERAGE]` warning must appear.

## Verification / Exit Criteria

The skill is complete when ALL of the following are true:

1. **Every finding has `file:line` citations** verified via Glob and Read.
2. **Self-validation (D9) has run** and the Validation Summary is present with Tier 1 and Tier 2 results.
3. **Reuse-First check was performed** -- grounding context and patterns.md were consulted before scanning.
4. **Uncertain claims are marked `[INFERRED]`** with rationale, not presented as facts.
5. **Coverage is assessed** -- if the question spans multiple components, partial coverage is flagged.
6. **Output follows "documentarian, not critic" principle** -- describes what exists without prescribing changes.
7. **Gate status is reported** as PASS, WARN, or FAIL in the Validation Summary.
