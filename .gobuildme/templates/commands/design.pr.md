---
description: "Open a PR for design handoff: repo PR template when present, designer-friendly PR URL, body for devs — complements /gbm.push when full SDD applies"
artifacts:
  - path: "(GitHub or Git provider PR)"
    description: "Pull request opened from design handoff branch"
  - path: "<ARTIFACT_DIR>/pr-notes.md"
    description: "PR title/body draft, links, and notes"
  - path: "<ARTIFACT_DIR>/pr-url.txt"
    description: "Single line: canonical PR URL after create (for designers and bookmarks)"
reads:
  - ".gobuildme/memory/design-handoff.defaults.yaml"
  - ".gobuildme/memory/design-handoff.context.md"
  - ".gobuildme/memory/agents.ui.md"
---

## Output Style Requirements (MANDATORY)

- **Lead with the PR link for the designer** — plain language: this is the pull request they can open and share; repeat the URL on its own line.
- If no PR was created, clear **non-blaming** next steps (e.g. ask a developer, or open GitHub in the browser).
- PR body: follow repo **PR template** when found; otherwise short structured bullets.
- File paths as inline code; see `_concise-style.md` for full style guide.

You are **`/gbm.design.pr`**: package the **design handoff** for the engineering team as a pull request. Assume the **user may not use GitHub daily** — make the **PR URL** impossible to miss.

## Prerequisites

- **`/gbm.design.figma.audit`** should show **Verdict: PASS** at the top of **`ARTIFACT_DIR/audit.md`** (and **in band** fidelity when a `/10` score is recorded, unless the team documented an exception there). If audit failed or is missing, **stop** and run audit first (unless user explicitly overrides with documented risk).
- **`ARTIFACT_DIR`**: the **leaf feature folder** — resolve exactly like **`/gbm.design.figma.audit`** (pass the leaf path when YAML **`OUTPUT_PATH`** is a shared parent).
- Read **`build-notes.md`** (or legacy **`plan.md`**), **`audit.md`**, **`.gobuildme/memory/design-handoff.defaults.yaml`**, and **`.gobuildme/memory/design-handoff.context.md`** for packages/docs and **`PR_TEMPLATE_PATH`**. If **`ARTIFACT_DIR/datamap.md`** exists, use it only for the **one-line pointer** rule below — do not load full contents into the PR body.

## User input

**Arguments:** `$ARGUMENTS` — optional PR title prefix, base branch, draft/WIP flag, or explicit repo-relative **`ARTIFACT_DIR`**.

## Configuration: PR template location

**Source:** **`.gobuildme/memory/design-handoff.defaults.yaml`** for **`PR_TEMPLATE_PATH`** (and related keys).

| Key | Meaning |
|-----|---------|
| `PR_TEMPLATE_PATH` | Repo-root-relative path to the team's PR body template Markdown file. **Empty string** = unset → **auto-detect** below. |

**Auto-detect** when `PR_TEMPLATE_PATH` is unset (try in order; use the first file that exists):

1. `.github/pull_request_template.md`
2. `.github/PULL_REQUEST_TEMPLATE/pull_request_template.md`
3. `.github/PULL_REQUEST_TEMPLATE.md`

If a template file is found: **use its full text as the body skeleton** — preserve headings and checklist items; **fill** design-handoff content into the appropriate sections or append a single **Design handoff** block at the end if the template has no matching section. Do **not** strip the team's required sections.

If **no** template file exists: use the **Built-in body sections** below as the entire body.

## Branch and protected branches

- **Do not** push directly to protected default branches (`main`, `master`, `develop`, etc.). Use a feature branch; create one if needed (align with **`AGENTS.md`** / project rules).
- **Commit** handoff artifacts if not already committed (everything under **`ARTIFACT_DIR`** — code + **`build-notes.md`**, **`audit.md`**, **`datamap.md`**, **`pr-notes.md`**, **`pr-url.txt`**, etc.).
- **Push** the branch if the remote does not have it yet (`git push -u origin <branch>` or project convention), then create the PR — otherwise **`gh pr create`** may fail.

## Built-in body sections (when no repo PR template)

Fill with real values:

1. **Summary** — what shipped (routes, components, Storybook entries).
2. **Screenshots** — side-by-side or embedded if useful.
3. **Design system** — `REPO_UI_PACKAGE` / token notes from config.
4. **Out of scope / follow-ups** — assets, copy, app wiring, feature flags.
5. **Engineering data handoff** — if **`ARTIFACT_DIR/datamap.md`** exists, **one line only**: repo-relative path to that file inside the component folder (e.g. `src/features/profile-page/datamap.md`). **Do not** paste or summarize `datamap.md` in the PR body.
6. **How to verify** — commands to run dev server / Storybook / tests.

When using a **repo PR template**, add the **Engineering data handoff** line **only** if `datamap.md` exists (same one-line pointer rule).

## Save drafts and URL before / after open

1. Write **`ARTIFACT_DIR/pr-notes.md`** with the final PR title and full body before running **`gh pr create`** (or equivalent).
2. After the PR is created successfully, write **`ARTIFACT_DIR/pr-url.txt`** containing **only** the PR URL (one line, no markdown).
3. In chat, print a short banner, e.g. **Your pull request:** then the URL again.

## Opening the PR

- Prefer **`gh pr create`** with `--title` and `--body-file` when the body is long (write body to a temp file or extract from `pr-notes.md`). Capture stdout for the URL GitHub prints.
- If **`gh`** is missing or auth fails: give **exact** manual steps (open the repo on GitHub → **Pull requests** → **New pull request** → choose this branch → paste body from **`pr-notes.md`**). Tell the designer they can ask a teammate to open the PR if needed.
- If the repo uses **full SDD** with **`/gbm.push`**, you may need to align with `tasks.md` / harness gates — inform the user if **`/gbm.push`** is required instead of a plain PR.
- If **`/gbm.lite.push`** applies (lite feature), follow that command’s prerequisites.

## Next Steps

- After PR: hand off to reviewers; track feedback in the PR.
- Help: **`/gbm help design-handoff`**

**Running merge or push = user responsibility** per project constitution and CI.
