---
name: gbm-architecture-review
description: >
  Validates planned implementation decisions against documented architecture
  boundaries, module contracts, and layering rules. Invoked by /gbm.analyze
  after gbm-architecture-discovery to produce a PASS/WARN/FAIL conformance
  report. Not user-invocable; surfaces findings as CRITICAL items in the
  /gbm.analyze output.
user-invocable: false
allowed-tools:
  - Read
  - Glob
  - Grep
---

## GoBuildMe Context

> **Role**: Architectural conformance validator for `/gbm.analyze`.
> Runs after `gbm-architecture-discovery`. Does NOT generate or update architecture artifacts.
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
| Technology stack | `<arch_dir>/technology-stack.md` |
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
| Feature architecture context | `$FEATURE_DIR/docs/technical/architecture/feature-context.md` |
| Feature architecture impact | `$FEATURE_DIR/docs/technical/architecture/impact-analysis.md` |
| Feature architecture decisions | `$FEATURE_DIR/docs/technical/architecture/decisions.md` |
| Feature spec | `$FEATURE_DIR/spec.md` |
| Feature plan | `$FEATURE_DIR/plan.md` |
| Feature tasks | `$FEATURE_DIR/tasks.md` |

**Feature dir resolution**: Use preflight-provided `FEATURE_DIR` when available. Otherwise read `Feature directory:` from session-state.md. If unresolved, emit:
`"⚠️ FEATURE_DIR unresolved — architecture review scope confidence is reduced."`
and continue (non-blocking).

---

## Prerequisite Check (MANDATORY — do this first)

1. **Required architecture docs**: find at least one architecture directory in `ARCHITECTURE_DIRS` with all required files:
   - `system-analysis.md`
   - `technology-stack.md`
   - `security-architecture.md`
   - `component-architecture.md`
   - `integration-landscape.md`
   If not found, emit `"❌ Architecture documentation incomplete. Run /gbm.architecture first."` and return `FAIL`.
2. **Data architecture relevance check**: if current feature touches persistence, entities, migrations, schema, caching, or API payload contracts and `data-architecture.md` is absent in all architecture directories, emit:
   `"⚠️ data-architecture.md missing for data-related feature scope. Run /gbm.architecture to document data model boundaries."`
   and continue (non-blocking).
3. **Freshness metadata**: If `.architecture-meta.yaml` is absent in all architecture directories, emit:
   `"⚠️ .architecture-meta.yaml missing — architecture freshness unknown."`
   and continue (non-blocking).
4. **Conditional diagram coverage**: if `.architecture-meta.yaml` lists `flow-diagrams.md` or `dependency-graph.md` but either file is missing in all architecture directories, emit:
   `"⚠️ Diagram artifacts listed in .architecture-meta.yaml are missing. Re-run /gbm.architecture for consistent architectural evidence."`
   and continue (non-blocking).
5. **Feature architecture context check**: if on a feature branch and all of `feature-context.md`, `impact-analysis.md`, and `decisions.md` are missing under `$FEATURE_DIR/docs/technical/architecture/`, emit:
   `"⚠️ Feature architecture context missing. Run /gbm.architecture on this feature branch for feature-level boundary validation context."`
   and continue (non-blocking).

---

## Skill: Architecture Review

Purpose: detect boundary violations and contract mismatches in the planned implementation before code is written.

### Planned scope

Derive the set of files and modules in scope from `spec.md` acceptance criteria and `plan.md` implementation steps. Do not use git diff — this skill runs pre-implementation during `/gbm.analyze`.

### Checks

- **Boundary violations** — layer, module, or service crossing without an explicit contract in the architecture docs
- **Contract mismatches** — API, data, or event expectations that diverge from documented integration contracts
- **Dependency direction violations** — lower layers importing higher layers; circular dependencies
- **Data model conformance** — planned entity/schema/cache changes that violate documented ownership or access patterns in `data-architecture.md`
- **Technology constraint compliance** — planned changes that conflict with documented runtime/framework constraints in `technology-stack.md`
- **Security compliance** — planned changes that bypass controls documented in `security-architecture.md`
- **Call path and module conformance** — planned interactions that contradict `flow-diagrams.md`, `dependency-graph.md`, or monorepo module docs
- **Freshness alignment** — flag if `.architecture-meta.yaml` timestamp suggests docs predate recent major codebase changes

### Process

1. Establish boundary map from `component-architecture.md`, `integration-landscape.md`, and `module-architecture/*.md` (when present).
2. Map each planned file/module (from `spec.md` + `plan.md`) to layer, module, and data ownership boundaries.
3. For each planned interaction: check it against boundary map, data contracts (`data-architecture.md`), and documented call/dependency paths (`flow-diagrams.md`, `dependency-graph.md`) when present.
4. Validate stack and runtime constraints from `technology-stack.md`, plus security controls from `security-architecture.md`.
5. For each violation: record the spec/plan location (`spec.md:line` or `plan.md:line`), violated boundary/constraint, and severity (`CRITICAL` | `WARN`).
6. Assess overall conformance.

### Output contract

Return:
- Conformance status: `PASS` | `WARN` | `FAIL`
- List of violated boundaries/constraints with plan-level evidence
- Required mitigations for each `CRITICAL` violation
- Freshness and documentation coverage notes (missing meta/docs that reduce confidence)

`FAIL` or any `CRITICAL` finding surfaces in `/gbm.analyze` as a CRITICAL consistency issue.
`WARN` findings surface as advisory notes requiring explicit acceptance.

### Review rules

- Never fabricate boundaries. Every constraint claim must cite `file:line` evidence from architecture docs.
- Mark uncertain claims as `[INFERRED]` with the inference basis.
- Do not create, update, or delete files as part of this skill.
- Scope review to planned changes described in `spec.md` and `plan.md` only.

---

## When to Use

| Situation | Use this skill? | Why |
|-----------|----------------|-----|
| `/gbm.analyze` runs after `gbm-architecture-discovery` | **Yes** — primary invocation path | Validates planned implementation against documented architecture boundaries |
| Before implementing a feature that crosses module boundaries | **Yes** | Catches boundary violations before code is written |
| Architecture docs are missing or stale | **No** — run `/gbm.architecture` first | This skill validates against existing docs; it cannot generate them |
| Post-implementation code review | **No** — use `gbm-code-review` | This skill operates on planned changes (spec + plan), not written code |
| Greenfield project with no architecture baseline | **No** — run `/gbm.architecture` first | Nothing to validate against |

---

## Anti-Rationalization Table

| Rationalization | Reality |
|----------------|---------|
| "Architecture docs are up to date enough" | If 20+ source files changed since last generation, the docs are stale. Check `.architecture-meta.yaml` timestamp against recent commits. |
| "This change doesn't affect architecture" | Every change crossing a module boundary affects architecture. If the plan touches files in more than one component directory, architecture review applies. |
| "We already reviewed this in the last feature" | Architecture context drifts between features. Each feature gets its own conformance check against the current boundary map. |
| "The violation is minor — just one import across layers" | One cross-layer import creates a precedent. The next developer will copy the pattern. Flag it now. |
| "We'll fix the architecture docs after the feature ships" | Post-ship doc updates rarely happen. If the docs are wrong, the review will produce false positives — run `/gbm.architecture` first. |

---

## Red Flags

Watch for these signals that indicate the review is being bypassed or weakened:

- **Missing prerequisite docs**: If the prerequisite check emits `FAIL` but the workflow continues anyway, the gate is broken.
- **All findings marked `[INFERRED]`**: If every constraint is inferred rather than cited, the architecture docs are insufficient — escalate to `/gbm.architecture`.
- **Zero boundary violations on a cross-cutting feature**: A feature touching 5+ modules with zero violations is statistically unlikely — re-examine the boundary map.
- **Stale `.architecture-meta.yaml`**: Timestamp older than 30 days on an active codebase means the architecture baseline has drifted.
- **FEATURE_DIR unresolved warning ignored**: Reduced scope confidence means the review may miss feature-specific boundary violations.

---

## Verification / Exit Criteria

The skill execution is complete when ALL of the following are true:

1. **Prerequisite check completed**: All 5 prerequisite steps executed; any emitted warnings are included in the output.
2. **Boundary map established**: Component, integration, and module boundaries extracted from architecture docs with `file:line` citations.
3. **Every planned file mapped**: Each file/module from `spec.md` + `plan.md` is mapped to a layer, module, and data ownership boundary.
4. **All checks executed**: Boundary violations, contract mismatches, dependency direction, data model, technology constraints, security compliance, call path conformance, and freshness alignment — all 8 check categories evaluated.
5. **Output contract satisfied**: Conformance status (`PASS`/`WARN`/`FAIL`), violation list with evidence, required mitigations for CRITICALs, and freshness/coverage notes — all present in the response.
6. **No files mutated**: Zero files created, updated, or deleted during execution.
