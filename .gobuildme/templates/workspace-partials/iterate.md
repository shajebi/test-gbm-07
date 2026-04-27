### Workspace Mode

**Context loading (workspace/monorepo only)**:
- Load `workspace_repos` from preflight context (`iterate-context.sh` JSON output) to determine scope
- Load architecture and grounding context ONLY for repos listed in `workspace_repos`
- For dependency repos (declared in `workspace.repos[].dependencies`): load one level deep

**Scope change awareness**:
- When iterating on a cross-repo epic: check if scope change affects other repos in the epic
- If the iteration changes the scope of impacted repos, update slice registry accordingly
- Surface any cross-repo impacts before proceeding with the iteration

**Persona precedence**:
- Iterate uses persona from preflight JSON (`PERSONA` field), which resolves:
  1. Feature-level persona (`feature_persona` from feature metadata)
  2. Repo-level default (`$GBM_ROOT/.gobuildme/config.yaml` → `personas.default_persona`)
  3. Workspace-level default (`$WORKSPACE_ROOT/.gobuildme/config.yaml` → `personas.default_persona`)

**Context budget**:
- If `context_scope.truncated` is true, some repos were dropped from context loading
- Check `dropped_repos` to see which repos were trimmed
- User can raise cap via `GOBUILDME_CONTEXT_MAX_REPOS` environment variable
