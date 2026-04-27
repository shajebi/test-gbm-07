# Design handoff — context for agents

**Companion to** **`.gobuildme/memory/design-handoff.defaults.yaml`**: use the YAML for machine-readable keys; use **this file** for narrative UI rules, patterns, and the **Figma URL → handoff** trigger. **Repo-root `AGENTS.ui.md`** is the primary index for design-system pointers; link from there to this file when your team uses it.

## Design system reference

Document where your design system and tokens live so Figma and implementation workflows stay aligned. Prefer concrete values the agent can use without guessing.

**Machine-readable keys:** Fill **`.gobuildme/memory/design-handoff.defaults.yaml`** (same keys below) for stable parsing; keep **this file** for narrative rules and the Figma URL trigger. Empty strings in the YAML mean “not set yet.”

- **REPO_UI_PACKAGE** — NPM/workspace package for components (e.g. `@your-org/components`)
- **DESIGN_TOKEN_PACKAGE** — Package that owns color/spacing/radius tokens
- **TOKEN_USAGE** — One line: how to import and apply tokens (no hex/RGB literals for design semantics)
- **DESIGN_SYSTEM_DOCS** — Storybook or docs URL
- **STYLING_APPROACH** — e.g. CSS Modules + SCSS, Tailwind, etc.
- **SOURCE_ROOT** — App source root (e.g. `src/`)
- **OUTPUT_PATH** — Either a **shared parent** (e.g. `src/components/tabs/`) plus a **per-feature subfolder** (`today-tab/`) for code + `build-notes.md`, **or** a single **leaf** if one feature per path. Handoff markdown must sit **next to** that feature’s TS/CSS, not alone in a parent when children hold the code.

## Figma URL and design handoff

When the user shares a **Figma URL** (e.g. `figma.com/design/...` with a `node-id`):

1. **Confirm** they want to run the **design handoff workflow** (Figma → implement → audit → PR for developers).
2. If they agree, run **`/gbm.design.figma.build`** with the URL in arguments, then **`/gbm.design.figma.audit`** (writes **`audit.md`** next to the code), then optionally **`/gbm.design.datamap`** for **`datamap.md`**, then **`/gbm.design.pr`** when ready—or follow the same sequence in one session by executing those command templates in order.
3. If **`design-handoff.defaults.yaml`** (or this file’s key list) is missing required package/token fields, ask the user to fill them before starting heavy implementation.

## Component and pattern rules

<!-- Add project-specific UI component usage, patterns, and constraints. -->
