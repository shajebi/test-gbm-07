---
name: gbm-validate-architecture-docs
description: >
  LLM-based architecture documentation quality and semantic validation.
  Validates generated architecture docs for completeness, internal consistency,
  boundary ownership clarity, and layer description accuracy. Complements
  validate-architecture.sh which checks structural/syntactic issues.
  Invoked by /gbm.validate-architecture (Step 2.5) and /gbm.architecture (Step 8.5).
  DISTINCT FROM gbm-architecture-review which validates planned changes against
  architecture boundaries (invoked by /gbm.analyze).
user-invocable: true
estimated_token_cost: 2000
allowed-tools:
  - Read
  - Glob
  - Grep
---

## GoBuildMe Context

> **Role**: Architecture documentation quality validator for `/gbm.validate-architecture` and `/gbm.architecture`.
> Validates the generated docs themselves, not code against docs.
> DISTINCT FROM `gbm-architecture-review` (existing) which validates planned implementation changes against architecture boundaries.
> Analysis-only skill: validation results are consumed by the calling command.

**Path resolution:**
- Use preflight-resolved `ARCHITECTURE_DIRS` for doc locations.
- Load all architecture docs that exist.

Load before executing:

| Resource | Path | Required |
|----------|------|----------|
| Component architecture | `<arch_dir>/component-architecture.md` | Required |
| System analysis | `<arch_dir>/system-analysis.md` | Required |
| Grounding context | `<arch_dir>/grounding-context.md` | Required |
| Data architecture | `<arch_dir>/data-architecture.md` | Recommended |
| Integration landscape | `<arch_dir>/integration-landscape.md` | Recommended |
| Technology stack | `<arch_dir>/technology-stack.md` | Recommended |

---

## Skill: Architecture Doc Validation

Purpose: Verify that architecture documentation is complete, internally consistent, and substantive enough to be useful to coding agents.

### Prerequisite checks

1. At least `component-architecture.md` and `system-analysis.md` must exist. If neither exists, emit:
   `"Error: No architecture docs found. Run /gbm.architecture first."` and stop.

### Validation process

**Pass 1 -- D11 Dimension coverage (structural completeness)**:

For existing codebases, check that ALL D11 dimension sections (dims 14-31) are present as headings:
- Check that present sections are not just placeholder HTML comments (must have substantive content)
- Specific minimums:
  - Boundaries & Invariants (dim 16): at least 3 NEVER/ALWAYS rules
  - Error Handling Philosophy (dim 17): at least 1 pattern described
  - Testing Expectations (dim 19): at least test pyramid shape stated
  - Key Abstractions (dim 15): at least 3 domain terms defined
- Severity:
  - Missing section on existing codebase: `[SECTION-MISSING: <dim>]` (MEDIUM)
  - Placeholder-only on existing codebase: `[PLACEHOLDER-ONLY: <dim>]` (LOW)
  - Below minimum substance: `[SHALLOW: <dim>]` (MEDIUM)

**Pass 2 -- Semantic quality**:

- **Doc completeness**: All components mentioned in system-analysis.md are documented in component-architecture.md
- **Internal consistency**: No contradictions between docs (e.g., system-analysis says "microservices" but component-architecture shows monolith structure)
- **Boundary ownership**: Every boundary has exactly one owner documented
- **Layer descriptions**: Accurate and non-overlapping
- **Coupling documentation**: Forbidden couplings listed in grounding-context.md

Return findings with severity (CRITICAL/HIGH/MEDIUM/LOW) and doc section references.

### Output contract

Return structured text in command response only:
- Pass 1 findings (dimension coverage)
- Pass 2 findings (semantic quality)
- Summary: dimensions validated / total

Ends with `## Validation Summary` (D9).

**MUST NOT create, update, or delete files.**

### Self-Validation (D9 -- MANDATORY before returning)

Run verify-fix loop (max 3 iterations):

**Tier 1 (deterministic):**
- For each `[SECTION-MISSING]` finding: Grep the doc file for the section heading to confirm it really is absent. If found (false positive): remove finding, re-check.
- For referenced component names: verify they exist in the doc via Grep.

**Tier 2 (structural):**
- Component coverage: count components in system-analysis.md vs validated in findings. If <80%, append `[INCOMPLETE-VALIDATION]`.

## Validation Summary

- **Tier 1 checks**: N/N passed (M unfixable after 3 iterations)
- **Tier 1 fixes applied**: N
- **Tier 2 warnings**: (list)
- **Confidence**: HIGH=N, MEDIUM=N, LOW=N
- **Gate status**: PASS|WARN|FAIL

### Gate behavior

Analysis-only, no gate enforcement. Findings are merged with script validation results by the calling command.

## When to Use

| Situation | Action |
|-----------|--------|
| `/gbm.validate-architecture` needs semantic doc quality checks | This skill runs as Step 2.5 |
| `/gbm.architecture` needs post-generation validation | This skill runs as Step 8.5 |
| Architecture docs exist but may have placeholder-only sections | Run this skill to detect shallow content |
| Components in system-analysis.md may not be documented | Run this skill to check component coverage |

## Anti-Rationalization Table

| Excuse | Rebuttal |
|--------|----------|
| "Validation is overhead" | Validation catches drift before it becomes a production bug. |
| "The script validator already checks this" | The script checks structural/syntactic issues; this skill checks semantic quality that grep cannot catch. |
| "Architecture docs are good enough" | Placeholder-only sections and missing boundaries give agents wrong context during implementation. |
| "We'll fix docs later" | Stale or incomplete architecture docs compound — every implementation that reads them inherits the gap. |

## Red Flags

- Architecture docs with `[SECTION-MISSING]` or `[PLACEHOLDER-ONLY]` findings on existing codebases.
- Components mentioned in system-analysis.md but absent from component-architecture.md.
- Contradictions between docs (e.g., "microservices" in one, monolith structure in another).
- Boundaries without exactly one owner documented.
- Skipping validation after `/gbm.architecture` regenerates docs.

## Verification / Exit Criteria

- All D11 dimension sections present with substantive content (no placeholder-only).
- All components from system-analysis.md are documented in component-architecture.md.
- No internal contradictions between architecture docs.
- Every boundary has exactly one owner.
- Validation Summary ends with a gate status of PASS or WARN (not FAIL for critical issues).
