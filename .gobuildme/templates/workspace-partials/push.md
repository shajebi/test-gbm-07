### Workspace Mode

**Context loading (workspace/monorepo only)**:
- Read involved repos from review artifact (`.gobuildme/workspace-reviews/<scope>.json`) and `--repos` flag
- Do NOT depend on `ready-to-push.sh` for workspace context

**Mode-aware push gates**:
- `full`: Requires workspace review pass — push blocked if review stale or repos not ready
- `lite`: Requires the same workspace review pass as full mode — push blocked if review stale or repos not ready
- `quickfix`: Per-repo validation only (mandatory), workspace push gate advisory-only

**Push workflow**:
- Run `gobuildme workspace push --repos <impacted-repos>` for scoped pushes
- Push gate checks review artifact freshness (commit hash match)
- Stale review (commits changed since review) → blocked; use `--force` to override
- Missing review artifact → treated as "not reviewed" (blocked unless `--force`)
