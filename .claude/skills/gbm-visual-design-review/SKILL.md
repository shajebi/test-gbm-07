---
name: gbm-visual-design-review
description: >
  Conditional visual design quality verification for GoBuildMe projects. Activated
  when scope.json contains UI files (.tsx, .jsx, .vue, .svelte, .css, .scss, .html).
  Verifies visual quality of implemented UI code -- NOT design creation. Reviews
  hierarchy/composition, typography consistency, color coherence, spacing-system
  adherence, interaction-state completeness, responsive intentionality, and
  motion/animation discipline. Flags AI-slop anti-patterns. Analysis-only:
  /gbm.review persists review artifacts.
classification: conditional
activation-signal: >
  scope.json contains files matching .tsx, .jsx, .vue, .svelte, .css, .scss, or .html extensions
user-invocable: false
allowed-tools:
  - Read
  - Glob
  - Grep
---

## GoBuildMe Context

> **Role**: Visual design quality verifier for `/gbm.review`.
> **Classification**: `conditional` -- activated only when `scope.json` contains UI files (`.tsx`, `.jsx`, `.vue`, `.svelte`, `.css`, `.scss`, `.html`).
> This skill verifies the visual quality of implemented UI code. It does NOT create designs -- it reviews design quality in existing code.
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
| Feature request | `$FEATURE_DIR/request.md` |
| Feature spec | `$FEATURE_DIR/spec.md` |
| Feature plan | `$FEATURE_DIR/plan.md` |
| Feature scope | `$FEATURE_DIR/scope.json` |
| Feature patterns | `$FEATURE_DIR/patterns.md` |
| Locked decisions | `$FEATURE_DIR/decisions.md` |

**Feature dir resolution**: Use preflight-provided `FEATURE_DIR` when available. Otherwise read `Feature directory:` from session-state.md. If unresolved, emit:
`"FEATURE_DIR unresolved -- visual design review scope confidence is reduced."`
and continue (non-blocking).

---

## Skill: Visual Design Review

Purpose: verify visual quality of implemented UI code. This is design quality verification, not design creation. The skill reads implemented styles, markup structure, and component composition to detect visual quality issues and AI-generated UI anti-patterns.

### Activation check

1. Read `$FEATURE_DIR/scope.json`.
2. If no files match `.tsx`, `.jsx`, `.vue`, `.svelte`, `.css`, `.scss`, or `.html` extensions, emit:
   `"VISUAL_DESIGN_REVIEW: SKIPPED -- no UI files in scope."`
   and return immediately.
3. If `scope.json` is missing, emit:
   `"scope.json missing -- cannot determine UI file scope. Skipping visual design review."`
   and return `VISUAL_DESIGN_REVIEW: SKIPPED`.

### Prerequisite checks

1. If `$FEATURE_DIR/spec.md` is missing, emit:
   `"spec.md missing. Run /gbm.specify before /gbm.review visual design review."`
   and return `VISUAL_DESIGN_REVIEW: BLOCKED`.
2. If architecture docs are missing for an existing codebase, emit:
   `"Architecture context missing or partial. Design system and pattern checks may be incomplete; run /gbm.architecture for stronger context."`
   and continue (non-blocking).

### Review dimensions

**Dimension 1: Visual Hierarchy and Composition**
- Information hierarchy: primary action, secondary content, and tertiary elements are visually distinguishable through size, weight, color, or position.
- Focal point: each view has one clear visual entry point; no competing elements at equal visual weight.
- Visual grouping: related elements are grouped by proximity and containment; unrelated elements have clear separation.
- Content rhythm: sections have intentional variation in visual weight and density; no monotonous repetition of identical section shapes.
- Negative space: whitespace is used structurally to create hierarchy, not just as filler between elements.
- Grid adherence: layout follows the project's grid system; elements align to established columns and gutters.

**Dimension 2: Typography Consistency**
- Type scale: font sizes follow the project's defined type scale (not arbitrary pixel values).
- Font weight usage: weight used semantically (headings, emphasis, labels) not decoratively.
- Line height: body text at 1.4-1.6; headings may be tighter (1.1-1.3); no uncontrolled defaults.
- Measure (line length): body text line length between 45-75 characters; avoid full-width text on wide viewports.
- Heading hierarchy: visual weight of headings matches semantic level; h2 is always visually subordinate to h1.
- Text alignment: left-aligned body text (for LTR); center alignment only for short labels, titles, or calls to action.
- Font loading: font display strategy is explicit (`font-display: swap` or equivalent); no invisible text during load.

**Dimension 3: Color Coherence**
- Palette adherence: all colors reference design tokens or CSS custom properties from the project's palette; no hex/rgb literals outside the token system.
- Semantic color usage: colors used consistently for their semantic meaning (error=red, success=green, etc.) without semantic drift.
- Surface layering: background surfaces create depth hierarchy; cards/modals/dropdowns are distinguishable from the base surface.
- Accent discipline: accent color used sparingly for primary actions and key affordances; not applied broadly.
- Dark mode coherence: if dark mode exists, colors are not simply inverted; surfaces, shadows, and elevation are re-evaluated.
- Color temperature: warm/cool tones are consistent within a view; no jarring temperature clashes.

**Dimension 4: Spacing System Adherence**
- Spacing scale: margins and padding reference a spacing scale (4px/8px base, or the project's token system); no magic numbers.
- Consistency: identical components at the same hierarchy level use identical spacing.
- Component internal padding: consistent within each component type; not ad hoc per instance.
- Section spacing: vertical rhythm between sections follows a deliberate scale; not arbitrary large gaps.
- Nested spacing: spacing reduces appropriately at each nesting level; deeply nested containers do not accumulate excessive padding.
- Edge alignment: content aligns to consistent horizontal edges; no random indentation across sections.

**Dimension 5: Interaction State Completeness**
- Default state: every interactive element has a clear resting appearance.
- Hover state: buttons, links, cards, and interactive elements show visual change on hover.
- Active/pressed state: buttons show feedback on click/tap (scale, color shift, or shadow change).
- Focus state: visible focus ring on keyboard focus (covered by accessibility, but visual quality of the ring matters here).
- Disabled state: visually distinct (reduced opacity, muted color) with `cursor: not-allowed` or equivalent.
- Loading state: interactive elements that trigger async operations show loading feedback (spinner, skeleton, disabled state).
- Error state: form fields and interactive components have a visually distinct error state with error message placement.
- Selected/active state: tabs, toggle groups, and navigation items show which is currently selected.
- Empty state: lists, tables, and content areas have designed empty-state UI, not blank space.

**Dimension 6: Responsive Intentionality**
- Breakpoint behavior: layout changes at breakpoints are deliberate transitions, not collapsed wreckage.
- Content priority: on smaller viewports, content is re-prioritized (not just shrunk); secondary content may be collapsed or removed.
- Navigation adaptation: navigation transforms appropriately (hamburger, bottom nav, etc.) rather than overflowing.
- Image scaling: images scale proportionally; no distortion, no overflow, no cropping that loses meaningful content.
- Table responsiveness: data tables have a responsive strategy (scroll, stack, or progressive disclosure) not just overflow-x.
- Touch adaptation: interactive elements increase in size on touch viewports; no tiny tap targets on mobile.

**Dimension 7: Motion and Animation Discipline**
- Purpose-driven: every animation communicates meaning (transition between states, attention direction, spatial orientation); no decorative-only motion.
- Duration range: UI transitions 150-300ms; entrance animations 200-500ms; no sluggish 1s+ transitions for basic interactions.
- Easing: appropriate easing curves (ease-out for entrances, ease-in for exits); no linear motion on UI elements.
- Consistency: similar interactions use similar motion; buttons do not each have unique animation styles.
- Reduced motion respect: `prefers-reduced-motion: reduce` eliminates or simplifies all animations.
- No animation on load: page content does not play entrance animations that delay perceived readiness.

### AI-Slop Anti-Patterns

Flag each of the following when detected. These are hallmarks of generic AI-generated UI that erodes user trust and product identity:

- **Generic card grid**: Three-column equal-width card layout with icon, title, and 2-line description as the default content structure. Not inherently wrong, but flag when used as the only compositional pattern across multiple sections.
- **Purple/violet gradient hero**: Background gradient using purple-to-blue or violet-to-indigo as the primary visual identity with no connection to the project's brand palette.
- **Icon-in-circle feature grid**: Features presented as circle-contained icon + heading + short description in a uniform grid. Every feature gets identical visual weight regardless of importance.
- **Centered-everything layout**: All content center-aligned: headings, body text, form labels, cards. Body text should be left-aligned for readability.
- **Uniform bubbly border-radius**: Same large border-radius (12px-20px+) on every element: cards, buttons, inputs, images, containers. No variation to indicate hierarchy or function.
- **Decorative blobs and wavy dividers**: Abstract blob shapes, wavy section dividers, or floating gradient orbs used as visual filler with no connection to content or brand.
- **Emoji as design elements**: Emoji used as section icons, feature indicators, or decorative elements in professional/enterprise UI.
- **Generic hero copy pattern**: "Welcome to [Product]. The [superlative] solution for [category]." with a centered CTA button. Swap-test: could any competitor use this same section verbatim?
- **Cookie-cutter section rhythm**: Alternating left-right image+text sections with identical padding, identical font sizes, and identical spacing. Every section the same visual weight.

### When to Use

- During `/gbm.review` when `scope.json` includes UI files.
- As a sub-skill of `gbm-comprehensive-review` for visually significant features.
- When implementing new pages, component libraries, or design system changes.

### Anti-Rationalization Table

| Rationalization | Counter-evidence |
|----------------|------------------|
| "It works, design doesn't matter" | Users judge quality in 50ms. Generic AI-generated UI erodes trust and signals low investment in the product. |
| "We'll polish the design later" | Design debt compounds. Each un-polished component becomes the visual baseline that future components copy. |
| "The design system handles quality" | A design system provides tokens and components, not composition taste. Poor composition with good components still looks generic. |
| "Users don't notice spacing" | Users feel spacing. Inconsistent spacing creates subconscious discomfort and reduces perceived professionalism. |
| "Animations are just decoration" | Motion communicates state changes, spatial relationships, and interaction feedback. Missing motion makes the UI feel broken; excessive motion makes it feel gimmicky. |
| "Dark mode is just inverting colors" | Dark mode requires re-evaluated surfaces, shadows, and contrast. Inverted colors produce washed-out text and flat surfaces. |
| "AI-generated UI is good enough for MVP" | MVP does not mean low quality. First impressions set user expectations permanently. |

### Red Flags

- More than three adjacent sections with identical visual structure (card grid, alternating image+text).
- Colors defined as hex/rgb literals outside the design token system.
- Spacing values that are not multiples of the project's base unit.
- Interactive elements missing hover, focus, or disabled states.
- Animations exceeding 500ms for basic UI transitions.
- Center-aligned body text paragraphs.
- Decorative SVG shapes (blobs, waves) with no semantic connection to content.
- `box-shadow` used inconsistently for elevation (some cards elevated, some flat, no system).
- Border-radius values that vary randomly across similar components.
- Hero sections with gradients not derived from the project's color tokens.

### Output format

For each finding:
```
[SEVERITY] Dimension N: <category>
File: <path>:<line>
Finding: <description>
Required action: <fix or accept-with-rationale>
```

For AI-slop detections:
```
[SEVERITY] AI-Slop: <pattern name>
File: <path>:<line>
Finding: <description>
Required action: <specific improvement to make this intentional, not generic>
```

Severities: CRITICAL | HIGH | MEDIUM | LOW

CRITICAL and HIGH findings block review approval. MEDIUM and LOW are advisory.

AI-slop anti-pattern detections are MEDIUM by default. Escalate to HIGH when three or more distinct AI-slop patterns appear in the same view.

Return in command response only:
- `VISUAL_DESIGN_REVIEW: PASS | NEEDS_ATTENTION | BLOCKED | SKIPPED`
- `Blocking Findings` (CRITICAL/HIGH, grouped by dimension)
- `Advisory Findings` (MEDIUM/LOW, grouped by dimension)
- `AI-Slop Detections` (listed separately with pattern names)
- `Scope and Coverage Notes` (scope precision, design token coverage, missing-context impacts)

### Verification / Exit Criteria

1. Every UI file in `scope.json` has been reviewed across all seven dimensions.
2. AI-slop anti-pattern scan has been applied to all view-level components.
3. All CRITICAL and HIGH findings include `file:line` evidence.
4. No findings are fabricated -- every claim is traceable to source code.
5. Output status reflects the worst finding severity (with AI-slop escalation rule applied).

### Gate note

This skill performs analysis only. `/gbm.review` is responsible for aggregating findings from all review skills and persisting `review-summary.md` and `review-details.md`.

### Discovery rules

- Never fabricate findings. Every claim must include `file:line` evidence.
- Mark uncertain claims as `[INFERRED]` with rationale.
- Do not create, update, or delete files as part of this skill.
