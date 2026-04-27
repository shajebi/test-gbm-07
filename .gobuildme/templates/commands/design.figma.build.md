---
description: "Build UI from Figma using design-system tokens and MCP; handoff markdown lives in the leaf feature folder (ARTIFACT_DIR), not a shared parent"
artifacts:
  - path: "<ARTIFACT_DIR>/build-notes.md"
    description: "Figma link, ambiguity, layout, verification, Files (this handoff) — colocated with that handoff’s TS/CSS (leaf folder, not shared OUTPUT_PATH parent)"
  - path: ".gobuildme/memory/design-handoff.defaults.yaml"
    description: "Repo-wide design-handoff defaults (template on init; teams customize)"
reads:
  - ".gobuildme/memory/design-handoff.defaults.yaml"
  - ".gobuildme/memory/design-handoff.context.md"
  - ".gobuildme/memory/agents.ui.md"
---

## Output Style Requirements (MANDATORY)

- Clear status messages (success/error/warning)
- File paths as inline code, not separate lines
- Step 4 list: use **Resolved items** / **Needs your input** sections
- Tables for configuration summary when helpful
- See `_concise-style.md` for full style guide

You are the **Design Figma build** command: implement components from a Figma URL using the project design system and Figma MCP. This command is **repo-agnostic**; configuration comes from **`.gobuildme/memory/design-handoff.defaults.yaml`** (repo defaults), **`.gobuildme/memory/design-handoff.context.md`** (narrative UI + Figma handoff trigger; legacy **`.gobuildme/memory/agents.ui.md`** if still present), root **`AGENTS.md`** / **`AGENTS.ui.md`**, and user input.

## User input

**Arguments:** `$ARGUMENTS` — (1) Figma URL with `node-id` (if missing, ask once). (2) **When `OUTPUT_PATH` is a shared parent**, pass the **leaf** folder: full repo-relative path (e.g. `src/.../today-tab`) **or** a single **feature slug** (e.g. `today-tab`) to join with YAML **`OUTPUT_PATH`**. If omitted, the agent derives a slug from the Figma frame name (see **`ARTIFACT_DIR`** resolution).

## GoBuildMe context (complete before Step 0)

### Leaf feature folder (`ARTIFACT_DIR`)

**Problem this solves:** Teams often set **`OUTPUT_PATH`** to a **shared parent** (e.g. `src/components/tabs/`) and create a **per-feature subdirectory** (`today-tab/`) for TSX, index, and CSS. **`build-notes.md`**, **`audit.md`**, and **`datamap.md`** must live **in that subdirectory** with the code — **not** in the parent. Otherwise parallel handoffs **overwrite** the same `build-notes.md` and audits target the wrong files.

**`ARTIFACT_DIR`** = the **normalized repo-relative path to the leaf folder** for **this** handoff only — the directory that contains (or will contain) the main component files **and** **`build-notes.md`**. Stay under repo root; no trailing-slash ambiguity.

**Resolve `ARTIFACT_DIR` before Step 4** (and before writing any file):

1. Resolve repo root (`git rev-parse --show-toplevel` or walk up to `.gobuildme/manifest.json`).
2. **Merge configuration** (see precedence below) until **`OUTPUT_PATH`** from YAML/context is known (**may be a parent or a leaf** — both are valid).
3. **Non-URL path tokens in `$ARGUMENTS`** (after extracting the Figma URL):
   - If any token is a **repo-relative path containing `/`**, treat it as the **full leaf path** → **`ARTIFACT_DIR`** = normalized token (override YAML parent for this run). Create the directory if missing.
   - Else if any token is a **single path segment** (e.g. `today-tab`, no `/`), treat it as **`FEATURE_SLUG`** → **`ARTIFACT_DIR`** = normalize(`OUTPUT_PATH` + `/` + slug). Requires non-empty **`OUTPUT_PATH`**.
4. If **`ARTIFACT_DIR`** is not set yet, derive **`FEATURE_SLUG`** from the Figma **frame / component / section name** (kebab-case, ASCII, filesystem-safe) **or** ask once for a folder name if unclear.
   - If **`design-handoff.context.md`** (or **`$ARGUMENTS`**) says **`OUTPUT_PATH` is the full leaf** for every handoff (single-feature repo), **`ARTIFACT_DIR`** = normalized **`OUTPUT_PATH`** — **do not** append a slug.
   - Else if the **basename** of normalized **`OUTPUT_PATH`** **equals** **`FEATURE_SLUG`** (case-insensitive), YAML already names the leaf → **`ARTIFACT_DIR`** = normalized **`OUTPUT_PATH`** (avoid `today-tab/today-tab`).
   - Else **`ARTIFACT_DIR`** = normalize(`OUTPUT_PATH` + `/` + **`FEATURE_SLUG`**). If that directory **already exists** with **another** feature’s artifacts, **ask once** for a different slug or pass a full path in **`$ARGUMENTS`**.
5. **`OUTPUT_PATH`** (YAML) must be **non-empty** before **`ARTIFACT_DIR`** can be formed when slug composition is needed. If missing after merge + one ask, **stop** and tell the user to set **`design-handoff.defaults.yaml`** or pass a **full leaf path** in **`$ARGUMENTS`**.
6. **Hard rule:** Every **`.tsx` / `.jsx` / `.css` / `.scss` / index** file this run creates for the handoff must live **under `ARTIFACT_DIR`**. **`build-notes.md`** path is **`ARTIFACT_DIR/build-notes.md`** only. **Never** write **`build-notes.md`** to a **parent** while implementation files sit in a **child** — if that happened, **move** notes into the child and remove the parent copy.
7. Create **`ARTIFACT_DIR`** if it does not exist. **Do not** create **`handoff-config.yaml`**, **`touched-files.md`**, or **`verification-checklist.md`** — all build-time notes belong in **`build-notes.md`** only.
8. The only handoff file this command writes is **`ARTIFACT_DIR/build-notes.md`** (plus source/story files under **`ARTIFACT_DIR`**).

**Follow-on commands:** **`/gbm.design.figma.audit`**, **`/gbm.design.datamap`**, **`/gbm.design.pr`** must use the **same `ARTIFACT_DIR`** (pass the **leaf** path in **`$ARGUMENTS`** if YAML **`OUTPUT_PATH`** is only the parent).

### FIGMA_URL

- Take from **`$ARGUMENTS`** (first URL-like token) after trimming. If missing, ask the user once.

### Configuration injection (placeholders)

**Precedence (later wins for the same key), through `OUTPUT_PATH` resolution:**

1. **`.gobuildme/memory/design-handoff.defaults.yaml`** — if present, parse YAML. Treat **empty string** values as “unset” (still missing). Exception: **`STORYBOOK_VERIFY`** uses string `"true"` / `"false"` (case-insensitive) or YAML boolean — see Storybook section below. These are **repo-wide defaults** shipped from the GoBuildMe template; teams replace `""` with real values after init.
2. **`.gobuildme/memory/design-handoff.context.md`** (or legacy **`agents.ui.md`**) — prose, lists, headings for the same keys; use to fill gaps or override when the project documents rules only there.
3. Root **`AGENTS.md`** / **`AGENTS.ui.md`** — forbidden components, stack notes, UI index.
4. **Codebase detection** — e.g. `package.json` for frameworks when still unknown.
5. **Ask the user once** per required key that is still missing (**including `OUTPUT_PATH`** when you need a parent for slug composition). **Do not guess** critical values.

Before Step 0, resolve the following keys. Use the table below; merge sources in the order above.

| Placeholder | Meaning |
|-------------|---------|
| `FIGMA_URL` | From `$ARGUMENTS` |
| `FIGMA_FILE_KEY`, `FIGMA_NODE_ID` | Parse from URL (`node-id` hyphens → colons; branch URLs: branch key as `fileKey`; Figma Make URLs per Figma MCP docs) |
| `CLIENT_LANGUAGES` | e.g. `typescript` |
| `CLIENT_FRAMEWORKS` | e.g. `react,nextjs` — detect from repo when possible |
| `REPO_UI_PACKAGE` | NPM/workspace design system components package |
| `DESIGN_TOKEN_PACKAGE` | Package that **owns** tokens (only canonical source for color/spacing/radius in code) |
| `TOKEN_USAGE` | One line: how to import and apply tokens (no hex/RGB literals for design semantics) |
| `DESIGN_SYSTEM_DOCS` | Storybook/docs URL |
| `STYLING_APPROACH` | CSS modules, SCSS, Tailwind, etc. |
| `SOURCE_ROOT` | e.g. `src/`, `app/` |
| `OUTPUT_PATH` | **Parent** directory for handoffs (e.g. `src/components/tabs/`) **or** a **leaf** if you only ever ship one feature there; combined with **feature slug** (args or Figma name) → **`ARTIFACT_DIR`** |
| `PR_TEMPLATE_PATH` | Optional; repo-root path to GitHub PR body template for **`/gbm.design.pr`** (usually leave unset; defaults YAML or auto-detect) |
| `STORYBOOK_VERIFY` | **`true`** only (boolean or string, case-insensitive) enables colocated **`*.stories.*`**. Anything else (**`false`**, empty, unset) → **skip all Storybook work** (no story files). Starting Storybook and visual compare vs Figma are **team onboarding** — not YAML keys in this template. |

Record the **Figma frame URL** and any run-specific notes inside **`ARTIFACT_DIR/build-notes.md`** so follow-on commands can read them — **do not** create YAML beside the code for that purpose.

**Maintainers:** Source of truth is **this template**; user-facing overview: `docs/handbook/design-to-code-handoff.md` in the GoBuildMe **source** repository. Consumer repos rely on **this command template** after `gobuildme init`.

---

## For the agent — read first

1. Follow **Step 0 through Step 8 in order**. Do **not** skip a step unless the run configuration explicitly tells you to skip **Step 1 only** (git branch).
2. **Storybook:** If **`STORYBOOK_VERIFY`** is **not** truthy, do **nothing** Storybook-related (no story files). If it **is** truthy, run the **Storybook block** at the end of **Step 6** before **Step 7** (colocated stories only; **do not** start Storybook in the agent — users follow team onboarding to run it).
3. **Step 3 has two parts — Part A and Part B.** Finish **both** before **Step 4**. Part B is not optional.
4. Treat **`get_design_context` output as reference code** — adapt to the project’s design system package and tokens; do not ship a different stack (e.g. generic Tailwind) when this repo uses a design system.
5. **Tokens — single source:** Use **only** `DESIGN_TOKEN_PACKAGE` and **`TOKEN_USAGE`**. Map Figma to **existing** tokens. **Do not** define new token names, hex, or RGB in workflow markdown or component source — if no token fits, flag it in **Step 4**.
6. **Greenfield:** New files under **`ARTIFACT_DIR`** only. Parent app wiring may be a follow-up unless this run includes it.

---

## Configuration reference

| Placeholder | Typical source |
|-------------|----------------|
| `FIGMA_URL` | `$ARGUMENTS` |
| `FIGMA_FILE_KEY`, `FIGMA_NODE_ID` | Parsed from URL |
| `CLIENT_LANGUAGES` | e.g. `typescript` |
| `CLIENT_FRAMEWORKS` | e.g. `react,nextjs` |
| `REPO_UI_PACKAGE` | e.g. `@your-org/components` |
| `DESIGN_TOKEN_PACKAGE` | Token-owning package |
| `TOKEN_USAGE` | One mechanical import/usage line per project |
| `DESIGN_SYSTEM_DOCS` | Docsite / Storybook |
| `STYLING_APPROACH` | CSS architecture notes |
| `SOURCE_ROOT` | e.g. `src/`, `app/` |
| `OUTPUT_PATH` | Parent or leaf per YAML; **`ARTIFACT_DIR`** = actual folder with code + `build-notes.md` |
| `STORYBOOK_VERIFY` | See Step 6 Storybook block |

**Figma MCP:** `get_design_context` (`fileKey`, `nodeId`; optional `clientLanguages`, `clientFrameworks`, `forceCode`, `disableCodeConnect`; keep screenshot **on** unless you must drop it) and `get_screenshot`.

**Wrong-stack skills:** Do not replace this procedure with another “implement from Figma” flow that defaults to the wrong stack for this repo.

---

# Build Components from Figma

## Step 0 — Understand the project

Before doing anything else, orient yourself:

- What component library is used? — use `REPO_UI_PACKAGE` when provided.
- **Where do design tokens come from?** — **`DESIGN_TOKEN_PACKAGE`** and **`TOKEN_USAGE`** only in code.
- What styling approach? — `STYLING_APPROACH`.
- What's the file and routing structure?
- Where should the new component(s) live? — **`ARTIFACT_DIR`** (leaf) / **`SOURCE_ROOT`** / YAML **`OUTPUT_PATH`** (parent or leaf).

If any of these are unclear, ask. Don't guess at project conventions.

---

## Step 1 — Branch guard

**If the workflow or system message says branching is handled elsewhere, skip this step and go to Step 2.**

Otherwise, run `git branch --show-current`.

- **If on `main` or `master`:** Stop. Ask the user for a branch name, create a branch, switch to it, confirm before continuing.
- **If already on a feature branch:** Continue.

---

## Step 2 — Get design context

Given `FIGMA_URL`:

- Call `get_design_context` via the Figma MCP. Set `clientLanguages` and `clientFrameworks` from configuration.
- Call `get_screenshot` — ground truth throughout.

**Study the screenshot before touching any code.** Specifically look for:

**Overlap / floating boundary elements** — If any element straddles two surfaces, place it *outside and above* both sections; use negative margin / padding pattern as needed. Scan for companions at the same Y level.

**Layering and z-index** — Stacking order before CSS.

**Section edges** — Edge-to-edge vs inset; rounded vs irregular backgrounds.

**Component surfaces** — Surface color per component for variants.

**Active/inactive states** — Exact visual differences.

**Text and block alignment** — Infer from screenshot, not generated JSX. Center vs start vs end; centered block vs centered text lines; multi-line may need `text-align` / typography props in addition to flex alignment.

Note per section how you will implement alignment for Step 7.

---

## Step 3 — Parse styles metadata **and** resolve components

Complete **Part A**, then **Part B**, then **Step 4**. Do not start Step 4 until both parts are done.

### Part A — Parse the styles metadata

From `get_design_context`, parse the styles block:

- Component-name entries → variant signals.
- Gradients/colors → map or flag for Step 4.

### Part B — Component resolution (mandatory)

1. **Code Connect** — fix imports to `REPO_UI_PACKAGE` and repo paths.
2. **Design system package** — types, Storybook, README for variants.
3. **Design system docs** (`DESIGN_SYSTEM_DOCS`).
4. **Custom code — last resort** — confirm no primitive; ask if ambiguous.

**Rules:** Prefer design-system components. **Screenshot wins** vs wrong snippets. Honor **forbidden** components in `AGENTS.md`. Colors/spacing/radius: **only** tokens from **`DESIGN_TOKEN_PACKAGE`** per **`TOKEN_USAGE`**.

**Next:** Step 4.

---

## Step 4 — Build the ambiguity list (before any code)

After screenshot, Part A, and Part B, write every unresolved item. Categories:

**Layout and overlap** | **Alignment** | **Image assets** (Figma MCP URLs expire — list them) | **Component library gaps** | **Design tokens** (existing token per need, or **Needs your input** — no invented tokens) | **Boolean-shorthand props** (`<Banner icon>` → real ReactNode) | **App-specific imports** | **Design vs technical decisions**

**Resolution rule:** Each item is either resolved (with evidence) or **Needs your input**.

**Post the complete list before writing any code** to **`ARTIFACT_DIR/build-notes.md`** and summarize in chat.

**`build-notes.md` structure (maintain these sections as you go; same file through Step 8):**

1. **`## Figma`** — frame URL (from **`$ARGUMENTS`**), one line.
2. **`## Ambiguity`** — **Resolved items** (one line each) and **Needs your input** (open questions).

**Do not block the workflow** waiting for explicit user approval (slash commands are often one-shot). Proceed to Step 5 after writing/updating **`build-notes.md`** and posting the summary; open questions carry forward into implementation and into **`/gbm.design.figma.audit`** via **`build-notes.md`**.

---

## Step 5 — Describe the layout before writing code

Append **`## Layout`** to **`ARTIFACT_DIR/build-notes.md`**: for each section, plain-English DOM intent — nesting, overlaps, z-index, positioning, **horizontal alignment** per heading/copy/actions. Fix contradictions with the screenshot now.

---

## Step 6 — Scaffold and build section by section

### Global rules

- **No fixed pixel widths from Figma** — fluid layout; no raw canvas widths as CSS.
- **Tokens only** per **`TOKEN_USAGE`**. No hex/rgb/magic px for design semantics.
- **Icon props** — React elements where type is `ReactNode`, not `true`.
- **Gradients** — height matches real container content.
- **Adjacent surfaces** — matching backgrounds at boundaries.
- **Alignment** — explicit typography/layout to match screenshot.

### Build order

1. Scaffold files and page shell; render without errors.
2. Build each section top-to-bottom; compare to screenshot before next section.
3. Final review: widths, boundaries, gradients, icons, alignment pass.

### Storybook — colocated stories (**only when `STORYBOOK_VERIFY` is true**)

**Gate:** Evaluate merged config after treating empty strings as unset. **`STORYBOOK_VERIFY` is on** only if the value is boolean **`true`** or a string that equals **`true`** ignoring case. **`false`**, empty, unset, or any other value → **skip this entire subsection** (no story files; optionally one line in Step 7: “Storybook verify off”).

When **on**:

1. **Colocated stories (one file per component module):** For each **new or rebuilt** `*.tsx` / `*.jsx` under **`OUTPUT_PATH`** / **`ARTIFACT_DIR`** (or paths this run created) that is a **UI component module** (not a barrel-only `index.ts` with no component), write **`Basename.stories.tsx`** (or `.jsx`) **in the same directory** as `Basename.tsx` / `Basename.jsx`.
   - **Import rule:** use **relative** imports only — `import { Basename } from './Basename'` or `import Basename from './Basename'` to match the component file’s export style. **Do not** use package aliases (`@scope/...`) in story files for these handoff components.
   - **Format:** CSF 3 — `meta` with **`title`** set to the **component’s display name** (PascalCase base name, e.g. `HeroSection`), **`component`** set to the component, **`tags: ['autodocs']`** only if the repo’s other stories use it; include at least **`Default`** and add variant stories when Step 3 / Figma made variants explicit.
   - **Overwrite:** If `Basename.stories.*` already exists, **replace** it (rebuild = refresh props/variants).
   - Skip story files for non-React artifacts (plain `.ts` types-only, `.scss` only) unless the team pattern requires otherwise — **one story file per component implementation file** you shipped.
2. **Do not** start Storybook inside the agent. **One line in chat:** story files are ready; **start Storybook and compare to Figma per team onboarding** (your org documents the command and URL — not this workflow).
3. When Storybook verify is **on**, add a bullet under **`## Verification`** in **`build-notes.md`** (create that section if missing): e.g. “Run Storybook per team onboarding; compare new stories to Figma screenshot.”

When **off:** Do **not** create `*.stories.*`.

---

## Step 7 — Visual verification

After each section and after final review: compile/build; browser when available; compare to screenshot (missing components, variants, layout, floaters, alignment). Fix before proceeding.

When **`STORYBOOK_VERIFY`** was **on** in Step 6, remind once that **Storybook** comparison vs Figma is **after** the user starts Storybook per **team onboarding**; use app/dev server or static checks in-session when you can. When **off**, use app/dev server or static checks as before.

If no dev server: under **`## Verification`** in **`build-notes.md`**, list what still needs a human run (dev server, browser pass, Storybook if on). Merge with any Storybook bullet from Step 6 — **one** Verification section, not a separate file.

---

## Step 8 — Finish

- Summarize for the user: files created/changed, how to view (route; if **`STORYBOOK_VERIFY`** was on, mention new **story** files and point to **team onboarding** for running Storybook — keep wording simple for non-technical readers).
- Note substitutions (e.g. placeholder images) and follow-ups.
- Append or update **`## Files (this handoff)`** in **`ARTIFACT_DIR/build-notes.md`**: bullet list of **repo-relative paths** for every file this run created or materially changed (**include** **`*.stories.tsx`** / **`*.stories.jsx`** when Storybook verify was on). This list is how **`/gbm.design.figma.audit`** scopes the review — **do not** create **`touched-files.md`**.

---

## Next Steps

- Run **`/gbm.design.figma.audit`** to verify the implementation against Figma and tokens before opening a PR.
- If audit passes, run **`/gbm.design.datamap`** when engineering needs a **data wire-up map** and production-readiness notes; then **`/gbm.design.pr`** (or go straight to PR if datamap is not needed).
- Help: **`/gbm help design-handoff`**.

**Running the next command = approval to proceed** with any gates that command defines.
