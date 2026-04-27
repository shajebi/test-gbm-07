---
name: gbm-design-document
description: >
  Design analysis aligned with codebase profile. Analyzes boundaries,
  data flows, interfaces, risks, and test strategy.
  Invoked by /gbm.design (Step 2.5) ONLY.
user-invocable: true
estimated_token_cost: 2500
allowed-tools:
  - Read
  - Glob
  - Grep
---

## GoBuildMe Context

> **Role**: Design analysis engine for `/gbm.design`.
> Analyzes the codebase profile and produces design analysis covering boundaries,
> data flows, interfaces, risks, and test strategy.
> Analysis-only skill: the calling command owns `$FEATURE_DIR/design.md` persistence.

**Path resolution:**
- Use preflight-resolved `GBM_ROOT`, `ARCHITECTURE_DIRS`, `FEATURE_DIR`.

Load before executing:

| Resource | Path | Required |
|----------|------|----------|
| Feature request | `$FEATURE_DIR/request.md` | Required |
| Feature spec | `$FEATURE_DIR/spec.md` | Recommended |
| Architecture summary | `<arch_dir>/architecture-summary.md` | Recommended |
| Architecture index | `<arch_dir>/architecture-index.json` | Recommended (D8) |
| Grounding context | `<arch_dir>/grounding-context.md` | Recommended |

---

## Skill: Design Analysis

Purpose: Produce a design analysis aligned with the codebase's existing architecture, covering boundaries, data flows, interfaces, risks, and test strategy.

### Prerequisite checks

1. Feature request must exist. If missing, emit:
   `"Error: request.md missing. Run /gbm.request first."` and stop.
2. Architecture docs missing = warning (non-blocking).

### Analysis process

**1. Load codebase profile**
- From architecture summary and grounding context, establish:
  - Existing component boundaries
  - Technology stack and framework conventions
  - Data flow patterns
  - Integration points

**2. Boundary analysis**
- Identify which existing boundaries the feature touches
- Identify any new boundaries the feature introduces
- Check against grounding-context.md section f (Boundaries & Invariants) via D14 shard if available

**3. Data flow mapping**
- Trace how data will flow through the system for this feature
- Identify data transformation points
- Map to existing data architecture patterns

**4. Interface definition**
- Define interfaces between components for this feature
- Specify concrete types/signatures (not vague descriptions)
- Check against existing interface contracts (integration-landscape.md)

**5. Risk assessment**
- Identify technical risks specific to this feature
- Cross-reference against known anti-patterns from grounding context
- Minimum 2 risks identified (less suggests shallow analysis)

**6. Test strategy**
- Map feature to test pyramid based on testing expectations (grounding-context.md section h)
- Identify what needs unit tests, integration tests, e2e tests
- Note mock boundaries based on project conventions

### Output contract

Return structured text in command response only:
- Boundary Analysis (touched + new)
- Data Flow (with component references)
- Interface Definitions (with types)
- Risk Assessment (with mitigation)
- Test Strategy (with test type mapping)

Ends with `## Validation Summary` (D9).

**MUST NOT create, update, or delete files.** The calling command owns `$FEATURE_DIR/design.md` persistence.

### Self-Validation (D9 -- MANDATORY before returning)

Run verify-fix loop (max 3 iterations):

**Tier 1 (deterministic):**
- For each referenced entity/component: verify it exists in architecture docs or codebase via Grep.
- For each `file:line` citation: verify file exists and line resolves.

**Tier 2 (structural):**
- Dimension coverage: required dimensions are boundaries, data flows, interfaces, risks, test strategy. Any missing = `[DIMENSION-MISSING: <name>]`.
- Risk depth: if <2 risks identified, append `[SHALLOW-RISK-ANALYSIS]`.
- Interface specificity: if interfaces lack concrete types, append `[VAGUE-INTERFACES]`.

## Validation Summary

- **Tier 1 checks**: N/N passed (M unfixable after 3 iterations)
- **Tier 1 fixes applied**: N
- **Tier 2 warnings**: (list)
- **Confidence**: HIGH=N, MEDIUM=N, LOW=N
- **Gate status**: PASS|WARN|FAIL

### Gate behavior

Analysis-only, no gate enforcement.

## When to Use

| Situation | Action |
|-----------|--------|
| `/gbm.design` needs design analysis for a feature | This skill runs as Step 2.5 |
| Feature request exists and design analysis is needed before planning | Run this skill to produce boundary, data flow, interface, risk, and test strategy analysis |
| Architecture docs are available and design needs alignment checking | Run this skill to verify design stays within existing architecture boundaries |

## Anti-Rationalization Table

| Excuse | Rebuttal |
|--------|----------|
| "We can design during implementation" | Design-during-implementation produces boundary violations and interface mismatches that are expensive to fix. |
| "The feature is simple enough" | Even simple features touch boundaries, introduce data flows, and need test strategy alignment. |
| "Architecture docs are missing so design analysis is useless" | Architecture docs missing is a warning, not a blocker; design analysis still identifies boundaries, risks, and interfaces from the codebase itself. |
| "Risk assessment is guesswork" | Risk assessment cross-references known anti-patterns from grounding context; fewer than 2 risks suggests shallow analysis. |

## Red Flags

- Design analysis with fewer than 2 risks identified (`[SHALLOW-RISK-ANALYSIS]`).
- Interfaces that lack concrete types or signatures (`[VAGUE-INTERFACES]`).
- Missing coverage of required dimensions: boundaries, data flows, interfaces, risks, test strategy (`[DIMENSION-MISSING]`).
- Referenced entities that do not exist in architecture docs or the codebase.
- Running this skill without a feature request (`request.md`).

## Verification / Exit Criteria

- All five required dimensions are covered: boundaries, data flows, interfaces, risks, test strategy.
- At least 2 risks are identified with mitigation strategies.
- Interfaces include concrete types and signatures.
- All referenced entities exist in architecture docs or the codebase.
- Evidence citations (`file:line`) resolve to real files and lines.
- Validation Summary ends with a gate status.
