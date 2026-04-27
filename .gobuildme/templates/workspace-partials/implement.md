### Workspace Mode

**Context loading (workspace/monorepo only)**:
- Load implementation context ONLY for repos listed in `workspace_repos` from preflight (`check-prerequisites.sh` JSON output)
- For each involved repo: load architecture summary, grounding context, and active feature artifacts
- For dependency repos (from `workspace.repos[].dependencies`): load architecture summary only (one level deep)
- Do NOT load full context for uninvolved repos — respect `context_max_repos` budget

**Cross-repo implementation**:
- When implementing across repos, commit to each repo independently
- Use `gobuildme workspace commit --repos <impacted-repos>` for scoped commits
- Track implementation progress per repo in tasks.md

**Reuse-First in workspace/monorepo** (constitution enforcement):
- Before creating new code, check shared/common modules across the workspace for existing implementations
- Check dependency repos' architecture docs and grounding context for patterns that solve the same problem
- If a utility exists in another repo: document the cross-repo dependency rather than duplicating the code
- When reviewing plan.md "Closest Existing Implementations", include cross-repo matches from dependency repos
