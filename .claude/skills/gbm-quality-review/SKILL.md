---
name: gbm-quality-review
description: >
  Code quality and maintainability review for GoBuildMe projects. Evaluates
  complexity, cohesion, duplication, dead code, testability, and design pattern
  correctness. Applies cognitive complexity and maintainability index thresholds,
  detects Law of Demeter violations and feature envy, and flags AI slop indicators.
  Invoked by /gbm.review as the overall quality gate against all artifacts.
  Complements security and code reviews with a focus on long-term maintainability.
user-invocable: false
allowed-tools:
  - Read
  - Glob
  - Grep
---

## GoBuildMe Context

> **Role**: Overall quality gate for `/gbm.review`.
> Runs against all artifacts: `spec.md`, `plan.md`, `tasks.md`, and implementation files in scope.
> Findings surface in the review report. Analysis-only: `/gbm.review` persists review artifacts.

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
| Security architecture | `<arch_dir>/security-architecture.md` |
| Component architecture | `<arch_dir>/component-architecture.md` |
| Integration landscape | `<arch_dir>/integration-landscape.md` |
| Data architecture | `<arch_dir>/data-architecture.md` |
| Flow diagrams | `<arch_dir>/flow-diagrams.md` |
| Dependency graph | `<arch_dir>/dependency-graph.md` |
| Module architecture (monorepo) | `<arch_dir>/module-architecture/*.md` |
| Architecture summary | `<arch_dir>/architecture-summary.md` |
| Grounding context | `<arch_dir>/grounding-context.md` |
| Lessons learned | `<arch_dir>/lessons-learned.md` |
| Feature request | `$FEATURE_DIR/request.md` |
| Feature spec | `$FEATURE_DIR/spec.md` |
| Feature plan | `$FEATURE_DIR/plan.md` |
| Feature tasks | `$FEATURE_DIR/tasks.md` |
| Feature scope | `$FEATURE_DIR/scope.json` |
| Feature patterns | `$FEATURE_DIR/patterns.md` |
| Locked decisions | `$FEATURE_DIR/decisions.md` |
| Verification matrix | `$FEATURE_DIR/verification/verification-matrix.json` |
| Feature architecture context | `$FEATURE_DIR/docs/technical/architecture/feature-context.md` |

**Feature dir resolution**: Use preflight-provided `FEATURE_DIR` when available. Otherwise read `Feature directory:` from session-state.md. If unresolved, emit:
`"⚠️ FEATURE_DIR unresolved — review scope confidence is reduced."`
and continue (non-blocking).

---

## Skill: Quality Review

Purpose: identify maintainability risks that reduce velocity in subsequent work.

### Prerequisite checks

1. If `$FEATURE_DIR/scope.json` is missing, emit:
   `"⚠️ scope.json missing — reviewing feature-related implementation files with reduced scope precision."`
   and continue (non-blocking).
2. If `$FEATURE_DIR/verification/verification-matrix.json` is missing, emit:
   `"⚠️ verification-matrix.json missing — AC traceability confidence is reduced."`
   and continue (non-blocking).

### Review dimensions

**1. Complexity**
- **Cyclomatic complexity > 10**: flag for decomposition (count decision points: `if`, `else if`, `for`, `while`, `case`, `catch`, `&&`, `||`, ternary)
- **Cognitive complexity > 15** (SonarQube model): structural nesting adds more than linear branching — deeply nested `if`s inside loops inside try/catch score higher than flat chains; flag any function above 15
- **Deeply nested conditionals (> 3 levels)**: prefer early returns, guard clauses, or extracted helper functions
- **Long parameter lists (> 5 parameters)**: suggest a parameter object or configuration struct
- **Maintainability Index < 20**: `MI = 171 - 5.2 * ln(Halstead Volume) - 0.23 * Cyclomatic Complexity - 16.2 * ln(Lines of Code)`; below 20 is "difficult to maintain"

**2. Cohesion**
- Each module/class has a single clear responsibility
- No "god object" or "utility dump" patterns
- Related functions are co-located
- **LCOM4 > 1** (Lack of Cohesion of Methods): a class whose methods access disjoint sets of instance variables likely contains two unrelated responsibilities — flag for split
- **Coupling Between Objects (CBO) > 14**: classes with more than 14 outgoing dependencies are strong fault predictors; flag for interface injection or decomposition

**3. Duplication (DRY)**
- Identical or near-identical code blocks (> 5 lines)
- Duplicated business logic across services
- Inline constants that should be named
- Near-duplicate functions with > 40% shared logic (additive-only implementation — see AI Slop dimension)

**4. Dead code**
- Unused imports, functions, variables
- Commented-out code blocks (flag for deletion or explanation)
- Unreachable code paths
- Methods/classes with zero callers at introduction time (speculative abstraction)

**5. Testability**
- Pure functions preferred over side-effectful ones where possible
- Dependencies are injectable (no hardwired singletons in business logic)
- Test boundaries are clear (what is mocked vs. real)
- **Mutation score consideration**: AI-generated test suites often have near-zero mutation scores — if tests only assert on output shape (not values), or if expected values are hardcoded copies of implementation output, flag for revision
- **Response Coupling (RFC) > 50**: a class/module that can trigger more than 50 distinct methods (its own + transitively called) is difficult to test in isolation — flag for decomposition

**6. Acceptance criteria coverage and traceability**
- Every acceptance criterion in `spec.md` maps to at least one test or explicit manual-verification note.
- `verification-matrix.json` entries align with AC IDs in `spec.md` (no missing ACs, no orphan AC IDs).
- For ACs marked `passes: true`, `verification_evidence` is present and references concrete test output or manual validation notes.
- Flag gaps as quality findings because incomplete AC coverage or missing evidence weakens merge confidence.

**7. Naming and readability**
- Names are descriptive and self-documenting
- Abbreviations are consistent with project conventions
- Complex logic has explanatory comments (not paraphrasing — explaining "why")
- No naming inflation: avoid overly long or committee-style names (`AbstractBaseUserEntityServiceFactory`)

**8. Object interaction quality**
- **Law of Demeter**: a method should only call methods on (a) itself, (b) its direct fields, (c) its parameters, (d) objects it creates locally — count the dots: more than one level of chaining (`a.getB().getC().doSomething()`) is a violation; flag long chains
- **Feature Envy**: a method that accesses data from another class more than its own class's data — the method likely belongs in the other class; flag and suggest relocation
- **Inappropriate Intimacy**: two classes that mutually access each other's private state (circular dependency smell); flag for redesign
- **Separation of concerns**: business logic must not appear in API handlers/controllers; domain entities must not contain infrastructure imports; infrastructure concerns must be isolated behind abstractions

**9. Design pattern correctness**
- Named design patterns (Strategy, Factory, Repository, Observer, Command, Builder) are applied correctly per GoF intent
- No misapplied patterns: e.g., a "Factory" that conditionally applies business logic is not a factory
- Patterns are not over-applied: if a simple function serves the purpose, a pattern is not warranted
- Pattern application is consistent across the codebase: if Repository is used elsewhere, new data-access code follows the same shape
- **Distributed monolith signal**: microservices that share a database, share a deploy unit, or synchronously call each other for every user request — benefits of distribution without decoupling; flag when detected

**10. AI slop indicators** (flag but do not block on LOW)
- Generated boilerplate with trivial variation (copy-paste structures that differ only in type names)
- Methods/classes with no callers at introduction time (speculative abstraction)
- Comment-to-code ratio abnormally high with low-information comments (docstring-to-logic ratio > 3:1)
- Excessive try/catch nesting for errors that cannot occur in the current call path
- **Tautological tests**: expected value in assertion is computed by the same function under test — proves only that the function returns the same thing twice
- **Symmetric exception swallowing**: catch blocks that log and return `None`/`null`/`""` for all exception types regardless of recoverability
- **Context window style drift**: two clearly different coding styles in the same file (indentation, naming conventions, comment style) — indicates unreviewed patching
- **Phantom edge cases**: unreachable guard clauses or error paths that cannot fire given the type system or caller contracts — fabricated defensiveness with zero test value
- **Abstraction leak**: infrastructure types (ORM entities, HTTP request objects, raw SQL rows) appearing in domain layer or service layer signatures — violates separation of concerns

### Output format

Group findings by dimension. For each finding:
```
[SEVERITY] Dimension: <name>
File: <path>:<line>
Finding: <description>
Recommendation: <specific improvement>
```

Severities: HIGH | MEDIUM | LOW (no CRITICAL in quality review)

Return in command response only:
- `QUALITY_REVIEW: PASS | NEEDS_ATTENTION`
- `Findings` (grouped by dimension, severity-tagged)
- `Scope and Coverage Notes` (scope precision, missing-context impacts)

### Gate note

This skill performs analysis only. `/gbm.review` is responsible for aggregating findings from all review skills and persisting `review-summary.md` and `review-details.md`.

---

## When to Use

| Situation | Use this skill? | Why |
|-----------|----------------|-----|
| `/gbm.review` runs the review phase (full mode) | **Yes** — primary invocation path | Required quality gate for full-mode review |
| `gbm-comprehensive-review` runs in standalone fresh mode | **Yes** — dispatched by orchestrator | Fills the quality review gap when `/gbm.review` is not running it separately |
| Quick bug fix with a single file change | **Depends** — if the file has known complexity | Even single-file changes can introduce complexity, duplication, or dead code |
| Pre-implementation planning | **No** — use `/gbm.analyze` | This skill reviews implemented code and artifacts, not plans |
| Security-focused review only | **No** — use `gbm-security-review` | Quality review focuses on maintainability, not security vulnerabilities |

---

## Anti-Rationalization Table

| Rationalization | Reality |
|----------------|---------|
| "The code works — quality doesn't matter right now" | Working code with cyclomatic complexity > 10 and LCOM4 > 1 is a velocity tax on every future change. Quality debt compounds. |
| "We'll refactor later" | Refactoring tickets have the lowest completion rate in any backlog. If the quality issue is visible now, it is cheapest to fix now. |
| "The duplication is only 5 lines — not worth abstracting" | Five duplicated lines across 3 files is 15 lines of synchronized maintenance. The DRY threshold exists for a reason. |
| "AI-generated code passed all tests" | AI-generated test suites often have near-zero mutation scores. Tests that only assert on output shape (not values) prove nothing. Check for tautological tests. |
| "The complexity is inherent to the domain" | Genuine domain complexity is rare. Most high-complexity functions can be decomposed with early returns, guard clauses, or extracted helpers. If cyclomatic complexity > 10, decomposition is almost always possible. |

---

## Red Flags

Watch for these signals that indicate the quality review is being bypassed or producing low-quality output:

- **Zero findings on a 500+ line changeset**: Large changesets without any quality findings suggest the review was superficial.
- **All findings are LOW severity**: If the changeset introduces new classes, modules, or significant logic and all findings are LOW, the review likely missed complexity and cohesion issues.
- **AC traceability section empty**: If `spec.md` has acceptance criteria and `verification-matrix.json` exists, the traceability check should produce findings or explicit confirmation of coverage.
- **No AI slop indicators checked**: On AI-assisted codebases, the AI slop dimension should always be evaluated. Zero findings is acceptable; skipping the dimension is not.
- **Complexity metrics not calculated**: If the review mentions complexity but does not cite specific cyclomatic or cognitive complexity numbers, the analysis is qualitative, not quantitative.
- **scope.json missing warning ignored**: Without scope.json, the review may miss files that are part of the feature — this reduces coverage confidence.

---

## Verification / Exit Criteria

The skill execution is complete when ALL of the following are true:

1. **Prerequisite checks completed**: Missing `scope.json` and `verification-matrix.json` warnings emitted if applicable.
2. **All 10 review dimensions evaluated**: Complexity, Cohesion, Duplication, Dead Code, Testability, AC Coverage, Naming/Readability, Object Interaction Quality, Design Pattern Correctness, and AI Slop Indicators — all checked.
3. **Every finding has required structure**: Severity, Dimension, File (with line number), Finding description, and Recommendation — all present per finding.
4. **Findings grouped by dimension**: Output organized by review dimension, not by file or severity alone.
5. **Gate status determined**: `QUALITY_REVIEW: PASS | NEEDS_ATTENTION` based on findings (no CRITICAL severity in quality review; orchestrator handles escalation).
6. **Output contract satisfied**: Gate status, Findings (grouped by dimension), and Scope and Coverage Notes — all present in the response.
7. **No files mutated**: Zero files created, updated, or deleted during execution.
