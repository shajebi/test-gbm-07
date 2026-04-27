### Workspace Mode

**Context loading (workspace/monorepo only)**:
- Load architecture and grounding context ONLY for the repo(s) involved in the current feature
- Use `workspace_repos` from preflight context (`setup-plan.sh` JSON output) to determine scope
- For dependency repos (declared in `workspace.repos[].dependencies`): load one level deep
- If `workspace_repos` is unavailable, fall back to current repo + workspace root

**Cross-repo readiness**:
- Verify workspace readiness for all impacted repos before planning
- If any repo has stale architecture docs, emit advisory warning
- Check slice registry consistency for active epics spanning targeted repos
- Quickfix remains advisory-only. Lite uses the same blocking workspace readiness posture as full mode.

**Mode-aware enforcement**:
- `full`: All workspace readiness gates enforced (blocking)
- `lite`: Same workspace readiness gates enforced as full mode
- `quickfix`: All workspace readiness advisory-only (per-repo validation still applies)
