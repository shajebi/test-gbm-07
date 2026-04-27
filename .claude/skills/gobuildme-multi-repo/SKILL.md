---
name: gobuildme-multi-repo
description: >
  Multi-repo/workspace reference guidance for GoBuildMe root and feature-path
  resolution. Use when users ask about single/monorepo/workspace mode,
  cross-repo epic placement, or root ambiguity. This skill is analysis/routing
  guidance; canonical runtime behavior is owned by roots/common helpers and the
  workspace command group.
user-invocable: true
allowed-tools:
  - Read
  - Glob
  - Grep
---

## GoBuildMe Context

> **Role**: Reference contract for workspace/monorepo/multi-repo path resolution.
> User-invocable for analysis and routing.
> Not a command-template runtime dependency; canonical runtime logic lives in:
> `src/gobuildme_cli/core/roots.py`, `scripts/bash/common.sh`, `scripts/.archive/powershell/common.ps1`, and `src/gobuildme_cli/commands/workspace.py`.

**Path resolution (workspace-aware):**
- Use preflight-resolved variables when available: `GBM_ROOT`, `ARCHITECTURE_DIRS`, `CONSTITUTION_PATH`, `FEATURE_DIR`.
- `GBM_ROOT` is the nearest `.gobuildme/` (module-level for monorepo/workspace).
- `WORKSPACE_ROOT` is the outermost `.gobuildme/` with explicit workspace/monorepo mode.
- Fall back to nearest `.gobuildme/` only when preflight variables are unavailable.

Load before executing (skip silently if not found):

| Resource | Path |
|----------|------|
| Session state | `$GBM_ROOT/.gobuildme/session-state.md` |
| Manifest (nearest) | `$GBM_ROOT/.gobuildme/manifest.json` |
| Manifest (workspace root) | `$WORKSPACE_ROOT/.gobuildme/manifest.json` |
| Constitution | `$CONSTITUTION_PATH` |
| Architecture summary | `<arch_dir>/architecture-summary.md` for each `<arch_dir>` in `ARCHITECTURE_DIRS` |
| Roots runtime (Python) | `$GBM_ROOT/src/gobuildme_cli/core/roots.py` |
| Roots runtime (Bash) | `$GBM_ROOT/scripts/bash/common.sh` |
| Roots runtime (PowerShell source) | `scripts/.archive/powershell/common.ps1` |
| Workspace CLI runtime | `$GBM_ROOT/src/gobuildme_cli/commands/workspace.py` |

**Feature dir resolution**: Use preflight-provided `FEATURE_DIR` when available. Otherwise read `Feature directory:` from session-state.md. If unresolved, continue (non-blocking) and emit:
`"WARNING: FEATURE_DIR unresolved - use get_feature_dir()/Get-FeatureDir for authoritative path resolution."`

**Deployment mode detection**: Read `mode` field from `manifest.json`. Default: `single`.

---

# Skill Contract

Purpose: provide multi-root context and route users to canonical commands/helpers that own behavior.

### Routing rules

1. For workspace-wide git operations, run:
   - `gobuildme workspace scan|status|branch|init|commit|push`
2. For workspace review and push gates, run:
   - `gobuildme workspace review [--repos <paths>]`
   - Review results persisted to `.gobuildme/workspace-reviews/<scope>.json`
3. For cross-repo PR linking/slicing state, run:
   - `gobuildme workspace prs sync --scope <id> [--repos <paths>] [--create-missing]`
   - `gobuildme workspace prs status --scope <id>`
   - PR linkage artifact: `.gobuildme/workspace-prs/<scope>.json`
4. For workspace root hygiene, run:
   - `gobuildme workspace meta-check [--fix]`
5. For feature path resolution, use canonical helpers:
   - Bash: `get_feature_dir`, `get_gobuildme_root`, `get_workspace_root`
   - PowerShell: `Get-FeatureDir`, `Get-GoBuildMeRoot`, `Get-WorkspaceRoot`
   - Python: `get_feature_dir`, `get_gobuildme_root`, `get_workspace_root`
6. For cross-repo epic registry management, route through `/gbm.request` and `/gbm.push`.
7. For root ambiguity, recommend explicit env overrides:
   - `GOBUILDME_TARGET_ROOT`
   - `GOBUILDME_WORKSPACE_ROOT`
8. For lite/quickfix in workspace mode:
   - Quickfix: workspace readiness advisory-only (never blocking), per-repo validation required
   - Lite: same enforced per-repo readiness and workspace review/push contract as full mode, but with fewer workflow commands
   - Full: all workspace gates enforced
9. For cross-repo dependencies:
   - Declare in `workspace.repos[].dependencies` (manifest.json)
   - Advisory enforcement via `workspace review`
10. For context loading in workspace:
    - Load architecture/grounding only for involved repos
    - Use `workspace_repos` from preflight context
    - Dependency repos loaded one level deep
    - If `context_scope.truncated` is true, inform user that context was capped due to `GOBUILDME_CONTEXT_MAX_REPOS` limit; show `dropped_repos` list so user can raise cap if needed
11. For semantic context advisor (cross-repo scope awareness):
    - Load architecture-summary.md first (small) as entry point, then selectively deep-load based on relevance
    - Use each repo's skills-registry.json as compressed index to decide what to deep-load
    - For cross-repo features: check scope.json overlap across involved repos to detect conflicts
    - Prioritize: current repo context > direct dependency context > workspace root context
12. For workspace skills aggregation:
    - `gobuildme workspace scan` automatically aggregates skills across all repos after scanning
    - Cross-repo skill conflicts (same skill in multiple repos) are logged as advisory warnings
    - Workspace-level aggregate written to `<workspace>/.gobuildme/skills-registry.json` (canonical path)
13. For aggregate workspace dashboards:
    - `gobuildme workspace architecture-status` shows per-repo architecture freshness
    - `gobuildme workspace progress-dashboard` shows per-repo task/verification completion
    - Both support `--json` for scripting and `--repos` for filtering
14. For dependency blocking gates:
    - Configure `dependency_blocking_gate` in manifest `workflow_enforcement` (off/warn/block)
    - When `block`: dirty dependency repos block `workspace review` for full-mode repos
    - When `warn` (default): advisory only
15. For PR linkage (D2: single artifact model):
    - PR linkage lives exclusively in `.gobuildme/workspace-prs/<scope>.json`
    - Slice registry is NOT extended with PR fields
    - Use `workspace prs sync --scope <id>` and `workspace prs status --scope <id>`
16. For duplicate lesson detection:
    - `gobuildme harness detect-duplicate-lessons --json` scans all workspace repos
    - Hashes normalized lesson text for deduplication

### Output contract

Return in command response only.

Do not create, update, or delete files as part of this skill.

When mutation is required, instruct the caller to use the appropriate command (`gobuildme workspace ...`, `/gbm.request`, `/gbm.push`).

### Failure contract

- If mode/root cannot be resolved, recommend setting explicit root overrides and retrying.
- If epic slice path is missing, route user to `/gbm.request` to create/register slice metadata.

---

# Deployment Models

- `single`: one repo, one `.gobuildme/` root
- `monorepo`: one git repo with multiple modules, shared monorepo root
- `workspace`: multiple git repos under a workspace root with shared governance

## Environment variable overrides

| Variable | Purpose |
|---|---|
| `GOBUILDME_TARGET_ROOT` | Override nearest `.gobuildme/` for feature artifacts |
| `GOBUILDME_WORKSPACE_ROOT` | Override workspace root for constitution/global settings |
| `GOBUILDME_MODE` | Force deployment mode (`single`, `monorepo`, `workspace`) |
| `GOBUILDME_SCOPE` | Force epic scope in automation (`cross`, `local`) |

## Helper scripts (reference use)

```bash
# Canonical helpers from installed project:
source .gobuildme/scripts/bash/common.sh
MODE=$(get_mode)
GBM_ROOT=$(get_gobuildme_root || true)
WORKSPACE_ROOT=$(get_workspace_root || true)
FEATURE_DIR=$(get_feature_dir "my-feature" || true)
```

```powershell
# Canonical helpers from installed project:
. .\.gobuildme\scripts\powershell\common.ps1
$mode = Get-DeploymentMode
$gbmRoot = Get-GoBuildMeRoot
$workspaceRoot = Get-WorkspaceRoot
$featureDir = Get-FeatureDir -FeatureName "my-feature"
```

Standalone wrapper scripts in this skill directory are optional references and should not replace canonical command/runtime behavior.

### Mode-aware behavior

Workspace commands adjust behavior based on per-repo workflow mode:

| Mode | Readiness | Review | Push |
|------|-----------|--------|------|
| full | Full enforcement | All gates checked | Requires review pass |
| lite | Full enforcement | Same gates as full mode | Requires review pass |
| quickfix | Advisory only (never blocking) | Per-repo validation only | Per-repo validation only (mandatory) |

## Integration points

- Workspace command group:
  - `src/gobuildme_cli/commands/workspace.py` (scan, init, status, branch, commit, push, review, prs sync/status, meta-check)
- Root/path helpers:
  - `src/gobuildme_cli/core/roots.py`
  - `scripts/bash/common.sh`
  - `scripts/.archive/powershell/common.ps1`
- Cross-repo epic flows:
  - `templates/commands/request.md`, `push.md`, `review.md`, `verify.md`
- Context scripts:
  - `scripts/bash/iterate-context.sh`, `resume-status.sh`
- Dependency model:
  - `src/gobuildme_cli/core/workspace.py` (manifest schema)
  - `docs/handbook/workspace-dependencies.md`
- Review/PR artifacts:
  - `.gobuildme/workspace-reviews/<scope>.json`
  - `.gobuildme/workspace-prs/<scope>.json`

## When to Use

| Situation | Action |
|-----------|--------|
| User asks about single vs monorepo vs workspace mode | Explain deployment models and detection logic |
| Root ambiguity or path resolution fails | Recommend explicit env overrides (`GOBUILDME_TARGET_ROOT`, `GOBUILDME_WORKSPACE_ROOT`) |
| Cross-repo epic placement or slice registry questions | Route to `/gbm.request` and `/gbm.push` |
| Workspace-wide git operations needed | Route to `gobuildme workspace scan\|status\|branch\|init\|commit\|push` |
| Feature path resolution questions | Point to canonical helpers (`get_feature_dir`, `Get-FeatureDir`) |

## Anti-Rationalization Table

| Excuse | Rebuttal |
|--------|----------|
| "We only have one repo" | Single-repo is a deployment mode, not an absence of mode — path resolution still matters. |
| "Workspace commands are unnecessary" | Without workspace commands, cross-repo operations lose coordinated governance, review, and rollback safety. |
| "I can resolve paths manually" | Manual path resolution bypasses containment hardening and symlink escape prevention. |
| "Cross-repo dependencies are implicit" | Undeclared dependencies cause workspace review to miss blocking gates on dirty dependency repos. |

## Red Flags

- Path resolution falling back to nearest `.gobuildme/` when preflight variables should be available.
- `FEATURE_DIR unresolved` warnings appearing when feature branches are active.
- Workspace mode repos without declared `dependencies` in manifest.json.
- Context loading all repos instead of only involved repos (watch for `context_scope.truncated`).
- Manually constructing feature paths instead of using canonical helpers.

## Verification / Exit Criteria

- Deployment mode is correctly detected (single/monorepo/workspace).
- Path resolution uses preflight-resolved variables when available.
- Cross-repo dependencies are declared in manifest.json.
- Workspace commands are used for coordinated operations (not individual per-repo manual steps).
- No repo files were created, modified, or deleted as part of this skill's execution.

## References

- [Deployment Models](references/deployment-models.md) -- Detailed documentation of the three deployment models, detection logic, and directory structures.
- [Path Resolution](references/path-resolution.md) -- How each path resolution function works, with examples and fallback behavior.
