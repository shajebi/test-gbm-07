---
name: gbm-architecture-discovery
description: >
  Analyzes existing architecture documentation (produced by /gbm.architecture)
  to extract patterns, boundaries, integrations, and coupling risks relevant to
  the current feature. Invoked by /gbm.analyze before consistency checks; also
  user-invocable as a standalone read-only analysis step. Not a replacement for
  /gbm.architecture.
user-invocable: true
allowed-tools:
  - Read
  - Glob
  - Grep
---

## GoBuildMe Context

> **Role**: Read-only analysis helper for `/gbm.analyze`.
> It does NOT generate or update architecture artifacts.
> If architecture docs are missing or stale, run `/gbm.architecture` first.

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
| Security architecture | `<arch_dir>/security-architecture.md` |
| Component architecture | `<arch_dir>/component-architecture.md` |
| Integration landscape | `<arch_dir>/integration-landscape.md` |
| Technology stack | `<arch_dir>/technology-stack.md` |
| Data architecture | `<arch_dir>/data-architecture.md` |
| Flow diagrams | `<arch_dir>/flow-diagrams.md` |
| Dependency graph | `<arch_dir>/dependency-graph.md` |
| Module architecture (monorepo) | `<arch_dir>/module-architecture/*.md` |
| Existing summary | `<arch_dir>/architecture-summary.md` |
| Grounding context | `<arch_dir>/grounding-context.md` |
| Lessons learned | `<arch_dir>/lessons-learned.md` |
| Feature architecture context | `$FEATURE_DIR/docs/technical/architecture/feature-context.md` |
| Feature architecture impact | `$FEATURE_DIR/docs/technical/architecture/impact-analysis.md` |
| Feature architecture decisions | `$FEATURE_DIR/docs/technical/architecture/decisions.md` |
| Feature spec | `$FEATURE_DIR/spec.md` |
| Feature plan | `$FEATURE_DIR/plan.md` |

**Feature dir resolution**: Use preflight-provided `FEATURE_DIR` when available. Otherwise read `Feature directory:` from session-state.md. If unresolved, emit:
`"⚠️ FEATURE_DIR unresolved — architecture discovery scope confidence is reduced."`
and continue (non-blocking).

---

## Prerequisite Check (MANDATORY — do this first)

1. **Required architecture docs** (for existing codebases): find at least one architecture directory in `ARCHITECTURE_DIRS` with all required files:
   - `system-analysis.md`
   - `technology-stack.md`
   - `security-architecture.md`
   - `component-architecture.md`
   - `integration-landscape.md`
   If not found, emit `"❌ Architecture documentation incomplete. Run /gbm.architecture first."` and stop.
2. **Data architecture relevance check**: if current feature touches persistence, entities, migrations, schema, caching, or API payload contracts and `data-architecture.md` is absent in all architecture directories, emit:
   `"⚠️ data-architecture.md missing for data-related feature scope. Run /gbm.architecture to document data model boundaries."`
   and continue (non-blocking).
3. **Freshness metadata**: If `.architecture-meta.yaml` is absent in all architecture directories, emit:
   `"⚠️ .architecture-meta.yaml missing — architecture freshness unknown. Run /gbm.architecture to establish a baseline."`
   and continue (non-blocking).
4. **Conditional diagram coverage**: if `.architecture-meta.yaml` lists `flow-diagrams.md` or `dependency-graph.md` but either file is missing in all architecture directories, emit:
   `"⚠️ Diagram artifacts listed in .architecture-meta.yaml are missing. Re-run /gbm.architecture for consistent architectural evidence."`
   and continue (non-blocking).

---

## Skill: Architecture Discovery

Purpose: produce a concise, feature-scoped architectural baseline from existing docs for use by `/gbm.analyze` consistency checks.

### Three-pass process

**Pass 1: Discover**
- Load and scan architecture docs from context table above.
- Identify architectural style, module map, layer boundaries, and integration points relevant to the current feature.
- Extract data model boundaries from `data-architecture.md` (entities, relationships, ownership, and data flow) when present.
- Flag any docs that appear stale (code structure contradicts documented architecture).

**Pass 2: Critique**
- Identify layer violations, missing boundary definitions, or unclear ownership relevant to the feature scope.
- Note high-risk coupling or integration points for the planned changes.
- Flag data contract risks: schema ownership ambiguity, cross-layer entity leakage, and cache consistency hazards.
- Check `.architecture-meta.yaml` freshness timestamp if present; warn if stale.

**Pass 3: Summarize**
- Produce a structured summary in the command response only (no file writes).
- Structure: Style | Key Modules | Boundaries | Integration Points | Constraints | Feature-Relevant Risks.
- Include `file:line` evidence for each boundary or constraint claim.

### Output contract

Return:
- `Architecture Snapshot` (concise, feature-scoped)
- `Boundary and Coupling Findings` (severity-tagged)
- `Data Model and Contract Findings` (entity/data-flow constraints and risks)
- `Integration Risk Notes` (high-risk dependencies and failure points)
- `Freshness Notes` (meta present/missing, stale signals)

### Discovery rules

- Never fabricate architecture. Every claim must have a `file:line` evidence pointer.
- Mark uncertain claims as `[INFERRED]` with the inference basis.
- Do not create, update, or delete files as part of this skill.
- Scope analysis to what is relevant to the current feature.

---

## When to Use

| Situation | Use this skill? | Why |
|-----------|----------------|-----|
| `/gbm.analyze` runs before consistency checks | **Yes** — primary invocation path | Extracts feature-scoped architectural baseline for downstream validation |
| Standalone analysis of architecture before planning | **Yes** — user-invocable | Provides read-only architectural snapshot without modifying anything |
| Architecture docs are missing or incomplete | **No** — run `/gbm.architecture` first | This skill reads existing docs; it cannot generate them |
| Need to update or generate architecture documentation | **No** — use `/gbm.architecture` | Discovery is read-only; it never writes files |
| Investigating a production incident's architectural cause | **Yes** — standalone | Can identify coupling risks and boundary weaknesses relevant to the incident scope |

---

## Anti-Rationalization Table

| Rationalization | Reality |
|----------------|---------|
| "Architecture docs are up to date enough" | If 20+ source files changed since last generation, the docs are stale. Check `.architecture-meta.yaml` timestamp against recent commits. |
| "This change doesn't affect architecture" | Every change crossing a module boundary affects architecture. If the feature touches files in more than one component directory, discovery applies. |
| "We already know the architecture — no need to discover" | Knowledge in developers' heads is not discoverable by agents. Discovery extracts machine-readable boundaries from docs, not from memory. |
| "The architecture is simple — just a monolith" | Monoliths have internal module boundaries, layering rules, and data ownership patterns. Discovery surfaces these even when not formally documented as microservices. |
| "Discovery will slow down the workflow" | A 2-minute discovery pass prevents hours of debugging boundary violations during implementation. |

---

## Red Flags

Watch for these signals that indicate discovery is being bypassed or producing low-quality output:

- **Missing prerequisite docs**: If the prerequisite check emits `FAIL` but the workflow continues, the downstream consistency checks have no baseline.
- **All claims marked `[INFERRED]`**: If every boundary is inferred rather than cited from docs, the architecture documentation is insufficient — escalate to `/gbm.architecture`.
- **Empty or trivial Architecture Snapshot**: A feature touching multiple modules should produce a non-trivial boundary map. If the snapshot is nearly empty, the docs likely lack detail.
- **Stale `.architecture-meta.yaml`**: Timestamp older than 30 days on an active codebase means the discovery baseline has drifted from reality.
- **FEATURE_DIR unresolved warning ignored**: Reduced scope confidence means discovery may miss feature-specific boundaries and coupling risks.
- **No Integration Risk Notes on a feature with external dependencies**: If the feature calls external APIs or services and discovery reports zero integration risks, the docs likely lack integration landscape detail.

---

## Verification / Exit Criteria

The skill execution is complete when ALL of the following are true:

1. **Prerequisite check completed**: All 4 prerequisite steps executed; any emitted warnings are included in the output.
2. **Three-pass process completed**: Discover, Critique, and Summarize passes all executed in order.
3. **Architecture Snapshot produced**: Structured summary with Style, Key Modules, Boundaries, Integration Points, Constraints, and Feature-Relevant Risks — all with `file:line` evidence.
4. **All output sections present**: Architecture Snapshot, Boundary and Coupling Findings, Data Model and Contract Findings, Integration Risk Notes, and Freshness Notes — all included in the response.
5. **Evidence citations verified**: Every boundary or constraint claim has a `file:line` pointer or is explicitly marked `[INFERRED]`.
6. **No files mutated**: Zero files created, updated, or deleted during execution.
