---
name: gbm-click-path-audit
description: >
  Behavioral flow audit for UI touchpoints in GoBuildMe projects. Traces every
  user-facing button/touchpoint through its full state change sequence to find
  bugs where functions individually work but cancel each other out, produce wrong
  final state, or leave the UI in an inconsistent state. Invoked by
  gbm-comprehensive-review when scope includes frontend files. Analysis-only.
user-invocable: false
allowed-tools:
  - Read
  - Glob
  - Grep
---

## GoBuildMe Context

> **Role**: UI state interaction auditor for `/gbm.review` via `gbm-comprehensive-review`.
> Runs against frontend implementation files in scope (`scope.json`). Findings surface in the comprehensive review report.
> Analysis-only: `/gbm.review` persists review artifacts. CRITICAL and unresolved HIGH findings block push.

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
| Grounding context | `<arch_dir>/grounding-context.md` |
| Feature spec | `$FEATURE_DIR/spec.md` |
| Feature plan | `$FEATURE_DIR/plan.md` |
| Feature scope | `$FEATURE_DIR/scope.json` |
| Locked decisions | `$FEATURE_DIR/decisions.md` |

**Feature dir resolution**: Use preflight-provided `FEATURE_DIR` when available. Otherwise read `Feature directory:` from session-state.md. If unresolved, emit:
`"⚠️ FEATURE_DIR unresolved — click-path audit scope confidence is reduced."`
and continue (non-blocking).

---

## Skill: Click-Path Audit

Purpose: find bugs that static code reading misses — state interaction side effects, race conditions between sequential calls, and handlers that silently undo each other.

### Prerequisite checks

1. If `$FEATURE_DIR/scope.json` is missing, emit:
   `"⚠️ scope.json missing — auditing all frontend files with reduced scope precision."`
   and continue (non-blocking).
2. If no frontend files in scope (no `*.tsx`, `*.jsx`, `*.vue`, `*.svelte` files), emit:
   `"ℹ️ No frontend files in scope — click-path audit not applicable."`
   and return `CLICK_PATH_AUDIT: SKIPPED` immediately.

### Audit process

#### Step 1: Map state stores

Before auditing any touchpoint, build a side-effect map of every state store action in scope:

For each state store (Zustand, Redux, React context, Vue store, Svelte store) in scope:
- For each action/setter: what fields does it set? Does it RESET other fields as a side effect?
- Document: `actionName → {sets: [...], resets: [...]}`
- Flag dangerous resets: actions that clear state they don't own.

#### Step 2: Audit each touchpoint

For every interactive touchpoint (onClick, onSubmit, onChange, etc.) in scope files:

1. IDENTIFY the handler
2. TRACE every function call in the handler, IN ORDER
3. For EACH function call:
   - What state does it READ?
   - What state does it WRITE?
   - Does it have SIDE EFFECTS on shared state?
   - Does it reset/clear any state as a side effect?
4. CHECK: Does any later call UNDO a state change from an earlier call?
5. CHECK: Is the FINAL state what the user expects from the button label?
6. CHECK: Are there race conditions (async calls that resolve in wrong order)?

**Bug patterns to detect:**

**Pattern 1: Sequential Undo** — Function A sets state, function B resets it as a side effect. First call was pointless.

**Pattern 2: Async Race** — Multiple async calls where final state depends on resolution order.

**Pattern 3: Stale Closure** — Captured stale variable values in callbacks or memoized handlers.

**Pattern 4: Missing State Transition** — Button label promises an action (Save, Delete, Send) but handler only validates, never performs it.

**Pattern 5: Conditional Dead Path** — Handler has a condition that is always false at the point of execution, making the action unreachable.

**Pattern 6: useEffect/watcher Interference** — A lifecycle hook or reactive watcher resets state that a handler just set.

#### Step 3: Report findings

### Output format

For each finding:
```
[SEVERITY] Pattern: <pattern name>
Touchpoint: <button label> in <file>:<line>
Trace:
  1. <call> → sets {field: value}
  2. <call> → RESETS {field: value}  ← CONFLICT
Expected: <what user expects from the button label>
Actual: <what actually happens>
Required fix: <specific remediation>
```

Severities: CRITICAL | HIGH | MEDIUM | LOW

- CRITICAL: User action silently does nothing (Sequential Undo, Dead Path)
- HIGH: Race condition or stale closure that produces wrong state intermittently
- MEDIUM: Missing transition where a fallback exists but is suboptimal
- LOW: useEffect interference that self-corrects on next render

Return in command response only:
- `CLICK_PATH_AUDIT: PASS | NEEDS_ATTENTION | BLOCKED | SKIPPED`
- `State Store Map` (stores audited, dangerous resets found)
- `Blocking Findings` (CRITICAL and unresolved HIGH)
- `Advisory Findings` (MEDIUM/LOW)
- `Touchpoints Audited` (count of handlers traced)

### Gate note

This skill performs analysis only. `/gbm.review` is responsible for aggregating findings from all review skills and persisting `review-summary.md` and `review-details.md`.

### Audit rules

- Never fabricate state traces — read the actual store definitions and handler code.
- Never assume a side effect exists without reading the store action implementation.
- Do not audit non-interactive elements (display-only components, static text).
- Do not create, update, or delete files as part of this skill.

---

## When to Use

| Situation | Action |
|-----------|--------|
| `/gbm.review` via `gbm-comprehensive-review` includes frontend files in scope | Invoke this skill to audit UI touchpoints for state interaction bugs. |
| Feature scope includes `*.tsx`, `*.jsx`, `*.vue`, or `*.svelte` files | Run as part of the comprehensive review pipeline to trace handler state changes. |
| Manual testing passed but state bugs are suspected | Run to detect sequential undo, async race, and stale closure patterns that manual testing misses. |
| State management was refactored during implementation | Re-run to verify that refactored store actions don't introduce new side-effect conflicts. |
| New interactive touchpoints were added to existing components | Run to audit the new handlers against the existing state store map for conflicts. |

## Anti-Rationalization Table

| Rationalization | Rebuttal |
|----------------|----------|
| "The UI works, I tested it manually" | Manual testing misses state interaction bugs where button A cancels button B's side effect. |
| "We have unit tests for each component" | Unit tests verify components in isolation. Click-path audit catches bugs that only appear when components interact through shared state. |
| "The state management is simple" | Simple state management with multiple writers is exactly where sequential undo and async race bugs hide. Simplicity of the store does not mean simplicity of the interactions. |
| "React/Vue/Svelte handles state updates correctly" | The framework handles state updates correctly for each individual call. It does not prevent your handler from making two calls where the second undoes the first. |
| "We'll catch UI bugs in QA" | QA catches visible bugs. State interaction bugs are often invisible — the UI looks correct but the underlying state is wrong, causing failures on subsequent actions. |

## Red Flags

- **Handlers that call multiple state setters in sequence without checking intermediate state**: Sequential writes to shared state are the primary source of sequential undo bugs.
- **Multiple async calls in a single handler without explicit ordering**: Async race conditions depend on network timing and are unreproducible in most test environments.
- **Store actions that reset fields they don't own**: A store action that clears state belonging to a different domain is a dangerous side effect that affects all consumers.
- **Touchpoints with labels that don't match their handler behavior**: A "Save" button that only validates without persisting is a missing state transition bug.
- **useEffect/watcher hooks that write to the same state a handler just set**: Lifecycle interference is the most subtle class of state bugs — the handler sets state correctly, then a watcher immediately overwrites it.
- **Zero findings on a feature with multiple interactive touchpoints and shared state**: If the audit finds nothing on a complex UI, it likely did not trace deeply enough.
- **Handlers with conditions that reference stale closure variables**: Closures captured in `useCallback` or memoized handlers may reference values from a previous render.
- **Event handlers that fire on both parent and child elements without stopPropagation**: Event bubbling can trigger unintended state mutations from parent handlers.

## Verification / Exit Criteria

- A state store map is built for every state store in scope, documenting `sets` and `resets` for each action.
- Every interactive touchpoint (`onClick`, `onSubmit`, `onChange`, etc.) in scope files is traced through its full handler chain.
- Each of the six bug patterns (Sequential Undo, Async Race, Stale Closure, Missing State Transition, Conditional Dead Path, useEffect/watcher Interference) is explicitly checked.
- Findings include severity, pattern name, touchpoint location, state trace, expected vs actual behavior, and required fix.
- Output status is `CLICK_PATH_AUDIT: PASS | NEEDS_ATTENTION | BLOCKED | SKIPPED`.
- CRITICAL and unresolved HIGH findings are listed in the Blocking Findings section.
- No files are created, updated, or deleted by this skill.
