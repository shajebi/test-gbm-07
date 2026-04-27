---
name: gbm-code-review
description: >
  Primary structured code review for GoBuildMe projects. Performs multi-pass
  review in priority order: security → correctness → performance →
  concurrency/reliability → API/service design → maintainability → AI slop →
  repo pattern enforcement. Findings-first output. Invoked by /gbm.review
  against implementation files in scope (from scope.json). Uses spec.md and
  verification-matrix.json to check AC coverage. Analysis-only: `/gbm.review`
  persists and aggregates review artifacts.
user-invocable: false
allowed-tools:
  - Read
  - Glob
  - Grep
---

## GoBuildMe Context

> **Role**: Implementation code reviewer for `/gbm.review`.
> Runs against files listed in `scope.json`. Findings surface in the review report.
> CRITICAL and HIGH findings block review approval.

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

**Feature dir resolution**: Use preflight-provided `FEATURE_DIR` when available. Otherwise read `Feature directory:` from session-state.md. If unresolved, emit:
`"⚠️ FEATURE_DIR unresolved — code review scope confidence is reduced."`
and continue (non-blocking).

---

## Skill: Code Review Analysis

Purpose: structured, findings-first code review that surfaces blockers before they reach the push gate.

### Prerequisite checks

1. If `$FEATURE_DIR/spec.md` is missing, emit:
   `"❌ spec.md missing. Run /gbm.specify before /gbm.review code review analysis."`
   and return `CODE_REVIEW: BLOCKED`.
2. If `$FEATURE_DIR/scope.json` is missing, emit:
   `"⚠️ scope.json missing — reviewing feature-related implementation files with reduced scope precision."`
   and continue (non-blocking).
3. If `$FEATURE_DIR/verification/verification-matrix.json` is missing, emit:
   `"⚠️ verification-matrix.json missing — AC implementation traceability confidence is reduced."`
   and continue (non-blocking).
4. If architecture docs are missing for an existing codebase, emit:
   `"⚠️ Architecture context missing or partial. Boundary and pattern checks may be incomplete; run /gbm.architecture for stronger context."`
   and continue (non-blocking).

### Review passes

**Pass 1: Security** (highest priority)
- Authentication and authorization checks on every endpoint/operation
- Secret/credential handling — no hardcoded secrets, no credentials in logs
- Input validation and injection risks (SQL, command, path traversal, template injection)
- Data exposure in logs, error messages, or API responses (fail closed, not open)
- Cryptography correctness (algorithm choice, key handling, IV/nonce uniqueness)
- CORS, CSP, rate limiting on auth and sensitive operations

**Pass 2: Correctness**
- Logic errors, off-by-one, null/undefined paths
- Error handling completeness (all failure paths handled, typed errors, no swallowed exceptions)
- Race conditions and concurrency issues (see Pass 4 for detailed concurrency checks)
- AC coverage — verify each spec.md AC has passing implementation evidence in verification-matrix.json

**Pass 3: Performance**
- N+1 query patterns
- Unbounded loops or recursion
- Missing caching where documented in architecture; cache invalidation strategy is explicit
- Memory leaks or resource cleanup (file handles, DB connections, goroutines, event listeners)
- Unnecessary serialization/deserialization in hot paths

**Pass 4: Concurrency & Reliability**
- **Check-then-act races**: flag any `if exists → create` or `if !locked → acquire` patterns without atomic primitives
- **Lock ordering**: flag code that acquires multiple locks — verify consistent ordering to prevent deadlocks
- **Idempotency**: operations that may be retried (API endpoints, queue consumers, event handlers) must be idempotent — flag mutations without idempotency keys or deduplication
- **Retry safety**: retried operations must not double-apply side effects (e.g., double-charge, double-insert) — flag missing idempotency checks in retry loops
- **Backward compatibility**: flag new required fields added to API request/response schemas (breaks existing callers); flag non-additive database schema changes without migration strategy
- **Observability correctness**: structured logs only (no raw `print`/`fmt.Println` in production paths); metric label cardinality must be bounded (no user IDs or request IDs as label values); distributed tracing context propagated across service boundaries
- **State machine validity**: for any entity with status/state fields, verify only documented transitions are possible; flag missing guard against illegal transitions

**Pass 5: API & Service Design**
- **Stateless services**: service layer must not store session state in memory between requests; request-scoped data (user ID, tenant ID, request ID) must be passed explicitly, not stored in instance variables or singletons
- **Separation of concerns**: no business logic in API handlers/controllers; no infrastructure code (DB queries, HTTP calls) in domain/service layer; domain entities must not import infrastructure types
- **API contract correctness**: correct HTTP status codes (201 for creation, 204 for no-content, 400 for validation errors, 422 for semantic errors, 409 for conflicts); request validation at the boundary before business logic
- **Service layer isolation**: services must not call repositories belonging to other domains directly — cross-domain data access must go through the owning service's API
- **DTO/entity boundary**: ORM/database entities must not leak to the API response layer; response shapes must use explicit DTOs or serializers
- **Error contract**: every public method/function must have an explicit error contract (what it throws/returns on failure, not just happy-path behavior)

**Pass 6: Maintainability**
- Code duplication (DRY violations — identical or near-identical blocks > 5 lines)
- Naming clarity (functions, variables, types — descriptive, consistent with project conventions)
- Comment completeness for non-obvious logic (explaining "why", not paraphrasing "what")
- Test coverage alignment with verification-matrix.json

**Pass 7: AI Slop Detection**

Flag each of the following when present:
- **Unnecessary verbosity**: functions/classes far larger than the task requires; logic that could be 3 lines is 30
- **Over-abstraction**: interfaces, adapters, or base classes with exactly one implementation and no documented extension plan
- **Boilerplate proliferation**: copy-paste structures with trivial variation (differ only in type names, field names, or string literals)
- **Excessive defensive coding**: null checks, try/catch, or guard clauses for scenarios that provably cannot occur in the current call path
- **Hollow comments**: comments that paraphrase code rather than explaining intent (`// increment i` instead of `// skip sentinel value`)
- **Spurious complexity**: GoF patterns (Strategy, Factory chain, Observer, Decorator) applied where a simple function or `if/else` would suffice
- **Unused flexibility**: generic parameters, config toggles, or extension points with zero callers at introduction time
- **Naming inflation**: overly long, redundant, or committee-style names (`AbstractBaseUserEntityServiceFactory`)
- **Cross-language idiom leakage**: using idioms from another language (e.g., `.push()` in Python, `var` in Go, `.forEach()` in Rust) — signals pasted or translated code without review
- **Docstring-to-logic ratio > 3:1**: when documentation lines far exceed code lines in a function, the function is either trivial (over-documented) or the doc is fabricated
- **Unsubstantiated maturity claims**: comments or docstrings claiming "thread-safe", "highly optimized", "production-ready", "battle-tested" without supporting implementation evidence
- **Additive-only implementation**: two near-duplicate functions (> 40% shared logic) where one should extend or replace the other, not coexist
- **Phantom edge cases**: guard clauses or error paths that cannot be reached given the type system or caller contracts — fabricated defensiveness
- **Context window style drift**: two different coding styles in the same file (e.g., different indentation conventions, naming conventions, or comment styles in the same module) — suggests code was patched without cohesion review
- **Tautological tests**: test assertions whose expected value is derived by calling the function under test (the test proves nothing)
- **Symmetric exception swallowing**: catch blocks that log and return `None`/`null`/`""` for every exception type, regardless of whether recovery is possible

**Pass 8: Repo Pattern Enforcement**
- Load `grounding-context.md` → identify established patterns the project must follow (e.g., Repository, Service Layer, DTO, command handler, event-driven updates)
- Load `patterns.md` (if present) → reuse candidates discovered for this feature
- For each new class/module: check that it uses the established structural pattern (repo → service → controller, etc.)
- Flag pattern divergence: new code that introduces a structural approach not already present in the codebase without explicit justification in plan.md
- Check design patterns are applied correctly when used: Repository must not leak DB concerns; Service layer must not call repositories of other domains directly
- Flag anti-patterns listed in `grounding-context.md` under "Non-Patterns (What NOT to Do)"
- For async side effects: if the repo uses event-driven updates (message queues, domain events), a new async operation must use the same mechanism — not an ad-hoc direct call

### Output format

For each finding:
```
[SEVERITY] Pass N: <category>
File: <path>:<line>
Finding: <description>
Required action: <fix or accept-with-rationale>
```

Severities: CRITICAL | HIGH | MEDIUM | LOW

CRITICAL and HIGH findings block review approval. MEDIUM and LOW are advisory.

Return in command response only:
- `CODE_REVIEW: PASS | NEEDS_ATTENTION | BLOCKED`
- `Blocking Findings` (CRITICAL/HIGH, grouped by pass)
- `Advisory Findings` (MEDIUM/LOW, grouped by pass)
- `Scope and Coverage Notes` (scope precision, AC traceability confidence, missing-context impacts)

### Gate note

This skill performs analysis only. `/gbm.review` is responsible for aggregating findings from all review skills and persisting `review-summary.md` and `review-details.md`.

## When to Use

**Positive triggers** — run this skill when:
- Implementation files have been added or modified as part of a feature or fix.
- `/gbm.review` is executing its review pipeline against in-scope files.
- A code change touches security-sensitive paths (auth, data access, API boundaries).
- New dependencies or patterns are introduced that diverge from grounding context.

**Negative exclusions** — do NOT run this skill when:
- Only documentation, config, or non-code files changed (no implementation to review).
- The change is a pure formatting/linting pass with zero logic changes.
- `/gbm.verify` is running (verification is a separate concern from code review).
- The feature is still in spec or plan phase with no implementation artifacts yet.

## Anti-Rationalization Table

| Excuse | Factual rebuttal |
|--------|-----------------|
| "Tests pass so code is correct." | Tests verify expected behavior. Code review catches unexpected behavior, design flaws, and maintenance burdens that tests were never written to detect. |
| "It is a small change, review is overkill." | Small changes in critical paths (auth, data mutation, error handling) carry outsized risk. Size does not correlate with impact. |
| "The AI wrote it, so it must be fine." | AI-generated code is especially prone to AI slop: gratuitous abstractions, unnecessary wrappers, over-commenting obvious code, premature generalization, and phantom edge cases. Review is the defense against accepting plausible-looking but flawed output. |
| "We will fix it in the next PR." | Deferred fixes accumulate as technical debt. The review gate exists to prevent known issues from merging. |
| "The pattern is the same as the existing code." | Existing code may itself contain unreviewed patterns. Each new instance is an opportunity to catch latent issues before they multiply. |
| "I already reviewed it myself." | Self-review has a well-documented blind spot: the author cannot see their own assumptions. Independent structured review catches what self-review misses. |

## Red Flags

Observable signs this skill is being bypassed or undermined:

1. **Review artifacts are empty or trivially short** — a review of multiple files that produces zero findings and no coverage notes is likely skipped, not clean.
2. **All findings are LOW severity** — downgrading real issues to advisory to avoid blocking is a rationalization pattern.
3. **PASS returned without loading architecture context** — skipping grounding-context.md and patterns.md means repo pattern enforcement (Pass 8) was not performed.
4. **No AI slop findings on AI-generated code** — statistically improbable; AI-generated code almost always exhibits at least one slop indicator.
5. **Review covers only happy-path files** — error handlers, edge-case modules, and infrastructure adapters are where bugs hide; reviewing only the main feature file is incomplete.
6. **Scope precision warnings ignored** — when scope.json or verification-matrix.json is missing, the review should note reduced confidence, not silently claim full coverage.
7. **Finding descriptions are generic** — "code looks good" or "no issues found" without file:line evidence is not a review.

## Verification / Exit Criteria

The code review analysis is complete when ALL of the following are true:

- [ ] All 8 review passes have been executed against every in-scope implementation file.
- [ ] Every finding includes `file:line` evidence and a specific required action.
- [ ] CRITICAL and HIGH findings are clearly listed as blocking.
- [ ] AC coverage has been checked against verification-matrix.json (or reduced-confidence noted).
- [ ] AI slop detection (Pass 7) was performed and findings reported (or explicit "none found" with rationale).
- [ ] Repo pattern enforcement (Pass 8) was performed against grounding-context.md (or missing-context noted).
- [ ] Output includes the tri-state status (`CODE_REVIEW: PASS | NEEDS_ATTENTION | BLOCKED`).
- [ ] Scope and coverage notes accurately reflect any missing context artifacts.

### Discovery rules

- Never fabricate findings. Every claim must include `file:line` evidence.
- Mark uncertain claims as `[INFERRED]` with rationale.
- Do not create, update, or delete files as part of this skill.
