---
description: "Audit Figma-to-code handoff: design-system compliance, visual fidelity (scored), gate before PR — writes audit.md in the same component folder as build"
artifacts:
  - path: "<ARTIFACT_DIR>/audit.md"
    description: "Verdict PASS/FAIL, fidelity score /10, in-band status, findings, blockers"
  - path: "<ARTIFACT_DIR>/code-audit.md"
    description: "Optional; DS scores, gaps, Figma link, fidelity table when user wants a split artifact"
  - path: "<ARTIFACT_DIR>/visual-compare.md"
    description: "Optional; screenshot methodology, visual deltas, pixel-diff notes"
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
- **`audit.md`:** lead with **Verdict**, **score**, **band** (see below); then bullets
- If **FAIL**: list blockers; do **not** suggest `/gbm.design.pr` until resolved
- See `_concise-style.md` for full style guide

You are the **Design Figma audit** command: verify the output of **`/gbm.design.figma.build`** (design-system compliance and visual fidelity vs Figma) before opening a PR for developers. This command is **repo-agnostic**; configuration comes from **`.gobuildme/memory/design-handoff.defaults.yaml`**, **`.gobuildme/memory/design-handoff.context.md`** (or legacy **`agents.ui.md`**), root **`AGENTS.md`** / **`AGENTS.ui.md`**, **`ARTIFACT_DIR/build-notes.md`**, and user input — same core precedence as **`/gbm.design.figma.build`** (defaults → context → agent briefs; build notes for Figma URL and open questions).

## Prerequisites

- **`ARTIFACT_DIR`**: the **leaf feature folder** from the build step — same directory as the TS/CSS and **`build-notes.md`** (often **`OUTPUT_PATH`/`feature-slug`** when YAML **`OUTPUT_PATH`** is a shared parent).
- Read **`ARTIFACT_DIR/build-notes.md`** (or legacy **`plan.md`** from older runs).
- Read **`.gobuildme/memory/design-handoff.defaults.yaml`** for repo token/UI defaults and **`FIDELITY_MIN`**.
- Read **`.gobuildme/memory/design-handoff.context.md`** (or legacy **`agents.ui.md`**) and **`AGENTS.md`** / **`AGENTS.ui.md`** for forbidden components and token rules.
- Figma: re-fetch **`get_screenshot`** (and optionally **`get_design_context`**) for the same frame URL (**`## Figma`** in **`build-notes.md`**, or legacy **`plan.md`**, or **`$ARGUMENTS`** — ask once if missing).

**Maintainers:** Consumer repos use **this command template** after `gobuildme init`. Chain context: `templates/commands/design.figma.build.md` and `docs/handbook/design-to-code-handoff.md` in the GoBuildMe source repo.

## User input

**Arguments:** `$ARGUMENTS` — optional notes, explicit repo-relative **`ARTIFACT_DIR`** (**leaf** folder — same as build, e.g. `.../today-tab`), **feature slug** (single segment; combined with YAML **`OUTPUT_PATH`** like build), or **Figma URL** if not in **`build-notes.md`**. If ambiguous, confirm which folder to audit.

## GoBuildMe context (complete before Step 1)

### Artifact directory (leaf folder — same rules as build)

**Handoff marker:** a directory qualifies if it contains **`build-notes.md`** **or** (legacy) **`plan.md`** **or** **`touched-files.md`**.

1. Resolve repo root (`git rev-parse --show-toplevel` or walk up to `.gobuildme/manifest.json`).
2. **Resolve `ARTIFACT_DIR`** in order (mirror **`/gbm.design.figma.build`**):
   - **Full repo-relative path** in **`$ARGUMENTS`** (non-URL token containing `/`) that contains a handoff marker → use it.
   - **Single-segment slug** in **`$ARGUMENTS`** (e.g. `today-tab`) → **`ARTIFACT_DIR`** = normalize(`OUTPUT_PATH` + `/` + slug) from **`.gobuildme/memory/design-handoff.defaults.yaml`**, if that path contains a marker.
   - Else **`P`** = normalized **`OUTPUT_PATH`** from defaults. If **`P`** contains a handoff marker → **`ARTIFACT_DIR`** = **`P`**.
   - Else if **`P`** exists and **exactly one** **immediate child subdirectory** contains a handoff marker → **`ARTIFACT_DIR`** = that child (helps when the user forgot to pass the leaf path).
   - Else if **multiple** children contain markers → stop; ask the user to pass the **leaf** folder path (e.g. `src/.../today-tab`).
   - **Legacy:** **`.gobuildme/specs/design-handoff/<slug>/`** with a handoff marker (`feature/foo-bar` → `foo-bar`, or `figma-handoff`).
3. **Require** a resolved **`ARTIFACT_DIR`** with a marker file. If missing, stop — run **`/gbm.design.figma.build`** first or pass the **same leaf path** you used for build.

**Write `audit.md` inside `ARTIFACT_DIR`** — same folder as the components, never a parent-only stash path.

### Configuration injection (placeholders)

**Precedence (later wins for the same key):**

1. **`.gobuildme/memory/design-handoff.defaults.yaml`**
2. **`.gobuildme/memory/design-handoff.context.md`**
3. Root **`AGENTS.md`** / **`AGENTS.ui.md`**
4. **`ARTIFACT_DIR/build-notes.md`** (or legacy **`plan.md`**) — Figma URL, ambiguity, layout; **Needs your input** items must appear in **`audit.md`** Findings (or **Build / open questions**) when still open
5. **`$ARGUMENTS`**
6. **Ask the user once** per critical missing value (e.g. no Figma URL anywhere).

| Placeholder | Meaning |
|-------------|---------|
| `FIGMA_URL` | Frame link with `node-id` when available (`## Figma` in **`build-notes.md`**, legacy **`plan.md`**, or `$ARGUMENTS`) |
| `FIGMA_FILE_KEY`, `FIGMA_NODE_ID` | Parse from URL (hyphens → colons in node id; branch URLs: branch key as `fileKey`) |
| `REPO_UI_PACKAGE` | Design system components package |
| `DESIGN_TOKEN_PACKAGE` | Package that owns tokens |
| `TOKEN_USAGE` | How to import and apply tokens (no hex/RGB for design semantics) |
| `DESIGN_SYSTEM_DOCS` | Storybook/docs URL |
| `STYLING_APPROACH` | CSS architecture |
| `CLIENT_LANGUAGES` / `CLIENT_FRAMEWORKS` | For Figma MCP if used |
| `FIDELITY_MIN` | Minimum **visual fidelity** score (0–10) for **in band** / **PASS** when a score is assigned; **empty or unset → use `8.5`** as default minimum |

Treat **empty string** YAML values as unset (same as build).

---

## For the agent — read first

1. Complete **GoBuildMe context** above before auditing.
2. Build the **audit file list** from **`## Files (this handoff)`** in **`build-notes.md`** when present; if missing or incomplete, include all obvious implementation files in **`ARTIFACT_DIR`** (`*.tsx`, `*.jsx`, `*.css`, `*.scss`, `*.stories.*`, etc.) **excluding** handoff markdown (`build-notes.md`, `audit.md`, `datamap.md`, `pr-notes.md`, `pr-url.txt`, optional split audit files). Legacy: if only **`touched-files.md`** exists, use it as the list.
3. Re-fetch Figma via MCP when possible — **screenshot is ground truth** for fidelity.
4. **Tokens:** implementation must follow **`DESIGN_TOKEN_PACKAGE`** and **`TOKEN_USAGE`** only; flag invented hex/px for design semantics.
5. **`audit.md` header is mandatory** (Verdict, score, band) — see Step 5.

---

## Configuration reference

| Placeholder | Typical source |
|-------------|----------------|
| `FIGMA_URL` | **`build-notes.md`** (`## Figma`), legacy **`plan.md`**, or `$ARGUMENTS` |
| `FIDELITY_MIN` | `design-handoff.defaults.yaml`; default **8.5** |
| `REPO_UI_PACKAGE`, `DESIGN_TOKEN_PACKAGE`, `TOKEN_USAGE` | Merged YAML + `design-handoff.context.md` |

**Figma MCP:** `get_screenshot` (required when `FIGMA_FILE_KEY` / `FIGMA_NODE_ID` resolve); `get_design_context` optional for structure/Code Connect comparison.

---

# Design Figma audit

## Step 1 — Branch guard

**If the workflow or system message says branching is handled elsewhere, skip this step.**

Otherwise: confirm current branch is **not** `main` / `master` (or document exception in `audit.md`). Same expectation as build.

---

## Step 2 — Load scope and context

1. Read **`ARTIFACT_DIR/build-notes.md`** (or legacy **`plan.md`** + **`touched-files.md`**). If **Needs your input** (or equivalent) has open items, include them in **`audit.md`** under **Findings** or **Build / open questions** (do not drop them).
2. Build the **file list** per **GoBuildMe context** (Files section or directory scan).
3. Merge config keys per the table above; resolve **`FIDELITY_MIN`** as a number (default **8.5**).

---

## Step 3 — Figma refresh

When **`FIGMA_URL`** (or file key + node id) is available:

- Call **`get_screenshot`** for the same frame the build targeted.
- Optionally call **`get_design_context`** to compare structure, Code Connect snippets, and export vs **`REPO_UI_PACKAGE`** usage.

If **no** Figma URL can be resolved: set visual fidelity to **`N/A`** in `audit.md`, explain why, and rely on **DS compliance + Storybook/browser** notes if the user provides them; **PASS** must not claim pixel parity without a compare path.

---

## Step 4 — Design system compliance

For each audited file, score dimensions **High / Medium / Low** with short notes (adapt depth to request).

| Dimension | What to check |
|-----------|----------------|
| **DS components** | Imports from **`REPO_UI_PACKAGE`** (or project rules in **`design-handoff.context.md`**); props/variants match types; no invented APIs forbidden by **`AGENTS.md`**. |
| **Color / theme** | Only tokens per **`TOKEN_USAGE`** / **`DESIGN_TOKEN_PACKAGE`**; flag stray hex/RGB for theme colors. |
| **Spacing / radius** | Token scale vs magic `px`/`rem` that should map to tokens. |
| **Typography** | Token or DS typography components vs ad hoc stacks/sizes. |
| **Layout** | Prefer DS layout/typography primitives over raw scaffolding when **`design-handoff.context.md`** requires it. |

List **gaps** (magic numbers, wrong tokens, invalid props). If practical, compare **one sibling** component in the same app area for consistency.

---

## Step 5 — Visual fidelity

1. Compare **running UI** (browser) or **Storybook** to the Figma screenshot when both exist; align with **`build-notes.md`** / **`## Layout`** (states, alignment, surfaces, floaters).
2. Assign a **single visual fidelity score `N/10`** (rough ordinal — team may refine). Document **concrete deltas** (layout, type, color, assets, chrome).
3. **In band** if `N >= FIDELITY_MIN` **and** structure, DS usage, and layout intent match the frame (default **`FIDELITY_MIN = 8.5`**). **Out of band** if below minimum or material mismatch.
4. **Out of band report:** split **(a) Design / Figma / Code Connect** vs **(b) Implementation** with neutral wording (“mismatch between export and DS,” not blame). Escalate upstream when code matches DS but the file/snippet does not.
5. **Pixel diff:** if the user needs it, note requirement for **two aligned PNGs** (e.g. Playwright + export); Figma embed often **403** in automation — document limits in findings.

---

## Step 6 — Write `ARTIFACT_DIR/audit.md`

**Mandatory top block** (before any other body):

```markdown
## Summary

- **Verdict:** PASS | FAIL
- **Visual fidelity:** N/10 | N/A (reason)
- **Band:** in band | out of band (vs FIDELITY_MIN = <value used>)
- **DS compliance:** <one-line headline, e.g. High with minor gaps | FAIL drivers>
```

**PASS rules:**

- **Verdict PASS** only if **DS compliance** has **no blocking gaps** (tokens, forbidden components, broken states called out in **`build-notes.md`**) **and** (**in band** fidelity **or** a documented team exception in `$ARGUMENTS` / config), **or** fidelity is **N/A** and the user explicitly accepted visual check later (document that acceptance).

**FAIL:** any blocking DS/token issue, **out of band** fidelity without documented exception, or missing critical scope.

**Then:** **Findings** (bullets, paths inline), **Blockers** (if FAIL), **Recommended next step**. Surface any **Needs your input** items still open in **`build-notes.md`** here (or link **`build-notes.md`** if resolved since build).

**Optional:** also write **`ARTIFACT_DIR/code-audit.md`** and **`ARTIFACT_DIR/visual-compare.md`** if the user asked for split artifacts; cross-link from `audit.md`.

---

## Gate

- **If FAIL:** Stop. Tell the user to fix issues and re-run **`/gbm.design.figma.build`** or iterate; **do not** run **`/gbm.design.pr`** until audit passes.
- **If PASS:** Tell the user the handoff is **design-audit clear**; next steps depend on team pipeline (see below).

---

## Next steps

- **Pass:** Run **`/gbm.design.datamap`** before **`/gbm.design.pr`** when engineering needs a **data wire-up map** and production-readiness mapping; otherwise go straight to PR. See **`/gbm help design-handoff`**.
- **Fail:** fix implementation, then re-run **`/gbm.design.figma.audit`**.

**Running the next command = approval to proceed** with any gates that command defines.
