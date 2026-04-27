---
name: gbm-validate-conventions
description: >
  LLM-based code convention analysis. Complements validate-conventions.sh by
  detecting naming inconsistencies, structural violations, and style deviations
  that linters miss. Invoked by /gbm.validate-conventions (Step 2.5).
user-invocable: true
estimated_token_cost: 2000
allowed-tools:
  - Read
  - Glob
  - Grep
---

## GoBuildMe Context

> **Role**: Convention compliance validator for `/gbm.validate-conventions`.
> Detects naming, structural, and style issues that linters cannot catch.
> Analysis-only skill: validation results are consumed by the calling command.

**Path resolution:**
- Use preflight-resolved `GBM_ROOT` and `ARCHITECTURE_DIRS`.

Load before executing:

| Resource | Path | Required |
|----------|------|----------|
| Grounding context | `<arch_dir>/grounding-context.md` | Recommended |
| Architecture summary | `<arch_dir>/architecture-summary.md` | Recommended |
| Dimension shard | `<arch_dir>/dimensions/29-naming-conventions.md` (D14) | Preferred |

---

## Skill: Convention Analysis

Purpose: Detect naming inconsistencies, structural violations, and style deviations that linters miss by understanding codebase conventions semantically.

### Prerequisite checks

1. Codebase must have source files. If empty, emit:
   `"Error: No source files found."` and stop.
2. Grounding context missing = warning (non-blocking). Convention analysis relies more heavily on codebase scanning when established conventions aren't documented.

### Validation process

**1. Naming conventions**
- Scan for variable, function, class, and file naming patterns.
- Cross-reference against grounding-context.md section l (Naming Conventions) or D14 shard if available.
- Flag inconsistencies: e.g., `UserService` vs `user_manager`, `get_user` vs `fetchUser`.

**2. Structural patterns**
- Directory layout and module organization.
- Layer conventions (controllers, services, repositories).
- File-per-concern vs multi-concern files.

**3. Error-handling patterns**
- Consistent error propagation style across modules.
- Cross-reference against grounding-context.md section g (Error Handling Philosophy) if available.

**4. Test patterns**
- Test file structure, fixture conventions, assertion style.
- Cross-reference against grounding-context.md section h (Testing Expectations) if available.

### Output contract

Return structured text in command response only:
- Naming violations with examples and `file:line` evidence
- Structural violations with evidence
- Error-handling inconsistencies
- Test pattern violations

Ends with `## Validation Summary` (D9).

**MUST NOT create, update, or delete files.**

### Self-Validation (D9 -- MANDATORY before returning)

Run verify-fix loop (max 3 iterations):

**Tier 1 (deterministic):**
- For each sample file cited: verify file exists via Glob.
- For each `file:line` citation: verify line range resolves via Read with offset.

**Tier 2 (structural):**
- Convention coverage: for each category (naming, structure, error handling, test patterns) confirm at least one finding. Unchecked = `[CATEGORY-NOT-VALIDATED]`.
- Sample size: if a finding is based on <3 file samples, mark `[SMALL-SAMPLE: <convention>]`.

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
| `/gbm.validate-conventions` needs semantic convention analysis | This skill runs as Step 2.5 |
| Linter passes but naming inconsistencies or structural violations persist | Run this skill for deeper convention checks |
| Grounding context defines conventions that need codebase-level verification | Run this skill to cross-reference documented vs actual patterns |
| New code introduces unfamiliar patterns | Run this skill to check consistency with established conventions |

## Anti-Rationalization Table

| Excuse | Rebuttal |
|--------|----------|
| "Validation is overhead" | Validation catches drift before it becomes a production bug. |
| "Linters catch everything" | Linters check syntax; this skill checks semantic naming consistency, structural patterns, and cross-module style coherence. |
| "Our naming is consistent enough" | Mixed patterns like `UserService` vs `user_manager` or `get_user` vs `fetchUser` confuse agents and developers. |
| "Convention docs are missing so this is pointless" | When documented conventions are absent, this skill scans the codebase to discover actual patterns and flag inconsistencies. |

## Red Flags

- Findings based on fewer than 3 file samples (`[SMALL-SAMPLE]` warning).
- Entire convention categories not validated (`[CATEGORY-NOT-VALIDATED]`).
- Naming patterns that mix paradigms (snake_case and camelCase in the same layer).
- Error handling styles that vary across modules without documented justification.

## Verification / Exit Criteria

- All four convention categories are evaluated: naming, structure, error handling, test patterns.
- Each finding has `file:line` evidence that resolves to real files and lines.
- Sample sizes are adequate (3+ files per finding).
- Validation Summary reports a gate status of PASS, WARN, or FAIL.
- No `[CATEGORY-NOT-VALIDATED]` warnings remain for categories with source files present.
