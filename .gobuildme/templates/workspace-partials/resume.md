### Workspace Mode

**Context loading (workspace/monorepo only)**:
- Load `workspace_repos` from preflight context (`resume-status.sh` JSON output) to determine scope
- For cross-repo epics: check other repos' state when resuming (progress, branch status, blocking issues)
- Load architecture and grounding context ONLY for repos listed in `workspace_repos`
- For dependency repos (declared in `workspace.repos[].dependencies`): load one level deep

**Cross-repo progress on resume**:
- When resuming a cross-repo epic (branch contains `--`): surface progress across all impacted repos
- Show which repos have completed their slice tasks vs which are still in progress
- If any dependency repo has uncommitted changes or stale review, emit advisory warning

**Persona precedence**:
- Resume uses persona from preflight JSON (`PERSONA` field), which resolves:
  1. Feature-level persona (`feature_persona` from feature metadata)
  2. Repo-level default (`$GBM_ROOT/.gobuildme/config.yaml` → `personas.default_persona`)
  3. Workspace-level default (`$WORKSPACE_ROOT/.gobuildme/config.yaml` → `personas.default_persona`)

**Context budget**:
- If `context_scope.truncated` is true, some repos were dropped from context loading
- Check `dropped_repos` to see which repos were trimmed
- User can raise cap via `GOBUILDME_CONTEXT_MAX_REPOS` environment variable
