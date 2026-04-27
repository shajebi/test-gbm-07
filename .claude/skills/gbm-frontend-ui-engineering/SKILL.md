---
name: gbm-frontend-ui-engineering
description: >
  Conditional frontend engineering review for GoBuildMe projects. Activated when
  scope.json contains frontend files (.tsx, .jsx, .vue, .svelte, .css). Evaluates
  component architecture, state management patterns, responsive design, performance
  optimization, accessibility compliance, error boundaries, loading states, and
  i18n readiness. Invoked by /gbm.review when scope includes frontend files.
  Analysis-only: /gbm.review persists review artifacts.
classification: conditional
activation-signal: >
  scope.json contains files matching .tsx, .jsx, .vue, .svelte, or .css extensions
user-invocable: false
allowed-tools:
  - Read
  - Glob
  - Grep
---

## GoBuildMe Context

> **Role**: Frontend engineering reviewer for `/gbm.review`.
> **Classification**: `conditional` -- activated only when `scope.json` contains files matching `.tsx`, `.jsx`, `.vue`, `.svelte`, or `.css`.
> Runs against frontend implementation files in scope. Findings surface in the review report.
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
| Architecture summary | `<arch_dir>/architecture-summary.md` |
| Component architecture | `<arch_dir>/component-architecture.md` |
| Technology stack | `<arch_dir>/technology-stack.md` |
| Grounding context | `<arch_dir>/grounding-context.md` |
| Lessons learned | `<arch_dir>/lessons-learned.md` |
| Feature request | `$FEATURE_DIR/request.md` |
| Feature spec | `$FEATURE_DIR/spec.md` |
| Feature plan | `$FEATURE_DIR/plan.md` |
| Feature scope | `$FEATURE_DIR/scope.json` |
| Feature patterns | `$FEATURE_DIR/patterns.md` |
| Locked decisions | `$FEATURE_DIR/decisions.md` |
| Verification matrix | `$FEATURE_DIR/verification/verification-matrix.json` |
| Accessibility checklist | `$SKILLS_DIR/gbm-frontend-ui-engineering/references/accessibility-checklist.md` |

**Feature dir resolution**: Use preflight-provided `FEATURE_DIR` when available. Otherwise read `Feature directory:` from session-state.md. If unresolved, emit:
`"FEATURE_DIR unresolved -- frontend engineering review scope confidence is reduced."`
and continue (non-blocking).

---

## Skill: Frontend UI Engineering Review

Purpose: structured engineering review of frontend implementation code covering component architecture, state management, responsiveness, performance, accessibility, error handling, loading states, and internationalization readiness.

### Activation check

1. Read `$FEATURE_DIR/scope.json`.
2. If no files match `.tsx`, `.jsx`, `.vue`, `.svelte`, or `.css` extensions, emit:
   `"FRONTEND_REVIEW: SKIPPED -- no frontend files in scope."`
   and return immediately.
3. If `scope.json` is missing, emit:
   `"scope.json missing -- cannot determine frontend file scope. Skipping frontend review."`
   and return `FRONTEND_REVIEW: SKIPPED`.

### Prerequisite checks

1. If `$FEATURE_DIR/spec.md` is missing, emit:
   `"spec.md missing. Run /gbm.specify before /gbm.review frontend engineering review."`
   and return `FRONTEND_REVIEW: BLOCKED`.
2. If architecture docs are missing for an existing codebase, emit:
   `"Architecture context missing or partial. Component and pattern checks may be incomplete; run /gbm.architecture for stronger context."`
   and continue (non-blocking).

### Review dimensions

**Dimension 1: Component Architecture**
- Component decomposition: single-responsibility, right granularity (not too coarse, not atomized).
- Prop design: minimal required props, appropriate defaults, no prop drilling beyond two levels without context/store.
- Composition over inheritance: prefer render props, slots, or composition API over deep component hierarchies.
- Component colocation: styles, tests, and types colocated with the component they serve.
- Barrel exports: flag re-export chains deeper than two levels (increases bundle size, obscures dependency graph).

**Dimension 2: State Management**
- State placement: local state for UI-only concerns, shared state for cross-component data.
- Derived state: computed from source, never duplicated and manually synced.
- State shape: normalized where entities reference each other; no deeply nested objects updated via spread chains.
- Server state vs. client state: server-fetched data uses dedicated data-fetching patterns (React Query, SWR, Apollo, or framework equivalent), not manual `useEffect` + `useState`.
- Optimistic updates: if used, rollback path exists and is tested.
- Global state scope: flag global stores that hold page-local state (pollutes memory, stale cross-page).

**Dimension 3: Responsive Design**
- Breakpoint strategy: uses the project's defined breakpoint system, not ad hoc pixel values.
- Layout approach: CSS Grid or Flexbox with semantic intent; no absolute positioning for layout.
- Touch targets: minimum 44px on interactive elements (per WCAG 2.5.5 / Apple HIG).
- Typography scaling: uses relative units (rem, em) not fixed px for font sizes.
- Image handling: responsive images with `srcset`/`sizes` or framework equivalent; lazy loading for below-fold.
- Container queries: preferred over media queries for component-level responsiveness when browser support allows.

**Dimension 4: Performance**
- Bundle impact: new dependencies justified; tree-shaking verified for large libraries.
- Render optimization: memoization (`React.memo`, `useMemo`, `computed`) applied where re-render cost is measurable, not speculatively.
- Code splitting: route-level splitting at minimum; heavy components lazy-loaded.
- Virtual scrolling: required for lists exceeding 100 items.
- Asset optimization: SVG for icons (not raster); fonts subsetted; CSS-in-JS runtime cost considered.
- Layout thrashing: no forced synchronous layout reads in loops (e.g., reading `offsetHeight` then writing styles repeatedly).

**Dimension 5: Accessibility**
- Load and apply checks from `references/accessibility-checklist.md`.
- Keyboard navigation: all interactive elements reachable and operable via keyboard.
- Screen reader support: semantic HTML, ARIA roles/labels only where native semantics are insufficient.
- Contrast ratios: WCAG AA minimum (4.5:1 body text, 3:1 large text / UI components).
- Focus management: focus moved programmatically after route changes, modal opens, dynamic content insertion.
- No color-only encoding: information conveyed by color has a secondary indicator (icon, text, pattern).
- Reduced motion: `prefers-reduced-motion` respected for all animations.

**Dimension 6: Error Boundaries and Loading States**
- Error boundaries: every async data region wrapped in an error boundary with a meaningful fallback.
- Loading states: skeleton screens or spinners for all async content; no blank screens during fetch.
- Empty states: explicit UI for zero-result scenarios (not just missing content).
- Retry affordance: user can retry failed operations without full page reload.
- Partial failure: component-level error containment; one failing widget does not crash the page.
- Timeout handling: long-running operations show progress or allow cancellation.

**Dimension 7: Internationalization (i18n) Readiness**
- String externalization: user-visible strings use i18n keys, not hardcoded literals.
- Pluralization: count-dependent text uses ICU plural rules or framework equivalent.
- Layout direction: no assumptions about LTR; use logical properties (`margin-inline-start`) over physical (`margin-left`).
- Date/number/currency formatting: locale-aware formatters, not manual string construction.
- Text expansion: UI accommodates 30-40% text expansion for translated strings without overflow or truncation.
- Concatenation: no string concatenation to build sentences (word order varies across languages).

### When to Use

- During `/gbm.review` when `scope.json` includes frontend files.
- As a sub-skill of `gbm-comprehensive-review` for frontend-heavy features.
- When implementing new UI components, pages, or significant visual changes.

### Anti-Rationalization Table

| Rationalization | Counter-evidence |
|----------------|------------------|
| "It works, so the component architecture is fine" | Prop drilling, god components, and tight coupling work until the next feature change doubles the effort. |
| "We can add accessibility later" | Retrofitting accessibility costs 3-10x more than building it in. Legal exposure compounds daily. |
| "Performance optimization is premature" | Bundle size and render cost are structural -- they compound with every added component. Measure first, but do not defer measurement. |
| "i18n is not in scope yet" | Hardcoded strings are 10x more expensive to extract than to externalize upfront. Every hardcoded string is technical debt. |
| "Responsive design is for the design phase" | Responsive behavior is an engineering constraint. Broken layouts on mobile are bugs, not design requests. |
| "Error handling clutters the code" | Users encounter errors. Unhandled errors produce blank screens, lost data, and support tickets. |

### Red Flags

- Components exceeding 300 lines without decomposition.
- More than three levels of prop drilling without context/store escalation.
- `useEffect` used for derived state computation (should be `useMemo` or computed).
- CSS `!important` used outside of third-party override contexts.
- Inline styles for layout or theming (should use design tokens / CSS classes).
- `any` type annotations on component props in TypeScript.
- Missing `key` prop on list-rendered elements, or using array index as key for reorderable lists.
- Event handlers defined inline in render creating new references every render in performance-sensitive paths.
- Images without width/height or aspect-ratio causing layout shift (CLS).
- `document.querySelector` or direct DOM manipulation in component code (breaks framework reactivity).

### Output format

For each finding:
```
[SEVERITY] Dimension N: <category>
File: <path>:<line>
Finding: <description>
Required action: <fix or accept-with-rationale>
```

Severities: CRITICAL | HIGH | MEDIUM | LOW

CRITICAL and HIGH findings block review approval. MEDIUM and LOW are advisory.

Return in command response only:
- `FRONTEND_REVIEW: PASS | NEEDS_ATTENTION | BLOCKED | SKIPPED`
- `Blocking Findings` (CRITICAL/HIGH, grouped by dimension)
- `Advisory Findings` (MEDIUM/LOW, grouped by dimension)
- `Scope and Coverage Notes` (scope precision, accessibility coverage, missing-context impacts)

### Verification / Exit Criteria

1. Every frontend file in `scope.json` has been reviewed across all seven dimensions.
2. Accessibility checklist from `references/accessibility-checklist.md` has been applied.
3. All CRITICAL and HIGH findings include `file:line` evidence.
4. No findings are fabricated -- every claim is traceable to source code.
5. Output status reflects the worst finding severity.

### Gate note

This skill performs analysis only. `/gbm.review` is responsible for aggregating findings from all review skills and persisting `review-summary.md` and `review-details.md`.

### Discovery rules

- Never fabricate findings. Every claim must include `file:line` evidence.
- Mark uncertain claims as `[INFERRED]` with rationale.
- Do not create, update, or delete files as part of this skill.
