---
name: gbm-visual-ideation
description: >
  Conditional early-phase visual ideation for GoBuildMe user-facing features.
  Activated when request.md/spec.md declares browser-visible UI routes,
  layouts, dashboards, screens, modals, wizards, design-system work, or other
  explicit visual direction work. Use during /gbm.specify and /gbm.plan to
  compare 2-3 materially different UI directions before implementation. This
  is analysis-only: the calling command persists spec/plan/decisions updates.
classification: conditional
activation-signal: >
  request.md/spec.md declares user-facing UI/browser routes or explicit
  visual/layout direction work
user-invocable: false
allowed-tools:
  - Read
  - Glob
  - Grep
---

## GoBuildMe Context

> **Role**: Early visual-direction ideation companion for `/gbm.specify` and `/gbm.plan`.
> **Classification**: `conditional` -- activate only when the feature clearly involves browser-visible or layout-sensitive UI work.
> This skill explores visual directions before code is written. It does NOT replace implementation, screenshots, or review-time visual verification.
> Analysis-only: `/gbm.specify` and `/gbm.plan` own `spec.md`, `plan.md`, and `decisions.md` persistence.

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
| Feature patterns | `$FEATURE_DIR/patterns.md` |
| Locked decisions | `$FEATURE_DIR/decisions.md` |

**Feature dir resolution**: Use preflight-provided `FEATURE_DIR` when available. Otherwise read `Feature directory:` from session-state.md. If unresolved, emit:
`"FEATURE_DIR unresolved -- visual ideation will use only inline request/spec context."`
and continue (non-blocking).

---

## Skill: Visual Ideation

Purpose: explore 2-3 materially different visual directions for a user-facing feature before the spec or plan is locked, then recommend one direction and identify what must be persisted into GoBuildMe artifacts.

### Activation check

1. Read `$FEATURE_DIR/request.md` and `$FEATURE_DIR/spec.md` when present.
2. If neither artifact indicates browser-visible or layout-sensitive UI work, emit:
   `"VISUAL_IDEATION: SKIPPED -- no user-facing visual direction work detected."`
   and return immediately.
3. If the feature is API-only, migration-only, or backend-only, skip.

### Prerequisite checks

1. If both `$FEATURE_DIR/request.md` and `$FEATURE_DIR/spec.md` are missing, emit:
   `"Cannot ideate visuals: request/spec context missing. Run /gbm.request or /gbm.specify first."`
   and return `VISUAL_IDEATION: BLOCKED`.
2. If locked decisions already fully determine the visual direction, emit:
   `"VISUAL_IDEATION: SKIPPED -- visual direction already locked by decisions.md."`
   and return immediately.

### Core workflow

**Phase 1: Decide whether visuals are actually helpful**

- Use text-only ideation by default.
- If the question is conceptual (scope, tradeoffs, sequencing, API coupling), stay in the terminal.
- If the question is inherently spatial or visual (layout, hierarchy, onboarding flow, navigation shape, comparison of UI directions), visuals may help.

**Consent rule (MANDATORY)**

- If the active host offers a browser, image, or visual-companion capability and visuals would materially improve understanding, offer it once and require explicit user consent before using it.
- Do **not** treat companion decline or missing host capability as a blocker.
- If the user declines or no visual tool exists, continue text-only with concise written options and low-fidelity structural sketches.

**Phase 2: Explore distinct directions**

Generate 2-3 materially different options. Do **not** produce cosmetic variants of the same layout.

For each option, define:
- Primary layout/composition shape
- Visual hierarchy (what gets first attention)
- Navigation / workflow shape
- Density / information strategy
- Main risks or tradeoffs

Examples of meaningful differences:
- dashboard-first vs guided-flow/wizard
- dense expert console vs simplified task-oriented view
- split-view workspace vs progressive disclosure panels
- document/page-centric layout vs component/panel-centric layout

**Phase 3: Compare and recommend**

For each option, score briefly against:
- clarity of primary task
- compatibility with repo patterns/design system
- implementation complexity
- accessibility / responsiveness risk
- verification implications (browser flows, screenshot comparison, visual regression)

Choose one recommended direction. If two remain viable, recommend one and state why it has lower regret.

**Phase 4: Carry forward into governed artifacts**

Identify what the caller should persist:
- `spec.md -> ## Solution Brainstorm`
- `spec.md -> ## User Flows`
- `spec.md -> ## User-Facing Routes`
- `decisions.md` if a direction becomes locked
- `plan.md` if the chosen direction changes component/state/layout strategy or browser-proof expectations

Also call out proof implications:
- whether browser/UI journeys must be declared
- whether screenshot comparison or visual-regression evidence is required
- whether first-run visual baseline approval is likely

### When to Use

- During `/gbm.specify` when the request introduces browser-visible, layout-sensitive, or design-system-heavy UI work.
- During `/gbm.plan` when the spec leaves multiple plausible UI directions and the plan needs one concrete direction.
- For dashboards, onboarding flows, wizards, settings pages, landing pages, component-library work, or any feature where composition/hierarchy meaningfully affects product value.

### Anti-Rationalization Table

| Rationalization | Counter-evidence |
|----------------|------------------|
| "We can figure out the UI while implementing." | Late visual decisions create rework in spec, plan, tasks, and browser proof. Early direction is cheaper than rewrite. |
| "One mockup is enough." | A single option usually just hardens the first idea. Real ideation needs at least 2 materially different shapes. |
| "Every UI discussion needs a browser companion." | Many UI questions are conceptual, not visual. Use visuals only when seeing the option improves understanding. |
| "If the host cannot render visuals, the skill is useless." | Text-first option comparison still improves decisions. Visual tooling is an accelerator, not the source of truth. |
| "We should perfect the mockup before moving on." | This skill is for direction-setting, not final-polish design production. Over-specifying visuals too early reduces flexibility. |

### Red Flags

- Only one option considered for a non-trivial user-facing feature.
- Options differ only by color, copy, or other cosmetic changes.
- No explicit recommendation, only a neutral list.
- Visual direction ignores repo patterns or the existing design system.
- Ideation output does not say what should be persisted into `spec.md`, `plan.md`, or `decisions.md`.
- Companion/browser use happens without explicit user consent.
- The skill turns into implementation or review instead of early direction-setting.

### Verification / Exit Criteria

- [ ] The feature actually involves browser-visible or layout-sensitive UI work.
- [ ] At least 2 materially different directions were explored.
- [ ] One recommended direction was chosen with explicit tradeoffs.
- [ ] The output identifies which GoBuildMe artifacts should absorb the decision.
- [ ] Proof implications for browser/UI verification are called out.
- [ ] Any host-native visual companion use required explicit user consent.
- [ ] If no visual companion was used, text-only ideation still produced a concrete recommendation.

### Output contract

Return in command response only:

- `VISUAL_IDEATION: PASS | SKIPPED | BLOCKED`
- `Use Visual Companion` (Yes/No, with reason)
- `Options Considered` (2-3 distinct directions)
- `Recommended Direction` (selected option + rationale)
- `Persist Forward` (exact sections/files the caller should update)
- `Proof Implications` (browser journeys, visual regression, approval-state concerns)

### Gate note

This skill performs analysis only. `/gbm.specify` and `/gbm.plan` own persistence of any resulting decisions or artifact updates.

### Discovery rules

- Never fabricate design-system constraints, repo patterns, or user expectations.
- Mark uncertain claims as `[INFERRED]` with rationale.
- Do not create, update, or delete files as part of this skill.
- Do not require a visual companion to finish the ideation pass.
