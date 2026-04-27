---
name: gbm-validate-constitution
description: >
  LLM-based constitutional compliance analysis. Complements validate-constitution.sh
  by checking semantic adherence beyond pattern matching.
  Invoked by /gbm.validate-constitution (Step 2.5) ONLY.
  NOT invoked by /gbm.architecture (different scope).
user-invocable: true
estimated_token_cost: 2000
allowed-tools:
  - Read
  - Glob
  - Grep
---

## GoBuildMe Context

> **Role**: Constitutional compliance validator for `/gbm.validate-constitution`.
> Checks semantic adherence to constitutional principles that grep-based validation cannot catch.
> Analysis-only skill: validation results are consumed by the calling command.

**Path resolution:**
- Use preflight-resolved `CONSTITUTION_PATH` and `GBM_ROOT`.

Load before executing:

| Resource | Path | Required |
|----------|------|----------|
| Constitution | `$CONSTITUTION_PATH` | Required |
| Codebase root | `$GBM_ROOT` or `$SOURCE_ROOT` | Required |

---

## Skill: Constitutional Compliance Analysis

Purpose: Verify that the codebase semantically adheres to constitutional principles beyond what pattern-matching can catch.

### Prerequisite checks

1. Constitution must exist at `$CONSTITUTION_PATH`. If missing, emit:
   `"Error: Constitution not found. Run /gbm.constitution first."` and stop.

### Validation process

**1. Parse constitutional principles**
- Extract all `<!-- PRINCIPLE: ... -->` markers and their associated content.
- For each principle, identify the MUST/SHOULD/NEVER normative statements.

**2. Semantic compliance scan**
- For each principle with normative statements, scan codebase for semantic compliance or violations that grep cannot catch.
- Examples:
  - "API endpoints must be idempotent" -- requires understanding intent, not just regex
  - "All data access through repository layer" -- requires understanding call hierarchy
  - "No direct database coupling between services" -- requires understanding service boundaries
- Use scoped Grep/Glob (D10 search efficiency) for targeted file discovery.
- Read relevant code sections with offset for evidence.

**3. Per-principle assessment**
- For each principle: COMPLIANT / VIOLATION / PARTIAL / UNABLE-TO-VERIFY
- Evidence: `file:line` references for each finding

### Output contract

Return structured text in command response only:
- Per-principle status with evidence
- Summary: principles compliant / total

Ends with `## Validation Summary` (D9).

**MUST NOT create, update, or delete files.**

### Self-Validation (D9 -- MANDATORY before returning)

Run verify-fix loop (max 3 iterations):

**Tier 1 (deterministic):**
- For each `<!-- PRINCIPLE: ... -->` marker: verify it exists in the constitution file via Grep. Skip if not found.
- For each `file:line` evidence citation: verify file exists and line range resolves.

**Tier 2 (structural):**
- Principle coverage: count principles with markers vs checked. Unchecked = `[PRINCIPLE-NOT-VALIDATED: <id>]`.
- Evidence depth: principles with only 1 evidence point get `[SHALLOW-EVIDENCE]` warning.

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
| `/gbm.validate-constitution` needs semantic compliance analysis | This skill runs as Step 2.5 |
| Constitution has PRINCIPLE markers that need codebase-level verification | Run this skill for semantic adherence checks |
| grep-based validation passed but deeper compliance is uncertain | Run this skill to catch violations pattern matching misses |

## Anti-Rationalization Table

| Excuse | Rebuttal |
|--------|----------|
| "Validation is overhead" | Validation catches drift before it becomes a production bug. |
| "The script validator already covers this" | The script checks pattern-matching markers; this skill checks semantic adherence to MUST/SHOULD/NEVER statements. |
| "Our principles are simple enough to verify manually" | Principles like 'all data access through repository layer' require understanding call hierarchy, not just grep. |
| "Constitution compliance is a one-time check" | Codebases evolve; new code can violate principles that were previously compliant. |

## Red Flags

- Principles with VIOLATION or PARTIAL status that are not acknowledged.
- Principles with only one evidence point (`[SHALLOW-EVIDENCE]` warning).
- PRINCIPLE markers in the constitution that were not validated (`[PRINCIPLE-NOT-VALIDATED]`).
- Running this skill without the constitution file present.

## Verification / Exit Criteria

- All PRINCIPLE markers in the constitution are evaluated.
- Each principle has a status: COMPLIANT, VIOLATION, PARTIAL, or UNABLE-TO-VERIFY.
- Evidence citations (`file:line`) resolve to real files and line ranges.
- Validation Summary reports principles compliant vs total.
- No VIOLATION status is left unacknowledged.
