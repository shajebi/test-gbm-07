# GoBuildMe Deployment Models

GoBuildMe supports three deployment models that determine how `.gobuildme/` directories, feature artifacts, and shared resources are structured and resolved.

## Overview

| Model | Description | `.gobuildme/` Locations | Manifest Mode |
|---|---|---|---|
| **Single** | Traditional single-project setup | One at repo root | None or `"single"` |
| **Monorepo** | Single git repo, multiple apps/modules | One shared at repo root | `"monorepo"` |
| **Workspace** | Multiple git repos under a common directory | Root + optional per-repo | `"workspace"` |

## Single Project Mode

The default deployment model. A single `.gobuildme/` directory exists at the repository root, containing all specs, configuration, and artifacts.

### Directory Structure

```
my-project/                    # Git repo root
├── .gobuildme/
│   ├── manifest.json          # No "mode" field, or "mode": "single"
│   ├── specs/
│   │   └── my-feature/
│   │       ├── request.md
│   │       ├── spec.md
│   │       └── ...
│   ├── memory/
│   │   └── constitution.md
│   ├── config/
│   │   └── personas.yaml
│   └── scripts/
│       ├── bash/
│       └── powershell/
├── src/
└── ...
```

### Detection Logic

Single mode is the default. It is selected when:
1. No `GOBUILDME_MODE` environment variable is set, AND
2. No `.gobuildme/manifest.json` contains a `"mode"` field, OR the mode is explicitly `"single"`

### Path Resolution

- **GoBuildMe Root**: The directory containing `.gobuildme/`. Falls back to git root if `.gobuildme/` not found.
- **Workspace Root**: Same as GoBuildMe root (no distinction in single mode).
- **Feature Directory**: `<root>/.gobuildme/specs/<feature>/`

## Monorepo Mode

A single git repository containing multiple applications or modules. One shared `.gobuildme/` directory at the repo root serves all modules.

### Directory Structure

```
my-monorepo/                   # Git repo root
├── .gobuildme/
│   ├── manifest.json          # "mode": "monorepo"
│   ├── specs/
│   │   ├── feature-a/         # Feature for module A
│   │   └── feature-b/         # Feature for module B
│   ├── memory/
│   │   └── constitution.md    # Shared constitution
│   ├── config/
│   │   └── personas.yaml      # Shared personas
│   └── docs/
│       └── technical/
│           └── architecture/  # Root-level architecture
├── apps/
│   ├── frontend/
│   ├── backend/
│   └── api-gateway/
├── packages/
│   ├── shared-lib/
│   └── auth-utils/
└── ...
```

### Detection Logic

Monorepo mode is detected when:
1. `GOBUILDME_MODE` is set to `"monorepo"`, OR
2. Walking up from CWD, the outermost `.gobuildme/manifest.json` contains `"mode": "monorepo"`

### Path Resolution

- **GoBuildMe Root**: The nearest `.gobuildme/` directory. Falls back to monorepo root if not found (since all modules share the same git repo).
- **Workspace Root**: The outermost `.gobuildme/` with `"mode": "monorepo"`.
- **Feature Directory**: `<root>/.gobuildme/specs/<feature>/`
- **Architecture Directories**: Module-level first (if exists), then root-level.

### Key Behavior

- **Fallback to root**: If a module directory does not have its own `.gobuildme/`, the monorepo root is used. This is safe because all modules share the same git repository.
- **Shared resources**: Constitution, personas, and global configuration are always read from the monorepo root.

## Workspace Mode

Multiple independent git repositories grouped under a common workspace directory. The workspace root has its own `.gobuildme/` directory, and individual repos may optionally have their own.

### Directory Structure

```
my-workspace/                  # Workspace root (may or may not be a git repo)
├── .gobuildme/
│   ├── manifest.json          # "mode": "workspace"
│   ├── memory/
│   │   └── constitution.md    # Shared constitution for all repos
│   ├── config/
│   │   └── personas.yaml      # Shared personas
│   └── docs/
│       └── technical/
│           └── architecture/  # Workspace-level architecture
├── repo-a/                    # Independent git repo
│   ├── .git/
│   ├── .gobuildme/
│   │   ├── manifest.json      # Per-repo manifest (optional mode)
│   │   ├── specs/
│   │   │   └── feature-x/
│   │   └── docs/
│   │       └── technical/
│   │           └── architecture/  # Repo-level architecture
│   └── src/
├── repo-b/                    # Independent git repo
│   ├── .git/
│   ├── .gobuildme/            # May or may not exist
│   └── src/
└── repo-c/                    # Independent git repo (not yet initialized)
    ├── .git/
    └── src/
```

### Detection Logic

Workspace mode is detected when:
1. `GOBUILDME_MODE` is set to `"workspace"`, OR
2. Walking up from CWD, the outermost `.gobuildme/manifest.json` contains `"mode": "workspace"`

### Path Resolution

- **GoBuildMe Root**: The nearest `.gobuildme/` within the current repo. Unlike monorepo mode, workspace mode does NOT fall back to the workspace root. Each repo must be explicitly initialized.
- **Workspace Root**: The outermost `.gobuildme/` with `"mode": "workspace"`. Used for constitution, personas, and global settings.
- **Feature Directory**: `<repo-root>/.gobuildme/specs/<feature>/` (always within the repo, never at workspace root for local features).
- **Architecture Directories**: Repo-level first, then workspace root.

### Key Behavior

- **No fallback**: If a repo has not been initialized with `gobuildme init .`, `get_gobuildme_root()` returns empty/null. The caller must handle this (typically with `require_repo_gobuildme()`).
- **Separate repos**: Each repo is an independent git repository. Feature artifacts are isolated to their respective repos.
- **Shared governance**: Constitution, personas, and workspace-level architecture are shared from the workspace root.
- **Git repos at workspace root**: Workspace root MAY be a git repo (for meta/infrastructure purposes). Detection is based on manifest mode, not git presence.

## Mode Detection Algorithm

The detection algorithm walks up the directory tree from the current working directory to find the **outermost** `.gobuildme/manifest.json` with a `"mode"` field.

```
1. Check GOBUILDME_MODE environment variable
   -> If set, use it directly

2. Start at CWD, walk up to filesystem root:
   For each directory that contains .gobuildme/:
     a. Read .gobuildme/manifest.json
     b. Extract "mode" field value
     c. If mode found, record it (but continue walking up)

3. Return the last (outermost) mode found
   -> Default to "single" if no mode found anywhere
```

The "outermost wins" strategy ensures that a workspace or monorepo root's mode declaration takes precedence over any nested `.gobuildme/` directories.

## Manifest Format

The deployment mode is declared in `.gobuildme/manifest.json`:

```json
{
  "version": "0.15.0",
  "agent": "claude",
  "script_type": "sh",
  "mode": "workspace",
  "files": [...]
}
```

The `"mode"` field accepts three values:
- `"single"` -- Single project (equivalent to omitting the field)
- `"monorepo"` -- Monorepo with shared `.gobuildme/`
- `"workspace"` -- Multi-repo workspace

## Environment Variable Overrides

All deployment model logic respects the following environment variables, which take highest priority:

| Variable | Purpose | Used By |
|---|---|---|
| `GOBUILDME_MODE` | Force deployment mode to `single`, `monorepo`, or `workspace` | `get_mode()` |
| `GOBUILDME_TARGET_ROOT` | Override GoBuildMe root (nearest `.gobuildme/`) | `get_gobuildme_root()` |
| `GOBUILDME_WORKSPACE_ROOT` | Override workspace root (outermost `.gobuildme/`) | `get_workspace_root()` |
| `GOBUILDME_SCOPE` | Force epic scope (`cross` or `local`) | `get_epic_scope()` |

## Decision Guide

```
Do you have multiple git repositories that share governance?
├── Yes -> WORKSPACE mode
│         Set "mode": "workspace" in the workspace root manifest
│         Initialize each repo with 'gobuildme init .'
│
└── No
    ├── Do you have multiple apps/modules in one git repo?
    │   ├── Yes -> MONOREPO mode
    │   │         Set "mode": "monorepo" in the repo root manifest
    │   │
    │   └── No  -> SINGLE mode (default)
    │             No manifest mode field needed
    │
    └── Not sure -> Start with SINGLE mode, upgrade later
```
