### Workspace Mode

**Context loading (workspace/monorepo only)**:
- Read workspace repos from `.gobuildme/manifest.json` → `workspace.repos[]`
- Scope to current repo and its declared dependencies (from `workspace.repos[].dependencies`)
- Do NOT depend on `create-request.sh` for workspace context

**Repo acquisition (workspace/monorepo only)**:
- If the request clearly spans repos that are not already present under the active workspace, acquire them during `/gbm.request` with `gobuildme workspace clone`, not later.
- If the current root is already a confirmed workspace/monorepo root, use: `gobuildme workspace clone <repo-ref>... --init-new`
- If the current root is an explicit standalone repo (`mode: single`) or an unresolved empty-folder bootstrap root, use: `gobuildme workspace clone <repo-ref>... --bootstrap-here --init-new`
- Do **not** promote the current repo parent into a new workspace during `/gbm.request`; the only allowed promotion path in request is bootstrapping the current root with `--bootstrap-here`.
- Never use raw `git clone` / `gh repo clone` shell flows during `/gbm.request`; repo acquisition must go through `gobuildme workspace clone`.
- `/gbm.request` remains artifact capture and scoping only. Do **not** create target-repo feature branches, dispatch implementation agents, or begin coding across repos in this phase.
- If acquisition is blocked by ambiguous or invalid repo mapping, ask only for the missing mapping. Otherwise, do not finish `/gbm.request` with required target repos still absent.

**Cross-repo request**:
- When creating a cross-repo epic, ensure slice registry exists at workspace root
- If the user explicitly wants the minimum PR count, preserve that as **one PR per repo bundle**; do **not** silently rewrite same-repo work into one-ticket-per-PR slicing
- Branch naming: `<epic>--<slice>` (kebab-case)
- Branch creation is deferred in workspace root for cross-repo epics (created in child repos)
- Each impacted repo gets its own slice directory under `.gobuildme/specs/epics/<epic>/<slice>/`
