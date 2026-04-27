### Workspace Mode

**Context loading (workspace/monorepo only)**:
- Load verification context only for repos with changed files
- Read involved repos from workspace manifest + branch detection (not from JSON producer)
- For dependency repos: check if dependency status affects review outcome

**Mode-aware review gates**:
- `full`: All review gates enforced (tasks complete, tests verified, uncommitted changes block)
- `lite`: Same review gates enforced as full mode (tasks complete, tests verified, uncommitted changes block)
- `quickfix`: Per-repo validation only (workspace review advisory-only)

**Cross-repo review**:
- Run `gobuildme workspace review --repos <impacted-repos>` to validate readiness
- Review results persisted to `.gobuildme/workspace-reviews/<scope>.json`
- Check for cross-repo capability conflicts in delta specs (same capability in multiple repos → warning)
- Verify dependency repos are not dirty/stale when reviewing dependent repos
