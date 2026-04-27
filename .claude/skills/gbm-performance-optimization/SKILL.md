---
name: gbm-performance-optimization
description: >
  Performance methodology skill for GoBuildMe projects. Enforces measure-first,
  optimize-second discipline. Analyzes Core Web Vitals, latency budgets, N+1
  query detection, bundle size, image optimization, and caching strategies.
  Conditional skill activated when performance requirements are present in
  request.md or spec.md. Analysis-only: does not create, update, or delete files.
classification: conditional
activation-signal: Performance requirements detected in request.md or spec.md (latency targets, throughput goals, Core Web Vitals budgets, caching requirements, or performance-related ACs)
user-invocable: false
allowed-tools:
  - Read
  - Glob
  - Grep
---

## GoBuildMe Context

> **Role**: Performance analysis reviewer for `/gbm.review` or `/gbm.analyze`.
> Runs against implementation files in scope when performance requirements are detected.
> Findings surface in the review report. CRITICAL and HIGH findings block review approval.
> Analysis-only: does not create, update, or delete files.

**Path resolution (workspace-aware):**
- Use preflight-resolved variables when available: `GBM_ROOT`, `ARCHITECTURE_DIRS`, `CONSTITUTION_PATH`, `FEATURE_DIR`.
- Architecture search order is module-level then root-level via `ARCHITECTURE_DIRS`.
- Fall back to nearest `.gobuildme/` only when preflight variables are unavailable.

Load before executing (skip silently if not found):

| Resource | Path |
|----------|------|
| Session state | `$GBM_ROOT/.gobuildme/session-state.md` |
| Constitution | `$CONSTITUTION_PATH` |
| Architecture summary | `<arch_dir>/architecture-summary.md` |
| Technology stack | `<arch_dir>/technology-stack.md` |
| Component architecture | `<arch_dir>/component-architecture.md` |
| Data architecture | `<arch_dir>/data-architecture.md` |
| Integration landscape | `<arch_dir>/integration-landscape.md` |
| Grounding context | `<arch_dir>/grounding-context.md` |
| Feature request | `$FEATURE_DIR/request.md` |
| Feature spec | `$FEATURE_DIR/spec.md` |
| Feature plan | `$FEATURE_DIR/plan.md` |
| Feature scope | `$FEATURE_DIR/scope.json` |
| Locked decisions | `$FEATURE_DIR/decisions.md` |
| Performance checklist | `$SKILLS_DIR/gbm-performance-optimization/references/performance-checklist.md` |

**Feature dir resolution**: Use preflight-provided `FEATURE_DIR` when available. Otherwise read `Feature directory:` from session-state.md. If unresolved, emit:
`"FEATURE_DIR unresolved -- performance optimization scope confidence is reduced."`
and continue (non-blocking).

---

## Skill: Performance Optimization Analysis

Purpose: enforce measure-first, optimize-second performance methodology. Verify that performance work is grounded in data, not speculation.

### Activation check

1. Scan `$FEATURE_DIR/request.md` and `$FEATURE_DIR/spec.md` for performance indicators:
   - Latency targets (`p50`, `p95`, `p99`, `ms`, `latency`, `response time`)
   - Throughput goals (`rps`, `requests per second`, `throughput`, `QPS`)
   - Core Web Vitals (`LCP`, `FID`, `INP`, `CLS`, `TTFB`, `Core Web Vitals`)
   - Caching requirements (`cache`, `TTL`, `invalidation`, `CDN`)
   - Bundle/size targets (`bundle size`, `KB`, `MB`, `lighthouse`, `page speed`)
   - General performance keywords (`performance`, `optimize`, `fast`, `slow`, `bottleneck`)
2. If no performance indicators found, emit:
   `"No performance requirements detected in request/spec -- performance-optimization skill not applicable."`
   and return `PERFORMANCE_OPTIMIZATION: SKIPPED`.

### Prerequisite checks

1. If `$FEATURE_DIR/spec.md` is missing, emit:
   `"spec.md missing. Run /gbm.specify before performance review."`
   and return `PERFORMANCE_OPTIMIZATION: BLOCKED`.
2. If `$FEATURE_DIR/scope.json` is missing, emit:
   `"scope.json missing -- reviewing performance with reduced scope precision."`
   and continue (non-blocking).

### Review passes

**Pass 1: Measure-First Discipline**
- Performance changes must reference baseline measurements (before optimization)
- Optimization targets must be quantified (not "make it faster" but "reduce p95 latency from 800ms to 200ms")
- Load testing or benchmarking strategy documented in plan.md or spec.md
- No premature optimization: micro-optimizations without profiling evidence flagged

**Pass 2: N+1 Query Detection**
- ORM usage: loops that trigger individual queries instead of batch/eager loading
- GraphQL resolvers: field resolvers that execute per-row queries without DataLoader
- API composition: sequential API calls in loops instead of batch endpoints
- Database access patterns: SELECT inside loops, missing JOINs, unbounded result sets

**Pass 3: Core Web Vitals** (for frontend scope)
- LCP (Largest Contentful Paint): hero images optimized, critical CSS inlined, render-blocking resources minimized
- INP (Interaction to Next Paint): long tasks broken up, input handlers debounced, heavy computation offloaded to Web Workers
- CLS (Cumulative Layout Shift): image dimensions specified, dynamic content has reserved space, font loading strategy prevents FOIT/FOUT
- TTFB (Time to First Byte): server response time within budget, edge caching configured

**Pass 4: Bundle Size and Loading**
- Code splitting: route-level splitting for SPAs, dynamic imports for heavy libraries
- Tree shaking: no barrel file imports that defeat tree shaking (`import { x } from 'lib'` not `import lib from 'lib'`)
- Image optimization: modern formats (WebP, AVIF), responsive srcset, lazy loading below fold
- Font loading: font-display strategy, subset fonts, preload critical fonts
- Third-party scripts: async/defer loading, impact on main thread documented

**Pass 5: Caching Strategy**
- Cache layers documented: browser cache, CDN, application cache, database query cache
- Cache invalidation: explicit strategy for each cache layer (TTL, event-based, version-based)
- Cache key design: deterministic keys, no user-specific data in shared caches without partitioning
- Stale-while-revalidate: used where freshness requirements allow
- Cache warming: strategy for cold-start scenarios

**Pass 6: Database and Query Performance**
- Index coverage: queries in hot paths have supporting indexes documented
- Query complexity: no `SELECT *` in production code, only required columns
- Connection pooling: pool size configured, connection lifecycle managed
- Read replicas: read-heavy queries routed to replicas where architecture supports it
- Pagination: cursor-based for large result sets, no unbounded queries

**Pass 7: Resource Cleanup and Memory**
- Memory leaks: event listeners removed on unmount, subscriptions unsubscribed, intervals cleared
- Connection cleanup: database connections returned to pool, HTTP connections closed
- Streaming: large payloads streamed instead of buffered in memory
- Goroutine/thread leaks: concurrent operations have cancellation/timeout mechanisms

### Output format

For each finding:
```
[SEVERITY] Pass N: <category>
File: <path>:<line>
Finding: <description>
Baseline: <current measurement if available>
Target: <performance requirement from spec>
Required action: <fix or accept-with-rationale>
```

Severities: CRITICAL | HIGH | MEDIUM | LOW

- CRITICAL: N+1 query in hot path, unbounded result set, memory leak in long-lived process
- HIGH: Missing baseline measurements, optimization without profiling, cache with no invalidation strategy
- MEDIUM: Bundle size regression, missing lazy loading, suboptimal image format
- LOW: Missing preload hints, font-display not set, advisory caching improvements

Return in command response only:
- `PERFORMANCE_OPTIMIZATION: PASS | NEEDS_ATTENTION | BLOCKED | SKIPPED`
- `Blocking Findings` (CRITICAL/HIGH, grouped by pass)
- `Advisory Findings` (MEDIUM/LOW, grouped by pass)
- `Performance Summary` (budgets reviewed, baselines verified, coverage notes)

### Gate note

This skill performs analysis only. `/gbm.review` is responsible for aggregating findings from all review skills and persisting `review-summary.md` and `review-details.md`.

---

## When to Use

**Positive triggers:**
- `request.md` or `spec.md` contains "performance", "Core Web Vitals", "latency", "throughput", or "SLO" (case-insensitive word match)
- Feature has explicit performance budgets or SLO targets
- Feature involves high-traffic endpoints, large data processing, or real-time requirements
- Existing performance baselines exist and need regression protection

**Negative exclusions:**
- Pure content/copy changes with no runtime impact
- Admin/back-office features with no performance requirements
- Early prototyping where performance optimization is premature

## Anti-Rationalization Table

| Excuse | Rebuttal |
|--------|----------|
| "We'll optimize later" | Later means after users experience the slowness. Measure now, set budgets, and catch regressions before they ship. |
| "It's fast enough on my machine" | Your machine has warm caches, fast disk, and no contention. Production has cold starts, shared resources, and 100x the data. |
| "The framework handles performance" | Frameworks provide tools, not guarantees. An ORM doesn't prevent N+1 queries — it makes them easier to write. |
| "Only power users hit this path" | Power users generate the most revenue. And "only power users" paths become everyone's path when the product grows. |
| "We don't have performance requirements" | Every user-facing feature has an implicit 200ms budget. If no one stated it, state it now. |

## Red Flags

- No performance measurements taken before or after implementation
- N+1 query patterns visible in data access code
- Bundle size increased by >50KB without justification
- No lazy loading for below-the-fold content or heavy components
- Database queries without index analysis on tables >10K rows
- Synchronous blocking calls on the critical rendering path
- No caching strategy for repeated expensive computations
- Images served without optimization or responsive sizing

## Verification / Exit Criteria

- [ ] Performance budget defined (load time, TTFB, LCP, bundle size, query time)
- [ ] Baseline measurements captured before changes
- [ ] After-measurements show no regression beyond budget
- [ ] N+1 query patterns checked and absent (or justified with evidence)
- [ ] Bundle size impact measured and within budget
- [ ] Caching strategy documented for expensive operations
- [ ] Reference `performance-checklist.md` reviewed for applicable items

### Discovery rules

- Never fabricate findings. Every claim must include `file:line` evidence.
- Mark uncertain claims as `[INFERRED]` with rationale.
- Do not create, update, or delete files as part of this skill.
- Reference `performance-checklist.md` for comprehensive checklist items but only report findings with evidence.
