---
description: "After design audit PASS: production-readiness + data wire-up map; writes datamap.md in the component folder next to code — repo-agnostic"
artifacts:
  - path: "<ARTIFACT_DIR>/datamap.md"
    description: "Production dimensions, data wire-up table, LOE tags, promotion checklist mapping; cross-links audit.md"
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
- **`datamap.md`:** lead with a short **Summary**; then **Production readiness** table; then **Data wire-up map** as a markdown table (or bullet rows if tables are awkward)
- **LOE** per wire-up row when useful: **S** = hours, **M** = ~0.5–2 d, **L** = multi-day/epic
- See `_concise-style.md` for full style guide

You are **`/gbm.design.datamap`**: after **`/gbm.design.figma.audit`** passes, produce a **developer-facing** artifact that maps **what the UI shows today** to **data sources, props, and production gaps**. This command does **not** re-implement the screen; it **documents wire-up** so engineering can promote mock/preflight UI to production. **Repo-agnostic** — adapt dimension names and checklist bullets to **`AGENTS.md`**, **`AGENTS.ui.md`**, and **`.gobuildme/memory/design-handoff.context.md`** (or legacy **`agents.ui.md`**).

## Prerequisites

- **`/gbm.design.figma.audit`** should show **Verdict: PASS** at the top of **`ARTIFACT_DIR/audit.md`**. If audit failed or is missing, **stop** and run audit first (unless the user explicitly overrides with documented risk — note that in `datamap.md`).
- **`ARTIFACT_DIR`**: the **leaf feature folder** — same directory as build and audit (TS/CSS + **`build-notes.md`** + **`audit.md`**).
- Read **`ARTIFACT_DIR/build-notes.md`** (or legacy **`plan.md`** / **`touched-files.md`**), **`audit.md`**.
- Read **`.gobuildme/memory/design-handoff.defaults.yaml`** for packages and team notes.
- **Design-tool context (optional):** Use **Figma MCP** (`get_design_context`, screenshot, etc.) **only** when a **Figma URL** was shared earlier in the **same conversation** or appears under **`## Figma`** in **`build-notes.md`** (or legacy **`plan.md`**) and it helps clarify labels, copy, or regions for wire-up. If no such URL exists in chat or those files, **do not** require MCP — infer from **code** + **`build-notes.md`** only.

**Maintainers:** Consumer repos use **this command template** after `gobuildme init`. Pairs with **`design.figma.audit.md`** / **`design.figma.build.md`**; handbook: `docs/handbook/design-to-code-handoff.md` in the GoBuildMe source repo.

## User input

**Arguments:** `$ARGUMENTS` — optional **leaf** **`ARTIFACT_DIR`** (full path or slug + YAML parent, same as audit), notes on **promotion target path** (e.g. final `src/` location vs scaffold), or **ticket ID**. If ambiguous, confirm which directory to use.

## GoBuildMe context (complete before Step 1)

### Artifact directory

1. Resolve repo root (`git rev-parse --show-toplevel` or walk up to `.gobuildme/manifest.json`).
2. **Resolve `ARTIFACT_DIR`** using the **same ordered rules** as **`/gbm.design.figma.audit`** (full path, slug, YAML **`OUTPUT_PATH`**, single-child heuristic, multi-child ask, legacy slug folder).
3. **Require** **`audit.md`** with **Verdict: PASS** and a build marker (**`build-notes.md`** or legacy). If not, stop and run **`/gbm.design.figma.audit`** first (or document override in chat and in `datamap.md`).

**Write `datamap.md` inside `ARTIFACT_DIR`** — same folder as components.

### Configuration injection (placeholders)

**Precedence (later wins for the same key):**

1. **`.gobuildme/memory/design-handoff.defaults.yaml`**
2. **`.gobuildme/memory/design-handoff.context.md`** (or legacy **`agents.ui.md`**)
3. Root **`AGENTS.md`** / **`AGENTS.ui.md`**
4. **`ARTIFACT_DIR/build-notes.md`** (or legacy **`plan.md`**) and **`audit.md`**

| Placeholder | Meaning |
|-------------|---------|
| `OUTPUT_PATH` / `SOURCE_ROOT` | Component folder + broader app layout (from defaults) |
| `PROMOTION_CHECKLIST` | Optional: path or URL from team docs (if not in config, write generic checklist rows and tell the team to map them to their internal README) |

Treat **empty string** YAML values as unset.

---

## For the agent — read first

1. Complete **GoBuildMe context** above before writing `datamap.md`.
2. Scope = paths under **`## Files (this handoff)`** in **`build-notes.md`** when present; else legacy **`touched-files.md`**; else non-artifact sources in **`ARTIFACT_DIR`**. Include obvious siblings (hooks, fixtures, stories) the build added; do not scan the whole repo.
3. **No new tokens or hex in this artifact** — `datamap.md` describes **data and behavior**, not visual design specs (those live in audit/build).
4. Prefer **concrete** rows in the wire-up map: every obvious label, list, image, metric, and CTA target should have a row or a deliberate **N/A**.
5. **Figma MCP:** only when **Prerequisites** allow (URL in this conversation or **`## Figma`** / legacy **`plan.md`**); otherwise skip MCP entirely.

---

# Design datamap (dev wire-up)

## Step 1 — Branch guard

**If the workflow or system message says branching is handled elsewhere, skip this step.**

Otherwise: confirm current branch is **not** `main` / `master` (or document exception in `datamap.md`). Same expectation as build/audit.

---

## Step 2 — Load scope

1. Build the **file list** per scope rules above.
2. Skim **`build-notes.md`** (**`## Layout`**, **`## Ambiguity`**) for sections and open items; use legacy **`plan.md`** if that is all that exists.
3. Skim **`audit.md`** (PASS summary only — do not duplicate the full fidelity write-up; cross-link).

---

## Step 3 — Code pass (data and production signals)

For each scoped implementation file (components, pages, stories, tests if present):

- Identify **hardcoded strings**, **inline arrays/objects**, **placeholder images**, **work-in-progress or mock** comments, and **props** that still use demo values.
- Note **loading / error / empty** handling: present, missing, or stubbed.
- Note **i18n** pattern if visible (e.g. translation keys vs raw strings); if unknown, mark **TBD**.
- Note **analytics** hooks or event names if visible; else **TBD**.
- Note **a11y** risks called out in code (or missing labels on interactive elements) briefly.

---

## Step 4 — Write `ARTIFACT_DIR/datamap.md`

Use this structure (adapt headings if the project uses different terminology).

### 4.1 — Summary

- **Handoff:** link or path to **`audit.md`** (and **`build-notes.md`** if useful).
- **Scope:** bullet list of primary files (from **`## Files (this handoff)`** or legacy list).
- **Intent:** one paragraph — this doc is for **engineering wire-up**, not design sign-off.

### 4.2 — Production readiness dimensions

Score each dimension **High / Medium / Low / N/A** with one line of evidence (path or behavior). Use this baseline set; **drop** rows that do not apply to the stack, **add** rows required by **`design-handoff.context.md`** / **`AGENTS.md`**.

| Dimension | Prod bar (adapt) |
|-----------|------------------|
| **Shipping** | Under agreed app path; routed or embedded; imports resolve. |
| **Data** | Real sources (API, hooks, store); typed props; no permanent demo-only data in shipped paths. |
| **States** | Loading, error, empty where product needs them. |
| **i18n** | Keys or team-standard i18n; formatting (dates, currency) called out if relevant. |
| **a11y** | Labels, headings, control roles match intent. |
| **Tests** | Unit/integration/story tests present or ticketed. |
| **Stories** | Default + key states for design-system or Storybook consumers. |
| **Analytics** | Events instrumented or explicitly N/A with reason. |
| **Media** | Production URLs, CDN, or image pipeline — not only expiring placeholder or design-export URLs. |

Optional: **Shippable-as-is score** (ordinal /10) for **preflight vs promoted** paths if the repo uses that pattern — label the meaning.

### 4.3 — Data wire-up map (primary table)

For each **region or component** that shows user-visible or dynamic data, add a row:

| Region / UI | Value today | Type | Suggested prop / shape | Source | LOE | Notes |
|---------------|-------------|------|------------------------|--------|-----|-------|
| (example) Hero title | `"Welcome"` constant | plain text | `title: string` | TBD | S | i18n key TBD |

**Columns:**

- **Region / UI** — Section or component name (align with **`build-notes.md`** **`## Layout`** when possible).
- **Value today** — What the code shows now (constant, mock, placeholder).
- **Type** — money, count, plain text, image URL, list, enum, boolean, date, etc.
- **Suggested prop / shape** — e.g. `items: Item[]`, `heroImageUrl: string`.
- **Source** — `mock`, `TBD`, or concrete (GraphQL field, hook, REST path) when known.
- **LOE** — **S** / **M** / **L** when it helps planning; else leave empty.
- **Notes** — i18n, formatting, edge cases, loading/empty behavior.

### 4.4 — Promotion / engineering checklist mapping

- If the project documents a **promotion** or **eng handoff** checklist (e.g. in `AGENTS.md`, a `README` under a preflight folder, or **`design-handoff.context.md`**), **map** each relevant finding from Step 3 to that checklist (checked / open / N/A).
- If **no** such doc exists, emit a **generic** checklist (props typed, no stray `console.*`, stories for key states, tests or ticket, a11y on interactive elements, no demo imports in production entry) and state that the team should replace it with their canonical list later.

### 4.5 — Related docs

Link **`audit.md`**, **`build-notes.md`** (or legacy **`plan.md`** / **`touched-files.md`**), and optional **`code-audit.md`** / **`visual-compare.md`** if present.

---

## Step 5 — Finish

- Post a short chat summary: path to **`datamap.md`**, row count in the wire-up map, top **three** engineering follow-ups.
- Do **not** open a PR from this command — that is **`/gbm.design.pr`**.

---

## Next Steps

- Run **`/gbm.design.pr`** to open the PR; include a **Data wire-up** subsection with a **one-line** repo-relative path to **`datamap.md`** in the component folder.
- Help: **`/gbm help design-handoff`**

**Running the next command = approval to proceed** with any gates that command defines.
