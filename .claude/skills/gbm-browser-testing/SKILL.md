---
name: gbm-browser-testing
description: >
  Browser testing methodology skill for GoBuildMe projects. Covers
  Playwright/Cypress patterns, visual regression, accessibility testing,
  network request validation, and console error monitoring with DevTools
  integration. Conditional skill activated when e2e test files are detected
  in scope. Analysis-only: does not create, update, or delete files.
classification: conditional
activation-signal: End-to-end test files detected in scope (*.spec.ts, *.e2e.ts, *.cy.ts, *.test.e2e.*, playwright.config.*, cypress.config.*, or e2e directories in scope.json)
user-invocable: false
allowed-tools:
  - Read
  - Glob
  - Grep
  - Bash
---

## GoBuildMe Context

> **Role**: Browser testing methodology reviewer for `/gbm.review` or `/gbm.verify`.
> Runs against e2e test files and their associated implementation files in scope.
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
| Component architecture | `<arch_dir>/component-architecture.md` |
| Technology stack | `<arch_dir>/technology-stack.md` |
| Grounding context | `<arch_dir>/grounding-context.md` |
| Feature request | `$FEATURE_DIR/request.md` |
| Feature spec | `$FEATURE_DIR/spec.md` |
| Feature plan | `$FEATURE_DIR/plan.md` |
| Feature scope | `$FEATURE_DIR/scope.json` |
| Verification matrix | `$FEATURE_DIR/verification/verification-matrix.json` |

**Feature dir resolution**: Use preflight-provided `FEATURE_DIR` when available. Otherwise read `Feature directory:` from session-state.md. If unresolved, emit:
`"FEATURE_DIR unresolved -- browser testing scope confidence is reduced."`
and continue (non-blocking).

---

## Skill: Browser Testing Analysis

Purpose: evaluate browser test quality, coverage, and methodology. Ensure e2e tests are reliable, maintainable, and provide real confidence.

### Activation check

1. Scan `$FEATURE_DIR/scope.json` and project root for e2e test indicators:
   - Playwright test files (`*.spec.ts`, `*.spec.js`, `*.test.ts` in e2e directories)
   - Cypress test files (`*.cy.ts`, `*.cy.js`, `*.spec.ts` in cypress directories)
   - E2e config files (`playwright.config.*`, `cypress.config.*`)
   - E2e directories (`e2e/`, `tests/e2e/`, `cypress/`, `test-e2e/`)
2. If no e2e test indicators found, emit:
   `"No e2e test files detected in scope -- browser-testing skill not applicable."`
   and return `BROWSER_TESTING: SKIPPED`.

### Prerequisite checks

1. If `$FEATURE_DIR/spec.md` is missing, emit:
   `"spec.md missing -- browser test AC coverage cannot be verified."`
   and continue (non-blocking).
2. If `$FEATURE_DIR/scope.json` is missing, emit:
   `"scope.json missing -- reviewing all e2e test files with reduced scope precision."`
   and continue (non-blocking).
3. If `$FEATURE_DIR/verification/verification-matrix.json` is missing, emit:
   `"verification-matrix.json missing -- e2e test AC traceability confidence is reduced."`
   and continue (non-blocking).

### Review passes

**Pass 1: Test Structure and Reliability**
- Page Object Model or equivalent abstraction used (no raw selectors in test bodies)
- Selectors: data-testid or role-based selectors preferred over CSS class/xpath fragility
- No hard-coded waits (`sleep`, `cy.wait(N)`, `page.waitForTimeout`); use explicit conditions (`waitForSelector`, `expect(...).toBeVisible()`)
- Test isolation: each test independent, no order dependencies, proper setup/teardown
- Retry strategy: flaky test detection, retry configuration, no infinite retry loops
- Parallelism: tests designed for parallel execution (no shared mutable state between test files)

**Pass 2: Playwright Patterns** (when Playwright detected)
- Auto-waiting used correctly (not bypassed with force: true unless justified)
- Locator API preferred over ElementHandle (locators are lazy, auto-wait, auto-retry)
- Browser context isolation: each test gets fresh context, no cookie/state leakage
- Network interception: `page.route()` for mocking external APIs in tests
- Trace collection: trace-on-first-retry configured for debugging failures
- Multi-browser: tests run against chromium + firefox + webkit where required

**Pass 3: Cypress Patterns** (when Cypress detected)
- Command chaining follows Cypress async model (no mixing Promises with cy commands)
- Custom commands encapsulate common flows (login, navigation, data setup)
- Intercept/stub used for API mocking (`cy.intercept()`)
- No `cy.wait('@alias')` without assertion -- always assert on response
- Component testing vs e2e testing: correct test type used for the scope
- Fixture data managed and versioned (not inline magic strings)

**Pass 4: Visual Regression Testing**
- Snapshot comparisons: baseline images versioned, threshold for acceptable pixel difference documented
- Viewport consistency: tests specify viewport dimensions, no implicit browser defaults
- Font loading: wait for fonts before snapshot (prevent false positives from FOIT)
- Dynamic content: timestamps, avatars, and animated elements masked or frozen
- CI/CD parity: screenshots taken in same environment as baselines (OS, rendering engine)

**Pass 5: Accessibility Testing**
- Axe-core or similar automated a11y checks integrated into e2e suite
- Keyboard navigation tested: tab order, focus management, escape key behavior
- Screen reader landmarks: main, nav, banner, contentinfo roles present
- Color contrast: automated checks for WCAG AA minimum (4.5:1 normal text, 3:1 large text)
- ARIA attributes: dynamic content updates announced via aria-live regions
- Focus trap: modal dialogs trap focus, return focus on close

**Pass 6: Network and Console Validation**
- Network request validation: critical API calls asserted (method, URL, request body, response status)
- No unhandled console errors: test fails if `console.error` fires unexpectedly
- No uncaught exceptions: global error handler registered, test fails on unhandled rejections
- Performance assertions: page load time within budget, no excessive API calls
- Mixed content: no HTTP resources loaded on HTTPS pages
- CSP violations: Content-Security-Policy violations caught and reported

### Output format

For each finding:
```
[SEVERITY] Pass N: <category>
File: <path>:<line>
Finding: <description>
Required action: <fix or accept-with-rationale>
```

Severities: CRITICAL | HIGH | MEDIUM | LOW

- CRITICAL: Test always passes (tautological assertion), no a11y testing for user-facing feature
- HIGH: Hard-coded waits, raw selectors without abstraction, no network error handling
- MEDIUM: Missing visual regression baselines, incomplete viewport coverage
- LOW: Missing trace configuration, advisory parallelism improvements

Return in command response only:
- `BROWSER_TESTING: PASS | NEEDS_ATTENTION | BLOCKED | SKIPPED`
- `Blocking Findings` (CRITICAL/HIGH, grouped by pass)
- `Advisory Findings` (MEDIUM/LOW, grouped by pass)
- `Test Coverage Summary` (test files reviewed, AC traceability, framework detected)

### Gate note

This skill performs analysis only. `/gbm.review` is responsible for aggregating findings from all review skills and persisting `review-summary.md` and `review-details.md`.

---

## When to Use

**Positive triggers:**
- `scope.json` `allowed_files` contains files in `e2e/` or `tests/e2e/` directories
- Feature involves user-facing flows that need end-to-end verification
- Visual regression testing is required for UI changes
- Accessibility compliance needs automated verification

**Negative exclusions:**
- Pure backend/API changes with no browser interaction
- Unit test-only changes (use `gbm-tdd-cycle` instead)
- CI/CD pipeline changes without browser test implications

## Anti-Rationalization Table

| Excuse | Rebuttal |
|--------|----------|
| "Manual testing is sufficient" | Manual testing doesn't run on every PR. The bug you caught today reappears tomorrow without automated regression. |
| "E2E tests are too flaky" | Flaky tests are a symptom of poor test design, not a reason to skip testing. Fix the flakiness — use proper waits, stable selectors, and test isolation. |
| "We'll add browser tests after launch" | Post-launch browser tests are regression tests for bugs users already found. Pre-launch tests prevent those bugs. |
| "The UI is too simple for browser tests" | Simple UIs have forms, navigation, and state. A 3-field form has dozens of interaction paths (validation, tab order, submit, error recovery). |
| "Unit tests cover the components" | Unit tests verify component logic in isolation. Browser tests verify the assembled experience — routing, layout, network, and user flow. |

## Red Flags

- Browser tests use arbitrary `sleep()` instead of explicit waits for elements/network
- Test selectors use fragile CSS paths (`div > div > span:nth-child(3)`) instead of data-testid or ARIA roles
- No test isolation — tests depend on execution order or shared state
- Visual regression tests have no baseline management strategy
- Console errors are not monitored during test execution
- Tests skip mobile viewport verification for responsive features
- No accessibility assertions (keyboard nav, ARIA, contrast) in test suite
- Tests only verify happy path — no error state, empty state, or edge case coverage

## Verification / Exit Criteria

- [ ] Browser test framework detected and documented (Playwright, Cypress, etc.)
- [ ] Critical user flows have end-to-end test coverage
- [ ] Tests use stable selectors (data-testid, ARIA roles, or semantic HTML)
- [ ] No arbitrary `sleep()` calls — explicit waits used throughout
- [ ] Console errors monitored and asserted (no unexpected errors)
- [ ] Accessibility checks included for interactive elements
- [ ] Visual regression baselines captured for UI-heavy features

### Discovery rules

- Never fabricate findings. Every claim must include `file:line` evidence.
- Mark uncertain claims as `[INFERRED]` with rationale.
- Bash tool is available for running test framework detection commands (e.g., checking installed packages) but must not execute tests or modify files.
- Do not create, update, or delete files as part of this skill.
