# Path Resolution Reference

This document explains how GoBuildMe resolves paths across the three deployment models. Each function is described with its algorithm, fallback behavior, and mode-specific nuances.

## Core Resolution Functions

### get_gobuildme_root()

**Purpose**: Find the nearest `.gobuildme/` directory from the current working directory. This is the root used for feature artifacts, specs, and local configuration.

**Implementations**:
- Python: `src/gobuildme_cli/core/roots.py` -- `get_gobuildme_root()`
- Bash: `scripts/bash/common.sh` -- `get_gobuildme_root()`
- PowerShell: `scripts/.archive/powershell/common.ps1` -- `Get-GoBuildMeRoot`

**Algorithm**:

```
1. Check GOBUILDME_TARGET_ROOT environment variable
   -> If set, return it immediately
   NOTE: Does NOT honor GOBUILDME_WORKSPACE_ROOT here.
         This prevents feature artifacts from being written to workspace root.

2. Walk up from CWD to filesystem root:
   -> If directory contains .gobuildme/, return that directory

3. No .gobuildme/ found -- determine fallback by mode:
   a. Check for workspace/monorepo root via _get_workspace_root_internal()
   b. If found:
      - MONOREPO mode: Return the monorepo root (safe: modules share same git repo)
      - WORKSPACE mode: Return empty/null (repos are separate; must be explicitly initialized)
   c. If not found:
      - SINGLE mode: Fall back to git root (backward compatibility)
      - No git: Return empty/null
```

**Mode-Specific Behavior**:

| Mode | Found `.gobuildme/` | Not Found |
|---|---|---|
| Single | Return containing directory | Fall back to git root |
| Monorepo | Return containing directory | Fall back to monorepo root |
| Workspace | Return containing directory | Return empty (require explicit init) |

**Example**:

```
# Workspace layout:
/workspace/                          # mode: "workspace"
├── .gobuildme/
├── repo-a/
│   ├── .gobuildme/                  # <-- CWD is here
│   └── src/
└── repo-b/                         # No .gobuildme/

# CWD = /workspace/repo-a/src/
get_gobuildme_root() -> /workspace/repo-a

# CWD = /workspace/repo-b/src/
get_gobuildme_root() -> None  (workspace mode, not initialized)
```

### get_workspace_root()

**Purpose**: Find the workspace or monorepo root -- the outermost `.gobuildme/` with an explicit `"mode": "workspace"` or `"mode": "monorepo"` in its manifest. Used for constitution, persona registry, and global settings.

**Implementations**:
- Python: `src/gobuildme_cli/core/roots.py` -- `get_workspace_root()`
- Bash: `scripts/bash/common.sh` -- `get_workspace_root()`
- PowerShell: `scripts/.archive/powershell/common.ps1` -- `Get-WorkspaceRoot`

**Algorithm**:

```
1. Check GOBUILDME_WORKSPACE_ROOT environment variable
   -> If set, return it immediately

2. Walk up from CWD to filesystem root:
   For each directory containing .gobuildme/:
     a. Read .gobuildme/manifest.json
     b. If mode is "workspace" or "monorepo", record as candidate
     c. Continue walking up (find OUTERMOST, not nearest)

3. If candidate found:
   -> Return the outermost workspace/monorepo root

4. If no candidate found:
   -> Fall back to get_gobuildme_root() (single-repo behavior)
```

**Key Design Decision**: The function walks to the outermost match, not the nearest. This ensures nested `.gobuildme/` directories (e.g., per-repo in a workspace) do not shadow the workspace root.

**Example**:

```
# Nested workspace (theoretical):
/outer-workspace/                    # mode: "workspace"
├── .gobuildme/
└── inner-workspace/                 # mode: "workspace"
    ├── .gobuildme/
    └── repo-a/
        └── .gobuildme/              # <-- CWD

# get_workspace_root() -> /outer-workspace  (outermost wins)
```

### get_mode()

**Purpose**: Determine the deployment mode for the current context.

**Implementations**:
- Python: `src/gobuildme_cli/core/roots.py` -- `get_mode()`
- Bash: `scripts/bash/common.sh` -- `get_mode()`
- PowerShell: `scripts/.archive/powershell/common.ps1` -- `Get-DeploymentMode`

**Algorithm**:

```
1. Check GOBUILDME_MODE environment variable
   -> If set, return it immediately

2. Walk up from CWD to filesystem root:
   For each directory containing .gobuildme/:
     a. Read .gobuildme/manifest.json
     b. If "mode" field exists, record its value
     c. Continue walking up (outermost wins)

3. Return the last found mode, or "single" if none found
```

**Returns**: `"single"` | `"monorepo"` | `"workspace"`

### get_feature_dir()

**Purpose**: Resolve the directory path for a feature's artifacts (request.md, spec.md, plan.md, etc.).

**Implementations**:
- Python: `src/gobuildme_cli/core/roots.py` -- `get_feature_dir()`
- Bash: `scripts/bash/common.sh` -- `get_feature_dir()`
- PowerShell: `scripts/.archive/powershell/common.ps1` -- `Get-FeatureDir`

**Algorithm**:

```
Input: feature_name (e.g., "my-feature" or "user-auth--backend-api")
Base: specs_root = <gbm_root>/.gobuildme/specs/

1. Check flat layout:
   -> If specs/<feature_name>/ exists, return it

2. Check for epic/slice format (contains "--"):
   a. Split on first "--": epic_part, slice_part
   b. Normalize both parts to kebab-case
   c. Check slice registry: specs/epics/<epic>/slice-registry.yaml
      -> If slice found in registry, return specs/epics/<epic>/<slice>/
   d. Check directory: specs/epics/<epic>/<slice>/
      -> If directory exists, return it
   e. Return expected path (for new slices, path may not exist yet)
      NOTE (contract divergence):
      - Python (STRICT): Returns None when path doesn't exist on disk.
        Callers must handle None explicitly.
      - Bash/PowerShell (LENIENT): Returns the expected path even when
        the directory doesn't exist, so downstream mkdir -p / New-Item
        can create it.

3. Search epics directory (slice-name-only case):
   -> For each epic in specs/epics/*/:
      If <epic>/<feature_name>/ exists, return it

4. Default: Return flat path specs/<feature_name>/
   (May need to be created by the calling command)
```

**Epic/Slice Format**: Feature names containing `--` are treated as epic slices. The part before `--` is the epic slug, and the part after is the slice name. For example, `user-auth--backend-api` resolves to `specs/epics/user-auth/backend-api/`.

**Example**:

```
# Feature: "login-page"
get_feature_dir("login-page")
  -> .gobuildme/specs/login-page/

# Epic slice: "user-auth--backend-api"
get_feature_dir("user-auth--backend-api")
  -> .gobuildme/specs/epics/user-auth/backend-api/

# Slice-only search: "backend-api" (found under epics)
get_feature_dir("backend-api")
  -> .gobuildme/specs/epics/user-auth/backend-api/  (if exists)
  -> .gobuildme/specs/backend-api/                   (fallback)
```

## Derived Path Functions

### get_constitution_path()

**Purpose**: Get the path to the project constitution. Always resolved from the workspace root.

**Algorithm**:
```
root = get_workspace_root()
return <root>/.gobuildme/policies/constitution.md
```

**Rationale**: The constitution defines project-wide governance rules. In workspace and monorepo modes, all repos/modules share the same constitution.

### get_architecture_dirs()

**Purpose**: Get architecture documentation directories in search order.

**Algorithm**:
```
1. current = get_gobuildme_root()  (nearest .gobuildme/)
2. If <current>/.gobuildme/docs/technical/architecture/ exists:
   -> Add to list (module-level, highest priority)
3. workspace_root = get_workspace_root()
4. If workspace_root != current AND <workspace_root>/.gobuildme/docs/technical/architecture/ exists:
   -> Add to list (root-level, lower priority)
5. Return list
```

**Search Order**: Module/repo level first, then workspace/monorepo root. This allows module-specific architecture documentation to take precedence over workspace-level documentation.

### get_grounding_context_path()

**Purpose**: Find the grounding context document for the current context.

**Algorithm**: Iterates through `get_architecture_dirs()` and returns the first `grounding-context.md` found.

### get_lessons_learned_path()

**Purpose**: Find the lessons learned document for the current context.

**Algorithm**: Iterates through `get_architecture_dirs()` and returns the first `lessons-learned.md` found.

## Position Checks

### is_at_workspace_root()

Returns `true` if the current working directory equals the workspace root AND the mode is explicitly `"workspace"`.

```
workspace_root = get_workspace_root()
mode = get_mode()
return (CWD == workspace_root) AND (mode == "workspace")
```

### is_at_monorepo_root()

Returns `true` if the current working directory equals the workspace root AND the mode is explicitly `"monorepo"`.

```
workspace_root = get_workspace_root()
mode = get_mode()
return (CWD == workspace_root) AND (mode == "monorepo")
```

## Manifest Parsing

All implementations parse `manifest.json` without requiring external JSON tools (no `jq` dependency):

- **Python**: Uses `json.loads()` with regex fallback for malformed JSON.
- **Bash**: Uses `grep` and `sed` to extract the `"mode"` value. Returns empty string on failure.
- **PowerShell**: Uses `-match` regex operator on file content.

The parsing extracts only the top-level `"mode"` field. The Python implementation explicitly guards against matching nested `mode` fields (e.g., file permission modes in a `files` array).

## Path Resolution Across Modes -- Summary Table

| Path | Single | Monorepo | Workspace |
|---|---|---|---|
| GoBuildMe Root | Repo root | Nearest `.gobuildme/` or monorepo root | Nearest `.gobuildme/` in current repo (no fallback) |
| Workspace Root | Same as GBM root | Monorepo root | Workspace root directory |
| Feature Dir | `<root>/specs/<feature>/` | `<root>/specs/<feature>/` | `<repo-root>/specs/<feature>/` |
| Constitution | `<root>/policies/constitution.md` | `<monorepo-root>/policies/constitution.md` | `<workspace-root>/policies/constitution.md` |
| Architecture | `<root>/docs/technical/architecture/` | Module first, then monorepo root | Repo first, then workspace root |
| Epic Slices | `<root>/specs/epics/<epic>/<slice>/` | Same | `<repo-root>/specs/epics/<epic>/<slice>/` |

All paths shown are relative to `.gobuildme/` within the respective root directory.
