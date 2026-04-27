---
name: gbm-code-simplification
description: >
  Reference guidance for simplifying code after implementation. Covers removing
  unnecessary abstractions, flattening deep nesting, eliminating dead code,
  and preferring explicit over clever. Classification: reference. Loaded during
  /gbm.implement and /gbm.review as a discipline reference, not an automated
  tool. Non-mutating: does not create, update, or delete files.
user-invocable: false
allowed-tools:
  - Read
  - Glob
  - Grep
---

## GoBuildMe Context

> **Role**: Reference guide for code simplification discipline during implement and review.
> Provides patterns for reducing complexity after initial implementation.
> Classification: **reference** -- a discipline checklist, not an automated refactoring tool.

**Path resolution (workspace-aware):**
- Use preflight-resolved variables when available: `GBM_ROOT`, `ARCHITECTURE_DIRS`, `CONSTITUTION_PATH`, `FEATURE_DIR`.
- Architecture search order is module-level then root-level via `ARCHITECTURE_DIRS`.
- Fall back to nearest `.gobuildme/` only when preflight variables are unavailable.

Load before executing (skip silently if not found):

| Resource | Path |
|----------|------|
| Constitution | `$CONSTITUTION_PATH` |
| Grounding context | `<arch_dir>/grounding-context.md` |
| Feature spec | `$FEATURE_DIR/spec.md` |
| Feature scope | `$FEATURE_DIR/scope.json` |
| Feature patterns | `$FEATURE_DIR/patterns.md` |

---

## Skill: Code Simplification Guidance

Purpose: After implementation is functionally correct, apply simplification discipline to reduce accidental complexity before review.

### Core Principles

1. **Explicit over clever**: Code should be readable at first glance. If a construct requires a comment to explain what it does (not why), it is too clever.
2. **Flat over nested**: Prefer early returns, guard clauses, and extraction over deep indentation. Three levels of nesting is a signal; four is a problem.
3. **Concrete over abstract**: Do not introduce an interface, base class, or factory until there are at least two concrete consumers. One implementation behind an abstraction is premature.
4. **Less over more**: The best code is code that does not exist. Remove dead code, unused imports, unreachable branches, and vestigial parameters.

### Simplification Checklist

Apply after implementation is functionally complete and tests pass:

**Remove unnecessary abstractions**
- Interfaces/protocols with exactly one implementation and no documented extension plan.
- Base classes that exist only to "share" a single method. Prefer composition or a plain function.
- Factory functions that construct exactly one type. Use the constructor directly.
- Adapter/wrapper classes that pass through every call without transformation.

**Flatten deep nesting**
- Convert nested `if/else` chains to early-return guard clauses.
- Extract deeply nested loops into named functions with clear inputs and outputs.
- Replace callback pyramids with async/await or pipeline patterns where the language supports them.
- Use `match`/`switch` with exhaustive cases instead of chained `elif`/`else if`.

**Eliminate dead code**
- Remove commented-out code blocks. Version control is the history mechanism.
- Remove unused imports, variables, functions, and classes. Lint tools catch most; verify the rest manually.
- Remove unreachable branches (conditions that are always true/false given the type system or caller contracts).
- Remove TODO/FIXME comments that reference completed work.

**Prefer explicit over clever**
- Replace single-use comprehensions/lambdas with named functions when the logic is non-trivial.
- Spell out boolean conditions instead of relying on truthy/falsy coercion where the language allows ambiguity.
- Use named constants instead of magic numbers and string literals.
- Write explicit loop bodies instead of chaining four or more functional operations (map, filter, reduce, flatMap).

**Reduce parameter counts**
- Functions with more than three parameters: group related parameters into a typed structure.
- Boolean flag parameters: split into two clearly named functions instead of one function with a mode flag.
- Optional parameters with defaults that are almost always overridden: make them required.

### Simplification vs. Refactoring

This skill is about **simplification**, not refactoring. The distinction:

| Simplification | Refactoring |
|---------------|-------------|
| Removes unnecessary complexity from new code | Restructures existing code for better design |
| Applied immediately after implementation | Planned as a separate task |
| Does not change external behavior or interfaces | May change interfaces and require consumer updates |
| Small, localized changes | May span multiple modules |
| No new abstractions introduced | May introduce new patterns or layers |

If a simplification opportunity would require changing public interfaces or touching code outside the current feature scope, it is a refactoring candidate -- log it and move on.

---

## When to Use

- After `/gbm.implement` produces functionally correct code and tests pass.
- During `/gbm.review` when reviewing implementation for maintainability.
- When code review findings include "unnecessary abstraction" or "excessive complexity" feedback.
- When the AI slop detection pass flags over-abstraction, boilerplate proliferation, or spurious complexity.

## Anti-Rationalization Table

| Temptation | Why it fails |
|------------|-------------|
| "We might need this abstraction later" | YAGNI. Add it when there is a second consumer, not before. |
| "The factory makes testing easier" | A constructor with dependency injection is equally testable and simpler. |
| "This comprehension is more Pythonic/idiomatic" | Readability beats idiom when the comprehension spans three lines with conditionals. |
| "Keeping dead code as a reference" | Git history preserves everything. Dead code in the working tree misleads readers. |
| "The nesting is fine, it is only four levels" | Four levels means readers must hold four conditions in working memory simultaneously. |
| "I will simplify it in a follow-up" | Follow-ups rarely happen. Simplify now while the context is fresh. |

## Red Flags

- New interfaces or abstract base classes with exactly one implementation.
- Functions with more than five parameters and no grouping structure.
- Nesting depth exceeding three levels in new code.
- Commented-out code blocks committed alongside active code.
- Single-use helper functions that obscure rather than clarify (the helper name does not improve understanding).
- Boolean flag parameters that change function behavior in non-obvious ways.

## Verification / Exit Criteria

This is a reference skill. There is no completion gate or verification matrix entry. The skill has served its purpose when:

1. Implementation code has been reviewed against the simplification checklist.
2. No unnecessary abstractions, dead code, or excessive nesting remain in new code.
3. Code reads clearly without requiring comments to explain what it does.

## Non-Mutation Contract

Do not create, update, or delete files as part of this skill.

Simplification guidance only. When code changes are needed, they are made by the agent operating under `/gbm.implement` or `/gbm.review`, not by this skill directly.
