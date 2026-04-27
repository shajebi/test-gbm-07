#!/usr/bin/env bash
# Purpose : Share reusable helpers across all GoBuildMe Bash scripts.
# Why     : Centralizes branch detection, repo discovery, and file helpers so
#           command wrappers stay focused on their single responsibility.
# How     : Defines utility functions that infer project state (git, features,
#           specs) and provide consistent output to callers.

# =============================================================================
# MONOREPO/WORKSPACE ROOT RESOLUTION
# =============================================================================
# These functions support three deployment models:
#   - SINGLE REPO: Traditional single-project setup (default)
#   - MONOREPO: Single git repo with multiple apps/modules
#   - WORKSPACE: Multiple git repos under a common workspace directory
#
# Key environment variables:
#   - GOBUILDME_TARGET_ROOT: Override nearest .gobuildme/ (for feature artifacts)
#   - GOBUILDME_WORKSPACE_ROOT: Override workspace root (for constitution, globals)
#   - GOBUILDME_MODE: Force deployment mode ("single", "monorepo", "workspace")
#   - GOBUILDME_SCOPE: Force epic scope in automation ("cross", "local")
# =============================================================================

# Read mode from config.yaml, falling back to manifest.json without jq dependency.
# Uses grep/sed for portable JSON parsing.
#
# LIMITATIONS (best-effort parsing):
# - Only handles standard JSON formatting (no comments, no trailing commas)
# - Expects "mode" key at top level
# - On parse failure, returns empty string (treated as "single" mode)
# - Does NOT validate JSON syntax - only extracts "mode" value
#
# Usage: mode=$(_read_manifest_mode "/path/to/manifest.json")
_read_config_yaml_section_value() {
    local config_file="$1"
    local section="$2"
    local key="$3"
    if [[ ! -f "$config_file" ]]; then
        return 1
    fi
    awk -v section="$section" -v key="$key" '
        $0 ~ ("^" section ":[[:space:]]*$") { in_section=1; next }
        in_section && $0 ~ "^[^[:space:]#][^:]*:" { in_section=0 }
        in_section && $0 ~ ("^[[:space:]]+" key ":[[:space:]]*") {
            value=$0
            sub("^[[:space:]]+" key ":[[:space:]]*", "", value)
            gsub(/^[\"'\'']|[\"'\'']$/, "", value)
            print value
            exit
        }
    ' "$config_file" 2>/dev/null
}

_read_manifest_mode() {
    local manifest="$1"
    local config_file="${manifest%/manifest.json}/config.yaml"
    local config_mode=""
    config_mode=$(_read_config_yaml_section_value "$config_file" "project" "mode" 2>/dev/null | head -1)
    if [[ "$config_mode" == "single" || "$config_mode" == "monorepo" || "$config_mode" == "workspace" ]]; then
        echo "$config_mode"
        return 0
    fi
    if [[ -f "$manifest" ]]; then
        # Extract top-level "mode" value from JSON without jq
        # Only matches known deployment modes (single|monorepo|workspace) to avoid
        # matching per-file permission entries like "mode": "644" in files[] array
        grep -oE '"mode"[[:space:]]*:[[:space:]]*"(single|monorepo|workspace)"' "$manifest" 2>/dev/null | \
            sed 's/.*"mode"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/' | head -1
    fi
    # Returns empty string if file doesn't exist or parsing fails
    # Caller should treat empty as "single" mode
}

_read_bootstrap_state() {
    local manifest="$1"
    local config_file="${manifest%/manifest.json}/config.yaml"
    local config_state=""
    config_state=$(_read_config_yaml_section_value "$config_file" "project" "bootstrap_state" 2>/dev/null | head -1)
    if [[ -n "$config_state" ]]; then
        echo "$config_state"
        return 0
    fi
    if [[ -f "$manifest" ]]; then
        grep -oE '"bootstrap_state"[[:space:]]*:[[:space:]]*"[^"]+"' "$manifest" 2>/dev/null | sed 's/.*"bootstrap_state"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/' | head -1
    fi
}

_read_workspace_anchor_locator() {
    local manifest="$1"
    if [[ -f "$manifest" ]]; then
        grep -oE '"anchor_locator"[[:space:]]*:[[:space:]]*"[^"]+"' "$manifest" 2>/dev/null | sed 's/.*"anchor_locator"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/' | head -1
    fi
}

_read_bootstrap_resolution_value() {
    local bootstrap_root="$1"
    local field="$2"
    local path="$bootstrap_root/.gobuildme/bootstrap-resolution.json"
    if [[ -f "$path" ]]; then
        grep -oE "\"$field\"[[:space:]]*:[[:space:]]*\"[^\"]+\"" "$path" 2>/dev/null | sed "s/.*\"$field\"[[:space:]]*:[[:space:]]*\"\\([^\"]*\\)\".*/\\1/" | head -1
    fi
}

read_setup_gate_mode() {
    local manifest="$1"
    local config_file="${manifest%/manifest.json}/config.yaml"
    local config_value=""
    config_value=$(_read_config_yaml_section_value "$config_file" "workflow_enforcement" "setup_gate_mode" 2>/dev/null | head -1)
    if [[ -n "$config_value" ]]; then
        echo "$config_value" | tr '[:upper:]' '[:lower:]'
        return 0
    fi
    if [[ -f "$manifest" ]]; then
        python3 -c '
import json,sys
try:
    payload=json.load(open(sys.argv[1],"r",encoding="utf-8"))
    wf=payload.get("workflow_enforcement",{}) if isinstance(payload,dict) else {}
    print(str(wf.get("setup_gate_mode","block")).strip().lower())
except Exception:
    print("block")
' "$manifest" 2>/dev/null || echo "block"
    else
        echo "block"
    fi
}

bootstrap_status() {
    local gbm_root="$1"
    local readiness="$gbm_root/.gobuildme/validation/project-readiness.json"
    local marker="$gbm_root/.gobuildme/config/setup.done"

    python3 - "$readiness" "$marker" <<'PYEOF' 2>/dev/null || echo "missing"
import json
import sys
from pathlib import Path

readiness = Path(sys.argv[1])
marker = Path(sys.argv[2])

if readiness.is_file():
    try:
        payload = json.load(open(readiness, "r", encoding="utf-8"))
    except Exception:
        payload = {}
    status = str(payload.get("status", "")).strip().lower()
    if status in {"clean_pass", "pass_with_warnings"}:
        print("complete")
        raise SystemExit(0)
    if status == "blocked":
        print("incomplete")
        raise SystemExit(0)

if marker.is_file():
    try:
        payload = json.load(open(marker, "r", encoding="utf-8"))
    except Exception:
        print("complete")
        raise SystemExit(0)
    if isinstance(payload, dict) and payload.get("bootstrap_complete") is False:
        print("incomplete")
    else:
        print("complete")
    raise SystemExit(0)

print("missing")
PYEOF
}

_nearest_gobuildme_root() {
    local dir="${1:-$(pwd)}"
    while [[ "$dir" != "/" ]]; do
        if [[ -d "$dir/.gobuildme" ]]; then
            echo "$dir"
            return 0
        fi
        dir="$(dirname "$dir")"
    done
    return 1
}

_resolve_anchor_locator() {
    local repo_root="$1"
    local locator="$2"
    local candidate=""
    if [[ -z "$locator" ]]; then
        return 1
    fi
    if [[ "$locator" == /* ]]; then
        candidate="$locator"
    else
        candidate="$(cd "$repo_root/$locator" 2>/dev/null && pwd)"
    fi
    if [[ -n "$candidate" && -f "$candidate/.gobuildme/manifest.json" ]]; then
        echo "$candidate"
        return 0
    fi
    return 1
}

# Internal helper to check workspace mode without recursion.
# Used by get_gobuildme_root() to determine fallback behavior.
# Returns the outermost workspace/monorepo root within the active explicit
# mode boundary. An explicit local "single" config stops ancestor
# workspace inheritance.
_get_workspace_root_internal() {
    if [[ -n "${GOBUILDME_WORKSPACE_ROOT:-}" ]]; then
        echo "$GOBUILDME_WORKSPACE_ROOT"
        return 0
    fi
    local local_root=""
    local_root=$(_nearest_gobuildme_root 2>/dev/null || echo "")
    if [[ -n "$local_root" ]]; then
        local resolved_root=""
        resolved_root=$(_read_bootstrap_resolution_value "$local_root" "resolved_root")
        if [[ -n "$resolved_root" ]]; then
            echo "$resolved_root"
            return 0
        fi
        local locator=""
        locator=$(_read_workspace_anchor_locator "$local_root/.gobuildme/manifest.json")
        local anchor=""
        anchor=$(_resolve_anchor_locator "$local_root" "$locator" 2>/dev/null || echo "")
        if [[ -n "$anchor" ]]; then
            echo "$anchor"
            return 0
        fi
    fi
    local dir="$(pwd)"
    local candidate=""
    while [[ "$dir" != "/" ]]; do
        if [[ -d "$dir/.gobuildme" ]]; then
            local manifest="$dir/.gobuildme/manifest.json"
            local mode=$(_read_manifest_mode "$manifest")
            if [[ "$mode" == "single" ]]; then
                break
            fi
            if [[ "$mode" == "workspace" || "$mode" == "monorepo" ]]; then
                candidate="$dir"
                # Continue walking up to find outermost
            fi
        fi
        dir="$(dirname "$dir")"
    done
    if [[ -n "$candidate" ]]; then
        echo "$candidate"
    fi
}

# Returns nearest .gobuildme/ from CWD (for feature artifacts, specs).
# NOTE: Does NOT honor GOBUILDME_WORKSPACE_ROOT - only GOBUILDME_TARGET_ROOT.
# This prevents feature artifacts from accidentally being written to workspace root.
#
# FALLBACK BEHAVIOR differs by mode:
# - Monorepo: Falls back to monorepo root (modules share same git repo)
# - Workspace: Returns empty if repo not initialized (repos are separate)
# - Single: Falls back to git root (backward compat)
#
# Usage: GOBUILDME_ROOT=$(get_gobuildme_root)
get_gobuildme_root() {
    # 1. Honor explicit override (ONLY TARGET_ROOT, not WORKSPACE_ROOT)
    if [[ -n "${GOBUILDME_TARGET_ROOT:-}" ]]; then
        echo "$GOBUILDME_TARGET_ROOT"
        return 0
    fi

    # 2. Resolve nearest explicit .gobuildme/ root, honoring bootstrap handoff
    local local_root=""
    local_root=$(_nearest_gobuildme_root 2>/dev/null || echo "")
    if [[ -n "$local_root" ]]; then
        local resolved_root=""
        resolved_root=$(_read_bootstrap_resolution_value "$local_root" "resolved_root")
        if [[ -n "$resolved_root" ]]; then
            echo "$resolved_root"
            return 0
        fi
        local local_manifest="$local_root/.gobuildme/manifest.json"
        local locator=""
        locator=$(_read_workspace_anchor_locator "$local_manifest")
        if [[ -n "$locator" ]]; then
            echo "$local_root"
            return 0
        fi
        local local_mode=""
        local local_bootstrap=""
        local_mode=$(_read_manifest_mode "$local_manifest")
        local_bootstrap=$(_read_bootstrap_state "$local_manifest")
        if [[ -n "$local_mode" || -n "$local_bootstrap" ]]; then
            echo "$local_root"
            return 0
        fi
    fi

    # 3. Check mode to determine fallback behavior
    local workspace_root=$(_get_workspace_root_internal)
    if [[ -n "$workspace_root" ]]; then
        local mode=$(_read_manifest_mode "$workspace_root/.gobuildme/manifest.json")

        # MONOREPO mode: Fall back to monorepo root (modules share same repo)
        if [[ "$mode" == "monorepo" ]]; then
            echo "$workspace_root"
            return 0
        fi

        if [[ -n "$local_root" ]]; then
            echo "$local_root"
            return 0
        fi
        return 1
    fi

    if [[ -n "$local_root" ]]; then
        echo "$local_root"
        return 0
    fi

    # 4. SINGLE-REPO mode: Fall back to git root (backward compat)
    local git_root
    git_root=$(git rev-parse --show-toplevel 2>/dev/null)
    if [[ -n "$git_root" ]]; then
        echo "$git_root"
    fi
}

# Detect multiple candidate .gobuildme/ roots in the ancestor chain.
# Emits disambiguation warnings to stderr when >1 root is found and no
# explicit workspace/monorepo mode is declared (silent with env override).
#
# Usage: warn_root_ambiguity  (call after get_gobuildme_root to surface early)
warn_root_ambiguity() {
    # Explicit override suppresses ambiguity warning — user has been deliberate.
    if [[ -n "${GOBUILDME_TARGET_ROOT:-}" || -n "${GOBUILDME_WORKSPACE_ROOT:-}" ]]; then
        return 0
    fi

    local dir="$(pwd)"
    local stop_dir=""
    stop_dir=$(get_git_root 2>/dev/null || echo "")
    local candidates=()
    while [[ "$dir" != "/" ]]; do
        if [[ -f "$dir/.gobuildme/manifest.json" ]]; then
            candidates+=("$dir")
            local mode=$(_read_manifest_mode "$dir/.gobuildme/manifest.json")
            if [[ "$mode" == "single" ]]; then
                break
            fi
        fi
        if [[ -n "$stop_dir" && "$dir" == "$stop_dir" ]]; then
            break
        fi
        dir="$(dirname "$dir")"
    done

    if [[ ${#candidates[@]} -le 1 ]]; then
        return 0
    fi

    # Check whether the outermost candidate has explicit workspace/monorepo mode.
    # If it does, this is an expected multi-root layout — no warning needed.
    local outermost="${candidates[${#candidates[@]}-1]}"
    local outer_mode=$(_read_manifest_mode "$outermost/.gobuildme/manifest.json")
    if [[ "$outer_mode" == "workspace" || "$outer_mode" == "monorepo" ]]; then
        return 0
    fi

    # Multiple roots without an explicit workspace declaration — warn.
    local others=("${candidates[@]:1}")
    echo "⚠️  Root ambiguity: ${#candidates[@]} candidate .gobuildme/ roots found." >&2
    echo "   Selected: ${candidates[0]} (nearest)" >&2
    echo "   Others:   $(IFS=', '; echo "${others[*]}")" >&2
    echo "   Set GOBUILDME_TARGET_ROOT or GOBUILDME_WORKSPACE_ROOT to suppress this warning." >&2
}

# Returns workspace/monorepo root (for constitution, global settings).
# REQUIRES explicit mode: workspace or monorepo in manifest.json.
# No manifest = not a workspace root (falls back to nearest .gobuildme/).
# An explicit local "single" manifest stops ancestor workspace inheritance.
#
# Usage: WORKSPACE_ROOT=$(get_workspace_root)
get_workspace_root() {
    # 1. Honor explicit override (highest priority)
    if [[ -n "${GOBUILDME_WORKSPACE_ROOT:-}" ]]; then
        echo "$GOBUILDME_WORKSPACE_ROOT"
        return 0
    fi

    local workspace_internal=""
    workspace_internal=$(_get_workspace_root_internal)
    if [[ -n "$workspace_internal" ]]; then
        echo "$workspace_internal"
        return 0
    fi

    # 2. Find outermost .gobuildme/ with EXPLICIT mode: workspace or monorepo
    #    IMPORTANT: No manifest or mode != workspace/monorepo → NOT a workspace root
    local dir="$(pwd)"
    local workspace_candidate=""

    while [[ "$dir" != "/" ]]; do
        if [[ -d "$dir/.gobuildme" ]]; then
            local manifest="$dir/.gobuildme/manifest.json"
            local mode=$(_read_manifest_mode "$manifest")
            if [[ "$mode" == "single" ]]; then
                break
            fi
            # Only directories with explicit workspace/monorepo mode qualify
            if [[ "$mode" == "workspace" || "$mode" == "monorepo" ]]; then
                workspace_candidate="$dir"
                # Continue walking up to find outermost (don't break)
            fi
        fi
        dir="$(dirname "$dir")"
    done

    # 3. Return workspace root if found, else nearest .gobuildme/ (single repo)
    #    Single repos without manifest are NOT workspace roots
    if [[ -n "$workspace_candidate" ]]; then
        echo "$workspace_candidate"
    else
        get_gobuildme_root
    fi
}

# Returns deployment mode: "single" | "monorepo" | "workspace".
# Walks upward within the active explicit-mode boundary. An explicit local
# "single" config prevents ancestor workspace inheritance.
#
# Usage: MODE=$(get_mode)
get_mode() {
    # Check env override first
    if [[ -n "${GOBUILDME_MODE:-}" ]]; then
        echo "$GOBUILDME_MODE"
        return 0
    fi

    local local_root=""
    local_root=$(_nearest_gobuildme_root 2>/dev/null || echo "")
    if [[ -n "$local_root" ]]; then
        local resolved_mode=""
        resolved_mode=$(_read_bootstrap_resolution_value "$local_root" "resolved_mode")
        if [[ -n "$resolved_mode" ]]; then
            echo "$resolved_mode"
            return 0
        fi
        local local_manifest="$local_root/.gobuildme/manifest.json"
        local locator=""
        locator=$(_read_workspace_anchor_locator "$local_manifest")
        if [[ -n "$locator" ]]; then
            echo "workspace"
            return 0
        fi
        local local_mode=""
        local_mode=$(_read_manifest_mode "$local_manifest")
        if [[ "$local_mode" == "single" ]]; then
            echo "single"
            return 0
        fi
    fi

    # Walk up to find outermost .gobuildme/ with mode in config.yaml (legacy manifest fallback)
    local dir="$(pwd)"
    local found_mode="single"  # Default if no manifest found

    while [[ "$dir" != "/" ]]; do
        if [[ -d "$dir/.gobuildme" ]]; then
            local manifest="$dir/.gobuildme/manifest.json"
            local mode=$(_read_manifest_mode "$manifest")
            if [[ "$mode" == "single" ]]; then
                break
            fi
            if [[ -n "$mode" ]]; then
                found_mode="$mode"
                # Continue walking up to find outermost (don't break)
            fi
        fi
        dir="$(dirname "$dir")"
    done

    echo "$found_mode"
}

# Check if currently inside a git repository.
# Usage: if is_in_git_repo; then ...; fi
is_in_git_repo() {
    git rev-parse --show-toplevel &>/dev/null
}

# Check if CWD is at workspace root.
# NOTE: Does NOT use get_gobuildme_root() - only compares CWD with workspace root.
#
# POLICY: Git repos at workspace root ARE SUPPORTED (meta/infra repos).
# Detection is based on project mode, NOT git presence.
#
# Usage: if is_at_workspace_root; then ...; fi
is_at_workspace_root() {
    local workspace_root=$(get_workspace_root)
    local mode=$(get_mode)
    # At workspace root if:
    # 1. CWD equals workspace root path, AND
    # 2. Mode is explicitly "workspace" (not monorepo or single)
    [[ "$workspace_root" == "$(pwd)" ]] && [[ "$mode" == "workspace" ]]
}

# Check if CWD is at monorepo root.
# Usage: if is_at_monorepo_root; then ...; fi
is_at_monorepo_root() {
    local workspace_root=$(get_workspace_root)
    local mode=$(get_mode)
    [[ "$workspace_root" == "$(pwd)" ]] && [[ "$mode" == "monorepo" ]]
}

# Check if repo has its own .gobuildme/ initialized.
# Usage: if repo_has_gobuildme; then ...; fi
repo_has_gobuildme() {
    local repo_root
    repo_root=$(git rev-parse --show-toplevel 2>/dev/null)
    [[ -n "$repo_root" && -d "$repo_root/.gobuildme" ]]
}

# Require repo to have .gobuildme/ - exits with error if not.
# Use this in feature commands that need repo-level initialization.
#
# Usage: require_repo_gobuildme || exit 1
require_repo_gobuildme() {
    if ! repo_has_gobuildme; then
        local repo_root
        repo_root=$(git rev-parse --show-toplevel 2>/dev/null)
        local workspace_root=$(get_workspace_root)
        echo "ERROR: This repository has not been initialized with GoBuildMe." >&2
        echo "       Run 'gobuildme init .' in this repo first, or use workspace root for cross-repo epics." >&2
        if [[ -n "$workspace_root" ]]; then
            echo "       Workspace root: $workspace_root" >&2
        fi
        return 1
    fi
}

# Require workspace root to be valid - exits with error if not resolvable.
# Use this for commands that need workspace root (constitution, persona registry).
#
# Usage: WORKSPACE_ROOT=$(require_workspace_root) || exit 1
require_workspace_root() {
    local workspace_root=$(get_workspace_root)
    if [[ -z "$workspace_root" ]]; then
        echo "ERROR: Cannot determine workspace root." >&2
        echo "       Either:" >&2
        echo "       1. Run 'gobuildme init . --workspace' to create a workspace, or" >&2
        echo "       2. Run 'gobuildme init .' in a repo to create a single-repo setup, or" >&2
        echo "       3. Set GOBUILDME_WORKSPACE_ROOT environment variable" >&2
        return 1
    fi
    # Verify .gobuildme/ exists
    if [[ ! -d "$workspace_root/.gobuildme" ]]; then
        echo "ERROR: GoBuildMe not initialized at $workspace_root" >&2
        echo "       Run 'gobuildme init .' first." >&2
        return 1
    fi
    # Only require manifest for workspace/monorepo mode
    # Single-repo mode works without manifest (backward compat)
    local mode=$(get_mode)
    if [[ "$mode" == "workspace" || "$mode" == "monorepo" ]]; then
        local manifest="$workspace_root/.gobuildme/manifest.json"
        if [[ ! -f "$manifest" ]]; then
            echo "ERROR: Workspace manifest missing at $manifest" >&2
            echo "       Run 'gobuildme init . --workspace' to initialize properly." >&2
            return 1
        fi
    fi
    echo "$workspace_root"
}

# Require to be inside a git repo - exits with error if not.
# Use this for commands with git side effects (commit, push, PR).
#
# Usage: require_git_repo || exit 1
require_git_repo() {
    if ! git rev-parse --show-toplevel &>/dev/null; then
        echo "ERROR: Not inside a git repository." >&2
        echo "       cd into a repo directory to run git operations." >&2
        return 1
    fi
}

# Returns git root (ONLY for git operations).
# Returns empty string if not in a git repo.
#
# Usage: REPO_ROOT=$(get_git_root)
get_git_root() {
    git rev-parse --show-toplevel 2>/dev/null
}

# Returns constitution path (policies/ first, memory/ fallback).
# Single-repo/monorepo: policies/ → memory/ at root.
# Workspace: repo-local first (effective constitution already merges
# workspace shared layers). Falls back to workspace root if repo has none.
#
# Usage: CONSTITUTION=$(get_constitution_path)
get_constitution_path() {
    local gbm_root
    gbm_root=$(get_gobuildme_root 2>/dev/null || echo "")
    local ws_root
    ws_root=$(get_workspace_root 2>/dev/null || echo "")

    local is_workspace=false
    if [ -n "$ws_root" ] && [ -n "$gbm_root" ] && [ "$ws_root" != "$gbm_root" ]; then
        is_workspace=true
    fi

    if [ "$is_workspace" = true ]; then
        # Workspace mode: repo-local first (effective constitution
        # already incorporates workspace shared layers via merge)
        for subdir in policies memory; do
            if [ -f "$gbm_root/.gobuildme/$subdir/constitution.md" ]; then
                echo "$gbm_root/.gobuildme/$subdir/constitution.md"
                return
            fi
        done
        # Fallback to workspace root if repo has no constitution
        for subdir in policies memory; do
            if [ -f "$ws_root/.gobuildme/$subdir/constitution.md" ]; then
                echo "$ws_root/.gobuildme/$subdir/constitution.md"
                return
            fi
        done
    else
        # Single-repo / monorepo: check policies/ then memory/ at root
        local root="${gbm_root:-$ws_root}"
        if [ -n "$root" ]; then
            for subdir in policies memory; do
                if [ -f "$root/.gobuildme/$subdir/constitution.md" ]; then
                    echo "$root/.gobuildme/$subdir/constitution.md"
                    return
                fi
            done
        fi
    fi

    # Final fallback
    if [ -n "$ws_root" ] && [ -f "$ws_root/.gobuildme/memory/constitution.md" ]; then
        echo "$ws_root/.gobuildme/memory/constitution.md"
        return
    fi

    echo ""
}

# Returns dev-environment.md path from policies/ with workspace-aware fallback.
# Single-repo/monorepo: repo-root policies/dev-environment.md.
# Workspace: repo-local first, then workspace root.
#
# Usage: DEV_ENV=$(get_dev_environment_path)
get_dev_environment_path() {
    local gbm_root
    gbm_root=$(get_gobuildme_root 2>/dev/null || echo "")
    local ws_root
    ws_root=$(get_workspace_root 2>/dev/null || echo "")

    local is_workspace=false
    if [ -n "$ws_root" ] && [ -n "$gbm_root" ] && [ "$ws_root" != "$gbm_root" ]; then
        is_workspace=true
    fi

    if [ "$is_workspace" = true ]; then
        if [ -f "$gbm_root/.gobuildme/policies/dev-environment.md" ]; then
            echo "$gbm_root/.gobuildme/policies/dev-environment.md"
            return
        fi
        if [ -f "$ws_root/.gobuildme/policies/dev-environment.md" ]; then
            echo "$ws_root/.gobuildme/policies/dev-environment.md"
            return
        fi
    else
        local root="${gbm_root:-$ws_root}"
        if [ -n "$root" ] && [ -f "$root/.gobuildme/policies/dev-environment.md" ]; then
            echo "$root/.gobuildme/policies/dev-environment.md"
            return
        fi
    fi

    echo ""
}

# Returns architecture directories in search order: module → root.
# Guards against empty get_gobuildme_root() results.
#
# Usage: for dir in $(get_architecture_dirs); do ...; done
get_architecture_dirs() {
    local dirs=()
    local current=$(get_gobuildme_root)

    # Guard: If no gobuildme root, return empty (caller should handle)
    if [[ -z "$current" ]]; then
        return 0
    fi

    # 1. Module/repo level (nearest .gobuildme/)
    if [[ -d "$current/.gobuildme/docs/technical/architecture" ]]; then
        dirs+=("$current/.gobuildme/docs/technical/architecture")
    fi

    # 2. Workspace/monorepo root level (if different)
    local workspace_root=$(get_workspace_root)
    if [[ "$workspace_root" != "$current" && -d "$workspace_root/.gobuildme/docs/technical/architecture" ]]; then
        dirs+=("$workspace_root/.gobuildme/docs/technical/architecture")
    fi

    # Guard empty array for Bash 3.2 compatibility (${dirs[@]} is unbound when empty under set -u)
    if [ ${#dirs[@]} -gt 0 ]; then
        printf '%s\n' "${dirs[@]}"
    fi
}

# Get grounding context path using get_architecture_dirs() for monorepo support.
# Returns first found grounding-context.md (module-level preferred over workspace-level).
# Returns empty string if not found.
# NOTE: Bash 3.2 compatible (no mapfile) - uses while read loop
#
# Usage: GROUNDING_CONTEXT=$(get_grounding_context_path)
get_grounding_context_path() {
    local dir
    while IFS= read -r dir; do
        if [[ -f "$dir/grounding-context.md" ]]; then
            echo "$dir/grounding-context.md"
            return 0
        fi
    done < <(get_architecture_dirs)

    # Not found - return empty (caller checks)
    return 1
}

# Get lessons learned path using get_architecture_dirs() for monorepo support.
# Returns first found lessons-learned.md (module-level preferred over workspace-level).
# Returns empty string if not found.
# NOTE: Bash 3.2 compatible (no mapfile) - uses while read loop
#
# Usage: LESSONS_LEARNED=$(get_lessons_learned_path)
get_lessons_learned_path() {
    local dir
    while IFS= read -r dir; do
        if [[ -f "$dir/lessons-learned.md" ]]; then
            echo "$dir/lessons-learned.md"
            return 0
        fi
    done < <(get_architecture_dirs)

    # Not found - return empty (caller checks)
    return 1
}

# Resolve context budget: dependency repos + trimming.
# Reads workspace.repos[].dependencies from config.yaml to find one-hop dependency repos
# for the given repos list (JSON array string). Applies GOBUILDME_CONTEXT_MAX_REPOS cap.
# Outputs JSON: {"repos":[...],"dependency_repos":[...],"total_repos":N,"truncated":bool,"dropped_repos":[...]}
# NOTE: Bash 3.2 compatible — uses Python for JSON processing.
#
# Usage: CONTEXT_BUDGET=$(resolve_context_budget "$WORKSPACE_REPOS_JSON" "$WORKSPACE_ROOT")
resolve_context_budget() {
    local repos_json="${1:-[]}"
    local ws_root="${2:-}"
    local max_repos_raw="${GOBUILDME_CONTEXT_MAX_REPOS:-5}"
    # Validate: must be a positive integer, fallback to 5
    local max_repos
    if echo "$max_repos_raw" | grep -qE '^[1-9][0-9]*$'; then
        max_repos="$max_repos_raw"
    else
        max_repos="5"
    fi

    python3 -c "
import json, sys, os

try:
    import yaml
except Exception:
    yaml = None

repos_json = sys.argv[1]
ws_root = sys.argv[2]
max_repos = int(sys.argv[3])

repos = json.loads(repos_json) if repos_json else []

# Resolve dependency repos from config.yaml, with legacy manifest fallback.
dep_repos = []
config_path = os.path.join(ws_root, '.gobuildme', 'config.yaml') if ws_root else ''
manifest_path = os.path.join(ws_root, '.gobuildme', 'manifest.json') if ws_root else ''
if (config_path and os.path.isfile(config_path)) or (manifest_path and os.path.isfile(manifest_path)):
    try:
        if config_path and os.path.isfile(config_path) and yaml is not None:
            with open(config_path, 'r', encoding='utf-8') as f:
                loaded = yaml.safe_load(f) or {}
        elif manifest_path and os.path.isfile(manifest_path):
            with open(manifest_path, 'r', encoding='utf-8') as f:
                loaded = json.load(f)
        else:
            loaded = {}
        ws_config = loaded.get('workspace', {}) if isinstance(loaded, dict) else {}
        ws_repos = ws_config.get('repos', []) if isinstance(ws_config, dict) else []
        dep_map = {}
        for r in ws_repos:
            if not isinstance(r, dict):
                continue
            rp = r.get('relative_path', '')
            deps = r.get('dependencies', [])
            if rp:
                dep_map[rp] = deps if isinstance(deps, list) else []
        seen = set(repos)
        for repo in repos:
            for dep in dep_map.get(repo, []):
                if dep not in seen:
                    dep_repos.append(dep)
                    seen.add(dep)
    except Exception:
        pass

# Apply budget cap: repos first (priority), then dep_repos
all_repos = list(repos) + dep_repos
total = len(all_repos)
truncated = total > max_repos
dropped = []
if truncated:
    kept = all_repos[:max_repos]
    dropped = all_repos[max_repos:]
    # Recalculate which are repos vs dep_repos after trimming
    final_repos = [r for r in kept if r in repos]
    final_deps = [r for r in kept if r not in repos]
else:
    final_repos = list(repos)
    final_deps = dep_repos

result = {
    'repos': final_repos,
    'dependency_repos': final_deps,
    'total_repos': len(final_repos) + len(final_deps),
    'truncated': truncated,
    'dropped_repos': dropped
}
print(json.dumps(result))
" "$repos_json" "$ws_root" "$max_repos" 2>/dev/null || echo '{"repos":[],"dependency_repos":[],"total_repos":0,"truncated":false,"dropped_repos":[]}'
}

# Get skills manifest (registry) path.
# Returns path to the skills registry JSON file.
# NOTE: Bash 3.2 compatible
#
# Usage: SKILLS_MANIFEST=$(get_skills_manifest)
get_skills_manifest() {
    local gbm_root
    gbm_root="$(get_gobuildme_root)" || return 1
    echo "${gbm_root}/.gobuildme/skills-registry.json"
}

# Get agent-specific skills directory path (relative to workspace root).
# Only claude and auggie agents have skills installed; all others return ".claude/skills" as default.
# NOTE: Bash 3.2 compatible
#
# Usage: SKILLS_DIR=$(get_skills_dir)
get_skills_dir() {
    local gbm_root
    gbm_root="$(get_gobuildme_root 2>/dev/null)" || gbm_root=""
    local config_path="${gbm_root}/.gobuildme/config.yaml"
    local manifest_path="${gbm_root}/.gobuildme/manifest.json"
    local agent=""
    if [[ -f "$config_path" ]]; then
        agent="$(_read_config_yaml_section_value "$config_path" "agent" "id" 2>/dev/null | head -1 || echo "")"
    fi
    if [[ -f "$manifest_path" ]]; then
        agent="${agent:-$(python3 -c "import json; print(json.load(open('$manifest_path')).get('agent',''))" 2>/dev/null || echo "")}"
    fi
    case "$agent" in
        auggie) echo ".augment/skills" ;;
        *)      echo ".claude/skills"  ;;
    esac
}

# Returns epic scope based on context and environment.
# Used by /gbm.request to determine where to create epic registry.
#
# Returns: "local" | "cross_repo" | "cross_module"
#
# Usage: SCOPE=$(get_epic_scope)
get_epic_scope() {
    local mode=$(get_mode)

    # 1. Check environment variable override first
    if [[ -n "${GOBUILDME_SCOPE:-}" ]]; then
        case "$GOBUILDME_SCOPE" in
            cross)
                # Map "cross" to specific mode based on workspace type
                if [[ "$mode" == "workspace" ]]; then
                    echo "cross_repo"
                elif [[ "$mode" == "monorepo" ]]; then
                    echo "cross_module"
                else
                    echo "local"  # Single repo - cross makes no sense, fallback to local
                fi
                return 0
                ;;
            local)
                echo "local"
                return 0
                ;;
            *)
                echo "WARNING: Invalid GOBUILDME_SCOPE='$GOBUILDME_SCOPE', using default" >&2
                ;;
        esac
    fi

    # 2. Deterministic defaults based on location
    if is_at_workspace_root; then
        echo "cross_repo"  # Always cross-repo at workspace root
        return 0
    fi

    if is_at_monorepo_root; then
        # At monorepo root, default to local but could be cross_module
        # (templates may prompt interactively)
        echo "local"
        return 0
    fi

    # 3. In repo/module - default to local (templates may prompt interactively)
    echo "local"
}

# Populate repo identifiers for slice registry (cross-repo slices ONLY).
# Returns error if repo is not under workspace root (invalid configuration).
#
# Usage: eval "$(get_repo_identifiers)" || exit 1
#        # Now repo_slug, repo_git_url, repo_path are set
get_repo_identifiers() {
    local repo_root
    repo_root=$(git rev-parse --show-toplevel 2>/dev/null)
    local workspace_root=$(get_workspace_root)

    # Normalize paths to handle symlinks and ..
    if [[ -n "$repo_root" ]]; then
        repo_root=$(cd "$repo_root" && pwd -P)
    fi
    if [[ -n "$workspace_root" ]]; then
        workspace_root=$(cd "$workspace_root" && pwd -P)
    fi

    # repo_slug: folder name
    local repo_slug=""
    if [[ -n "$repo_root" ]]; then
        repo_slug=$(basename "$repo_root")
    fi

    # repo_git_url: git remote origin (OPTIONAL - don't block if missing)
    local repo_git_url=""
    if is_in_git_repo; then
        repo_git_url=$(git remote get-url origin 2>/dev/null || echo "")
        # Note: Empty is OK (detached remotes, local-only repos)
    fi

    # repo_path: relative path from workspace root
    # VALIDATION: repo must be under workspace root for cross-repo mode
    local repo_path=""
    if [[ -n "$workspace_root" && -n "$repo_root" && "$workspace_root" != "$repo_root" ]]; then
        # Check that repo_root starts with workspace_root (is nested under it)
        if [[ "$repo_root" != "$workspace_root"* ]]; then
            echo "ERROR: Repository '$repo_root' is not under workspace '$workspace_root'" >&2
            echo "       Cross-repo mode requires all repos to be nested under the workspace directory." >&2
            echo "       Move the repo under the workspace, or use local mode instead." >&2
            return 1
        fi
        # Compute relative path (using normalized paths)
        repo_path="${repo_root#$workspace_root/}"
    fi

    echo "repo_slug=$repo_slug"
    echo "repo_git_url=$repo_git_url"
    echo "repo_path=$repo_path"
}

# =============================================================================
# LEGACY REPOSITORY CONTEXT HELPERS
# =============================================================================
# These functions are maintained for backward compatibility.
# New code should prefer the monorepo/workspace-aware functions above.
# =============================================================================

# Get repository root, with fallback for non-git repositories.
# NOTE: For monorepo/workspace support, prefer get_gobuildme_root() or get_git_root().
get_repo_root() {
    if git rev-parse --show-toplevel >/dev/null 2>&1; then
        git rev-parse --show-toplevel
        return
    fi

    # Fall back to walking up from the script location until we find a marker
    local script_dir="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    local dir="$script_dir"
    while [[ "$dir" != "/" ]]; do
        if [[ -d "$dir/.git" || -f "$dir/pyproject.toml" || -d "$dir/.gobuildme" ]]; then
            echo "$dir"
            return
        fi
        dir="$(dirname "$dir")"
    done

    # Last resort: script directory
    echo "$script_dir"
}

# Get current branch, with fallback for non-git repositories.
# IMPORTANT: This function should NEVER return "main" as a silent fallback.
# If no branch can be determined, it returns "__NO_BRANCH__" which will trigger
# downstream guards to prevent accidental commits to protected branches.
get_current_branch() {
    # First check if SPECIFY_FEATURE environment variable is set
    if [[ -n "${SPECIFY_FEATURE:-}" ]]; then
        echo "$SPECIFY_FEATURE"
        return
    fi

    # Then check git if available
    if git rev-parse --abbrev-ref HEAD >/dev/null 2>&1; then
        git rev-parse --abbrev-ref HEAD
        return
    fi
    if git branch --show-current >/dev/null 2>&1; then
        local git_branch=""
        git_branch="$(git branch --show-current 2>/dev/null || true)"
        if [[ -n "$git_branch" ]]; then
            echo "$git_branch"
            return
        fi
    fi

    # For non-git repos, try to find the most recently modified feature directory
    local repo_root=$(get_repo_root)
    # Use hidden .gobuildme/specs exclusively because public specs are legacy.
    local specs_dir="$repo_root/.gobuildme/specs"

    if [[ -d "$specs_dir" ]]; then
        # Find the most recently modified directory (no numbering assumption)
        local latest_feature=""
        local latest_time=0

        # Check if there are any subdirectories first
        local has_dirs=false
        for dir in "$specs_dir"/*; do
            if [[ -d "$dir" ]]; then
                has_dirs=true
                break
            fi
        done 2>/dev/null

        if [[ "$has_dirs" == "true" ]]; then
            for dir in "$specs_dir"/*; do
                if [[ -d "$dir" ]]; then
                    local dirname=$(basename "$dir")
                    # Skip system directories and protected branch names
                    if [[ "$dirname" != ".*" ]] && [[ ! "$dirname" =~ ^(main|master|develop|dev|staging|production|prod)$ ]]; then
                        # Get modification time (seconds since epoch)
                        local mod_time
                        if command -v stat >/dev/null 2>&1; then
                            # macOS/BSD stat
                            mod_time=$(stat -f "%m" "$dir" 2>/dev/null || echo "0")
                        else
                            # GNU stat (Linux)
                            mod_time=$(stat -c "%Y" "$dir" 2>/dev/null || echo "0")
                        fi

                        if [[ "$mod_time" -gt "$latest_time" ]]; then
                            latest_time=$mod_time
                            latest_feature=$dirname
                        fi
                    fi
                fi
            done

            if [[ -n "$latest_feature" ]]; then
                echo "$latest_feature"
                return
            fi
        fi
    fi

    # CRITICAL FIX: Do NOT return "main" as fallback - this caused commits to main branch.
    # Return a sentinel value that will fail downstream branch checks.
    echo "__NO_BRANCH__"
    echo "WARNING: Could not determine feature branch. Set SPECIFY_FEATURE or create a feature branch." >&2
}

# Check if we have git available.
has_git() {
    git rev-parse --show-toplevel >/dev/null 2>&1
}

check_feature_branch() {
    local branch="$1"
    local has_git_repo="$2"
    local allow_protected="${3:-false}"

    # For non-git repos, we can't enforce branch naming but still provide output.
    if [[ "$has_git_repo" != "true" ]]; then
        echo "[specify] Warning: Git repository not detected; skipped branch validation" >&2
        return 0
    fi

    # Check for sentinel value indicating branch detection failed
    if [[ "$branch" == "__NO_BRANCH__" ]]; then
        echo "ERROR: Could not determine current branch." >&2
        echo "Please create a feature branch: git checkout -b <feature-name>" >&2
        echo "Or set SPECIFY_FEATURE environment variable to the feature name." >&2
        return 1
    fi

    # Check if it's a meaningful feature branch (not main, master, develop, etc.)
    if [[ "$branch" =~ ^(main|master|develop|dev|staging|production|prod)$ ]]; then
        if [[ "$allow_protected" == "true" ]]; then
            echo "WARNING: Protected branch detected ($branch); continuing because this command allows request/planning work on protected branches." >&2
            echo "Feature-branch enforcement starts at /gbm.implement; do not switch branches just to satisfy request/plan." >&2
            return 0
        fi
        echo "ERROR: Not on a feature branch. Current branch: $branch" >&2
        echo "Feature branches should be named descriptively, like: feature-name or jira-123-feature-name" >&2
        return 1
    fi

    return 0
}

# Determine the specs root directory (hidden by default).
get_specs_root() { echo "$1/.gobuildme/specs"; }

_is_compatible_python_candidate() {
    local candidate="${1:-}"
    [[ -n "$candidate" ]] || return 1
    "$candidate" -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 11) else 1)' >/dev/null 2>&1
}

resolve_gobuildme_python_cmd() {
    local script_dir="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    local repo_src="$script_dir/../../src"
    local candidate=""
    local resolved=""
    local seen=""

    for candidate in "${GBM_PYTHON_CMD:-}" "${PYTHON_CMD:-}" python3.11 python3 python; do
        [[ -n "$candidate" ]] || continue
        if [[ "$candidate" == */* ]]; then
            resolved="$candidate"
        else
            resolved="$(command -v "$candidate" 2>/dev/null || true)"
        fi
        [[ -n "$resolved" ]] || continue
        case " $seen " in
            *" $resolved "*) continue ;;
        esac
        seen="$seen $resolved"

        if _is_compatible_python_candidate "$resolved" && "$resolved" -c "import gobuildme_cli" >/dev/null 2>&1; then
            echo "$resolved"
            return 0
        fi
        if [[ -d "$repo_src" ]] && PYTHONPATH="$repo_src:${PYTHONPATH:-}" "$resolved" -c "import gobuildme_cli" >/dev/null 2>&1; then
            echo "$resolved"
            return 0
        fi
    done

    return 1
}

invoke_gobuildme_python() {
    local python_cmd=""
    local script_dir="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    local repo_src="$script_dir/../../src"

    python_cmd="$(resolve_gobuildme_python_cmd || true)"
    [[ -n "$python_cmd" ]] || return 1

    if [[ -d "$repo_src" ]]; then
        PYTHONPATH="$repo_src:${PYTHONPATH:-}" "$python_cmd" "$@"
        return $?
    fi

    "$python_cmd" "$@"
}

# Normalize a slug to kebab-case lowercase.
# Converts underscores/spaces to hyphens, lowercases, preserves -- separator.
# Example: "MyEpic" → "myepic", "FrontEnd_UI" → "frontend-ui", "My Epic" → "my-epic"
normalize_slug() {
    local input="$1"
    local result
    # Step 1: Lowercase
    result=$(echo "$input" | tr '[:upper:]' '[:lower:]')
    # Step 2: Preserve -- by replacing with placeholder
    result=$(echo "$result" | sed 's/--/__DOUBLE_DASH__/g')
    # Step 3: Replace underscores, spaces, and other non-alphanumeric with hyphens
    result=$(echo "$result" | sed 's/[^a-z0-9-]/-/g')
    # Step 4: Collapse multiple hyphens to single
    result=$(echo "$result" | sed 's/-\+/-/g')
    # Step 5: Restore -- separator
    result=$(echo "$result" | sed 's/__DOUBLE_DASH__/--/g')
    # Step 6: Trim leading/trailing hyphens
    result=$(echo "$result" | sed 's/^-//' | sed 's/-$//')
    echo "$result"
}

# Derive a stable feature slug from request prose without creating a branch.
# Keeps request-phase artifact capture on the current git branch while still
# producing a canonical feature directory name.
derive_feature_slug_from_request() {
    local description="$1"
    local fallback="${2:-feature}"
    local max_len="${3:-63}"
    local sanitized=""
    local token=""
    local candidate=""
    local joined=""
    local count=0

    sanitized=$(printf '%s' "$description" | tr '[:upper:]' '[:lower:]' | sed -E 's#https?://[^[:space:]]+# #g' | sed 's/[^a-z0-9-]/ /g')
    for token in $sanitized; do
        case "$token" in
            ""|a|an|and|all|as|at|by|do|epic|exercise|feature|for|from|github|https|http|in|into|of|on|or|practice|prod|replay|repo|repos|sandbox|subticket|subtickets|task|tasks|the|this|ticket|tickets|to|via|with)
                continue
                ;;
        esac
        if [[ -n "$joined" ]]; then
            joined="${joined}-${token}"
        else
            joined="$token"
        fi
        count=$((count + 1))
        if [[ "$count" -ge 4 ]]; then
            break
        fi
    done

    if [[ -n "$joined" ]]; then
        candidate=$(normalize_slug "$joined")
    else
        candidate=$(normalize_slug "$fallback")
    fi

    candidate="${candidate:0:$max_len}"
    candidate=$(printf '%s' "$candidate" | sed 's/[-_]*$//')
    if [[ -z "$candidate" ]]; then
        candidate="feature"
    fi
    echo "$candidate"
}

# Get feature directory, supporting both standalone and sliced epics.
# For sliced epics (feature_name contains "--"), resolves to specs/epics/<epic>/<slice>/
# For standalone features, resolves to specs/<feature>/
#
# SIGNATURES (backward compatible):
#   get_feature_dir                    # Uses $FEATURE_NAME env var and get_gobuildme_root()
#   get_feature_dir "feature-name"     # Uses specified feature name and get_gobuildme_root()
#   get_feature_dir "$repo_root" "$branch"  # LEGACY: Uses specified repo_root (for backward compat)
#
# RETURNS:
#   - Feature directory path (may not exist yet for new features)
#   - Exit 1 with error if GoBuildMe not initialized (new signature only)
#   - For epic slices (feature_name contains "--"): returns expected path even if not in registry yet
#
# NOTE: If feature_name contains "--", it's an epic slice (<epic>--<slice> format).
#       The function will look in specs/epics/<epic>/<slice>/.
# CONTRACT: LENIENT — returns the *expected* path even when the directory doesn't
# exist yet, allowing downstream logic (mkdir -p) to create it.  This differs from
# the Python implementation (roots.py:get_feature_dir) which uses a STRICT contract
# and returns None when the directory is absent.
get_feature_dir() {
    local root=""
    local feature_name=""
    local specs_root=""

    # Detect signature: 2 args = legacy, 0-1 args = new
    if [[ $# -eq 2 ]]; then
        # LEGACY signature: get_feature_dir "$repo_root" "$branch"
        root="$1"
        feature_name="$2"
        specs_root=$(get_specs_root "$root")
    else
        # NEW signature: get_feature_dir [feature_name]
        feature_name="${1:-$FEATURE_NAME}"
        root=$(get_gobuildme_root)

        # Guard: require valid gobuildme root with .gobuildme/ directory
        if [[ -z "$root" ]] || [[ ! -d "$root/.gobuildme" ]]; then
            echo "ERROR: Cannot resolve feature dir - GoBuildMe not initialized" >&2
            echo "       Run 'gobuildme init .' to initialize GoBuildMe." >&2
            return 1
        fi

        specs_root="$root/.gobuildme/specs"
    fi

    # Step 1: Check flat layout first (existing feature)
    if [[ -d "$specs_root/$feature_name" ]]; then
        echo "$specs_root/$feature_name"
        return 0
    fi

    # Step 2: Parse feature_name for double-dash (epic/slice separator)
    if [[ "$feature_name" == *"--"* ]]; then
        local epic_part="${feature_name%%--*}"    # Everything before first --
        local slice_part="${feature_name#*--}"    # Everything after first --
        local epic=$(normalize_slug "$epic_part")
        local slice=$(normalize_slug "$slice_part")

        # Check registry first (canonical source of truth)
        local registry="$specs_root/epics/$epic/slice-registry.yaml"
        if [[ -f "$registry" ]]; then
            # Verify slice exists in registry (anchored match to avoid substrings)
            if grep -qE "^[[:space:]]*slice_name:[[:space:]]*${slice}$" "$registry" 2>/dev/null; then
                echo "$specs_root/epics/$epic/$slice"
                return 0
            fi
        fi

        # Fallback to directory check
        if [[ -d "$specs_root/epics/$epic/$slice" ]]; then
            echo "$specs_root/epics/$epic/$slice"
            return 0
        fi

        # For epic--slice branches without existing registry:
        # Return the expected path (don't error) - let template show warning
        # This allows /gbm.request to display "orphan slice" warning and let user proceed
        # (Templates handle missing registry gracefully, see request.md step 6)
        echo "$specs_root/epics/$epic/$slice"
        return 0
    fi

    # Step 3: Search epics directory for matching slice (slice-name-only case)
    # Skip this if feature_name contains "--" (we already tried explicit epic path above)
    if [[ -d "$specs_root/epics" ]]; then
        for epic_dir in "$specs_root/epics"/*/; do
            if [[ -d "$epic_dir$feature_name" ]]; then
                echo "$epic_dir$feature_name"
                return 0
            fi
        done
    fi

    # Step 4: For simple features (no "--"): return flat path (may need to be created)
    echo "$specs_root/$feature_name"
    return 0
}

_feature_slug_from_dir_path() {
    local dir_path="$1"
    python3 - "$dir_path" <<'PY'
import pathlib
import sys

path = pathlib.Path(sys.argv[1]).resolve()
parts = list(path.parts)
try:
    idx = parts.index("specs")
except ValueError:
    print("")
    raise SystemExit(0)

tail = parts[idx + 1 :]
if len(tail) >= 3 and tail[0] == "epics":
    print(f"{tail[1]}--{tail[2]}")
elif tail:
    print(tail[0])
else:
    print("")
PY
}

_single_feature_slug_from_specs_root() {
    local specs_root="$1"
    python3 - "$specs_root" <<'PY'
import pathlib
import sys

root = pathlib.Path(sys.argv[1]).resolve()
if not root.is_dir():
    print("")
    raise SystemExit(0)

candidates = []
for child in sorted(root.iterdir()):
    if not child.is_dir():
        continue
    if child.name == "epics":
        for epic_dir in sorted(child.iterdir()):
            if not epic_dir.is_dir():
                continue
            for slice_dir in sorted(epic_dir.iterdir()):
                if slice_dir.is_dir():
                    candidates.append(f"{epic_dir.name}--{slice_dir.name}")
    else:
        candidates.append(child.name)

if len(candidates) == 1:
    print(candidates[0])
else:
    print("")
PY
}

get_active_feature_name() {
    if [[ -n "${FEATURE_NAME:-}" ]]; then
        echo "$FEATURE_NAME"
        return 0
    fi

    local from_pwd=""
    from_pwd=$(_feature_slug_from_dir_path "$(pwd)" 2>/dev/null || echo "")
    if [[ -n "$from_pwd" ]]; then
        echo "$from_pwd"
        return 0
    fi

    local gbm_root=""
    gbm_root=$(get_gobuildme_root 2>/dev/null || echo "")
    if [[ -z "$gbm_root" ]] || [[ ! -d "$gbm_root/.gobuildme" ]]; then
        return 1
    fi

    local current_branch=""
    current_branch=$(get_current_branch 2>/dev/null || echo "")
    if [[ -n "$current_branch" ]]; then
        local branch_feature_dir=""
        branch_feature_dir=$(get_feature_dir "$current_branch" 2>/dev/null || echo "")
        if [[ -n "$branch_feature_dir" ]] && [[ -d "$branch_feature_dir" ]]; then
            echo "$current_branch"
            return 0
        fi
    fi

    local single_feature=""
    single_feature=$(_single_feature_slug_from_specs_root "$gbm_root/.gobuildme/specs" 2>/dev/null || echo "")
    if [[ -n "$single_feature" ]]; then
        echo "$single_feature"
        return 0
    fi

    if [[ -n "$current_branch" ]]; then
        echo "$current_branch"
        return 0
    fi

    return 1
}

# Get all valid feature directories (standalone + sliced).
# Returns paths to all feature directories for spec enumeration.
#
# USAGE:
#   source common.sh
#   REPO_ROOT=$(get_repo_root)
#   for feature_dir in $(get_all_feature_dirs "$REPO_ROOT"); do
#       echo "Processing: $feature_dir"
#   done
#
# RETURNS:
#   - Standalone features: .gobuildme/specs/<feature>/
#   - Sliced features: .gobuildme/specs/epics/<epic>/<slice>/
#
# NOTE: This is infrastructure for progress tracking, telemetry, CI status, etc.
#       If no scripts currently call it, that's intentional - it's available for future use.
get_all_feature_dirs() {
    local repo_root="$1"
    local specs_root
    specs_root=$(get_specs_root "$repo_root")

    # Standalone features: specs/<feature>/
    for d in "$specs_root"/*/; do
        if [[ -d "$d" ]]; then
            local dirname
            dirname=$(basename "$d")
            # Exclude epics directory (it contains sliced features, not standalone)
            if [[ "$dirname" != "epics" ]]; then
                echo "$d"
            fi
        fi
    done

    # Sliced features: specs/epics/<epic>/<slice>/
    if [[ -d "$specs_root/epics" ]]; then
        for epic_dir in "$specs_root/epics"/*/; do
            if [[ -d "$epic_dir" ]]; then
                for slice_dir in "$epic_dir"*/; do
                    if [[ -d "$slice_dir" ]]; then
                        local slice_name
                        slice_name=$(basename "$slice_dir")
                        # Exclude registry file (not a directory, but glob might catch it)
                        if [[ "$slice_name" != "slice-registry.yaml" ]]; then
                            echo "$slice_dir"
                        fi
                    fi
                done
            fi
        done
    fi
}

get_feature_paths() {
    # =============================================================================
    # WORKSPACE-AWARE FEATURE PATH RESOLUTION
    # =============================================================================
    # Uses new monorepo/workspace root resolution functions:
    # - get_gobuildme_root(): Nearest .gobuildme/ for feature artifacts
    # - get_workspace_root(): Workspace/monorepo root for constitution
    # - get_git_root(): Git repo for branch operations
    # =============================================================================

    local gbm_root=$(get_gobuildme_root)
    local workspace_root=$(get_workspace_root)
    local git_root=$(get_git_root)
    local current_branch=$(get_current_branch)
    local feature_name=""
    local has_git_repo="false"
    local deployment_mode=$(get_mode)

    if has_git; then
        has_git_repo="true"
    fi

    # Validate GoBuildMe is initialized
    if [[ -z "$gbm_root" ]] || [[ ! -d "$gbm_root/.gobuildme" ]]; then
        echo "ERROR: GoBuildMe not initialized. Run 'gobuildme init .' first." >&2
        return 1
    fi

    feature_name=$(get_active_feature_name 2>/dev/null || echo "")
    if [[ -z "$feature_name" ]]; then
        echo "ERROR: Failed to resolve active feature name from FEATURE_NAME, current directory, branch, or existing feature context" >&2
        return 1
    fi

    # Use new 1-arg signature for workspace-aware feature directory resolution
    local feature_dir=$(get_feature_dir "$feature_name")
    if [[ -z "$feature_dir" ]]; then
        echo "ERROR: Failed to resolve feature directory for feature '$feature_name'" >&2
        return 1
    fi

    # Resolve workspace-aware paths
    local constitution_path=$(get_constitution_path)
    local architecture_dirs=$(get_architecture_dirs | tr '\n' ':' | sed 's/:$//')

    # Legacy alias for backward compatibility
    local repo_root="${git_root:-$gbm_root}"

    cat <<EOF
REPO_ROOT='$repo_root'
GBM_ROOT='$gbm_root'
WORKSPACE_ROOT='$workspace_root'
GIT_ROOT='$git_root'
CURRENT_BRANCH='$current_branch'
FEATURE_NAME='$feature_name'
HAS_GIT='$has_git_repo'
MODE='$deployment_mode'
FEATURE_DIR='$feature_dir'
REQUEST_FILE='$feature_dir/request.md'
FEATURE_SPEC='$feature_dir/spec.md'
IMPL_PLAN='$feature_dir/plan.md'
TASKS='$feature_dir/tasks.md'
RESEARCH='$feature_dir/research.md'
DATA_MODEL='$feature_dir/data-model.md'
QUICKSTART='$feature_dir/quickstart.md'
CONTRACTS_DIR='$feature_dir/contracts'
PRD='$feature_dir/docs/references/PRD.md'
CONSTITUTION_PATH='$constitution_path'
ARCHITECTURE_DIRS='$architecture_dirs'
EOF
}

# Lightweight status helpers used by setup commands to report readiness.
check_file() { [[ -f "$1" ]] && echo "  ✓ $2" || echo "  ✗ $2"; }
check_dir() { [[ -d "$1" && -n $(ls -A "$1" 2>/dev/null) ]] && echo "  ✓ $2" || echo "  ✗ $2"; }

# =============================================================================
# SCOPE VALIDATION HELPERS
# =============================================================================
# These functions support slice scope validation and constitution traceability.
# Used by validate-slice-consistency.sh and other validation scripts.
# =============================================================================

# Get base branch for git diff comparison.
# Priority: constitution config -> origin/HEAD -> "main" fallback
#
# Usage: BASE=$(get_base_branch)
get_base_branch() {
    local constitution_path
    constitution_path=$(get_constitution_path 2>/dev/null)

    # 1. Check constitution for explicit config
    if [[ -n "$constitution_path" ]] && [[ -f "$constitution_path" ]]; then
        local constitution_branch
        constitution_branch=$(python3 -c "import re,sys; m=re.search(r'<!-- default_branch: (\w+)', open(sys.argv[1]).read()); print(m.group(1) if m else '')" "$constitution_path" 2>/dev/null || echo "")
        if [[ -n "$constitution_branch" ]]; then
            echo "$constitution_branch"
            return
        fi
    fi

    # 2. Try origin/HEAD
    local origin_head
    origin_head=$(git symbolic-ref refs/remotes/origin/HEAD 2>/dev/null | sed 's@refs/remotes/origin/@@')
    if [[ -n "$origin_head" ]]; then
        echo "$origin_head"
        return
    fi

    # 3. Fallback
    echo "main"
}

# Normalize git diff path to scope path format based on registry_mode.
# Git diff paths are always repo-relative; scope paths vary by mode.
#
# Usage: NORMALIZED=$(normalize_path_for_scope "$file" "$registry_mode" "$module_path" "$repo_path")
normalize_path_for_scope() {
    local file="$1"
    local mode="$2"
    local mod_path="$3"
    local repo_path="$4"

    case "$mode" in
        local)
            # No normalization needed - both repo-relative
            echo "$file"
            ;;
        cross_module)
            # Strip module_path prefix from repo-relative git diff path
            if [[ -n "$mod_path" ]] && [[ "$file" == "$mod_path/"* ]]; then
                echo "${file#$mod_path/}"
            else
                echo "$file"
            fi
            ;;
        cross_repo)
            # Prefix repo_path to repo-relative git diff path
            if [[ -n "$repo_path" ]]; then
                echo "$repo_path/$file"
            else
                echo "$file"
            fi
            ;;
        *)
            echo "$file"
            ;;
    esac
}

# Check if a file path matches allowed scope in scope.json.
# Uses Python for reliable glob matching (pathlib handles ** correctly).
# Returns 0 if in scope, 1 if out of scope.
#
# Usage: if is_file_in_scope "$file" "$scope_json"; then ...; fi
is_file_in_scope() {
    local file="$1"
    local scope_file="$2"

    python3 << EOF
import json
from pathlib import PurePath
import fnmatch

with open('$scope_file') as f:
    scope = json.load(f)

file_path = '$file'

def matches_pattern(path, pattern):
    variants = {pattern}
    if "**/" in pattern:
        variants.add(pattern.replace("**/", ""))
    if "/**" in pattern:
        variants.add(pattern.replace("/**", ""))
    for candidate in variants:
        if fnmatch.fnmatch(path, candidate):
            return True
        if "**" in candidate and PurePath(path).match(candidate):
            return True
    return False

# 1. CHECK EXPLICIT ALLOWED_FILES FIRST
if file_path in scope.get('allowed_files', []):
    exit(0)  # Exact match

# 2. CHECK EXCLUDES
for pattern in scope.get('excludes', []):
    if matches_pattern(file_path, pattern):
        exit(1)  # Explicitly excluded

# 3. CHECK ALLOWED_PATTERNS (glob matching)
for pattern in scope.get('allowed_patterns', []):
    if matches_pattern(file_path, pattern):
        exit(0)

exit(1)  # Not in any allowed path/pattern
EOF
    return $?
}

# JSON helper with Python fallback (jq preferred).
# Usage: VALUE=$(json_get "$file" "key")
json_get() {
    local file="$1"
    local key="$2"
    if command -v jq &>/dev/null; then
        jq -r ".$key // empty" "$file" 2>/dev/null
    else
        python3 -c "import json; d=json.load(open('$file')); print(d.get('$key', '') if d.get('$key') is not None else '')" 2>/dev/null || echo ""
    fi
}

# YAML helper with fallback chain: yq -> Python yaml -> grep.
# Usage: VALUE=$(yaml_get "$file" "key")
yaml_get() {
    local file="$1"
    local key="$2"
    if command -v yq &>/dev/null; then
        yq ".$key" "$file" 2>/dev/null | grep -v '^null$' || echo ""
    elif python3 -c "import yaml" 2>/dev/null; then
        python3 -c "
import yaml
with open('$file') as f:
    d = yaml.safe_load(f)
val = d.get('$key', '') if d else ''
print(val if val is not None else '')
" 2>/dev/null || echo ""
    else
        # Last resort: grep for simple top-level keys
        grep -E "^${key}:" "$file" 2>/dev/null | sed "s/^${key}:[[:space:]]*//" | tr -d '"' || echo ""
    fi
}

# =============================================================================
# FAST TOOL DETECTION AND WRAPPERS (ripgrep/fd)
# =============================================================================
# These wrapper functions provide unified interfaces for text search and file
# discovery, using ripgrep (rg) and fd when available, with graceful fallback
# to grep and find when not installed.
#
# Performance benefits:
#   - ripgrep (rg): ~40x faster than grep for text search
#   - fd: ~5.5x faster than find for file discovery
#
# Tool installation:
#   - Run 'gobuildme install-tools' to install ripgrep and fd
#   - Or install manually: brew install ripgrep fd (macOS)
#                          cargo install ripgrep fd-find (cross-platform)
#
# Detection runs once at source time and caches results in global variables.
# =============================================================================

# Global tool detection cache (Bash 3.2 compatible - no declare -g)
_GOBUILDME_HAS_RG=""
_GOBUILDME_HAS_FD=""
_GOBUILDME_TOOLS_DETECTED=""

# Detect fast tools (runs once at source time).
# Sets _GOBUILDME_HAS_RG and _GOBUILDME_HAS_FD to "1" if available.
#
# Usage: Called automatically when common.sh is sourced
_detect_fast_tools() {
    # Skip if already detected
    if [[ -n "$_GOBUILDME_TOOLS_DETECTED" ]]; then
        return 0
    fi

    # Check for ripgrep
    if command -v rg >/dev/null 2>&1; then
        _GOBUILDME_HAS_RG="1"
    fi

    # Check for fd
    if command -v fd >/dev/null 2>&1; then
        _GOBUILDME_HAS_FD="1"
    fi

    _GOBUILDME_TOOLS_DETECTED="1"
}

# search_text - Text search with ripgrep/grep fallback
#
# Usage: search_text "pattern" [path]
#   pattern: Search pattern (required)
#   path: Directory or file to search (default: current directory)
#
# Returns: Matching lines with file:line format
# Exit codes: 0=matches found, 1=no matches, 2=invalid input
#
# Examples:
#   search_text "TODO" src/
#   search_text "function.*init" .
search_text() {
    local pattern="$1"
    local path="${2:-.}"

    # Validate pattern
    if [[ -z "$pattern" ]]; then
        echo "ERROR: search_text requires a pattern" >&2
        return 2
    fi

    # Use ripgrep if available
    if [[ -n "$_GOBUILDME_HAS_RG" ]]; then
        rg --no-heading --line-number "$pattern" "$path"
        return $?
    fi

    # Fall back to grep
    grep -rn "$pattern" "$path"
    return $?
}

# find_files - File discovery with fd/find fallback
#
# Usage: find_files path [find_args...]
#   path: Directory to search (required)
#   find_args: Additional arguments passed to find/fd
#
# Returns: One file path per line
#
# Examples:
#   find_files src/ -name "*.py"
#   find_files . -type f -name "*.md"
find_files() {
    local path="$1"
    shift

    # Validate path
    if [[ -z "$path" ]]; then
        echo "ERROR: find_files requires a path" >&2
        return 2
    fi

    # Use fd if available (note: fd uses different arg syntax)
    if [[ -n "$_GOBUILDME_HAS_FD" ]]; then
        # Translate common find args to fd
        local fd_args=()
        local pattern=""
        local file_type=""

        while [[ $# -gt 0 ]]; do
            case "$1" in
                -name)
                    shift
                    pattern="$1"
                    ;;
                -type)
                    shift
                    case "$1" in
                        f) file_type="--type=file" ;;
                        d) file_type="--type=directory" ;;
                    esac
                    ;;
                *)
                    fd_args+=("$1")
                    ;;
            esac
            shift
        done

        # Build fd command
        if [[ -n "$pattern" ]]; then
            # Convert glob to regex for fd (*.py -> \.py$)
            local fd_pattern
            fd_pattern=$(echo "$pattern" | sed 's/\./\\./g' | sed 's/\*/.*/g' | sed 's/\?/./g')
            fd_pattern="${fd_pattern}\$"  # Anchor at end
            if [[ -n "$file_type" ]]; then
                fd "$fd_pattern" "$path" $file_type "${fd_args[@]}" 2>/dev/null
            else
                fd "$fd_pattern" "$path" "${fd_args[@]}" 2>/dev/null
            fi
        else
            if [[ -n "$file_type" ]]; then
                fd . "$path" $file_type "${fd_args[@]}" 2>/dev/null
            else
                fd . "$path" "${fd_args[@]}" 2>/dev/null
            fi
        fi
        return $?
    fi

    # Fall back to find
    find "$path" "$@"
    return $?
}

# search_files - Search for files containing pattern (paths only)
#
# Usage: search_files "pattern" [path]
#   pattern: Search pattern (required)
#   path: Directory to search (default: current directory)
#
# Returns: One file path per line (no content)
# Exit codes: 0=matches found, 1=no matches, 2=invalid input
#
# Examples:
#   search_files "import asyncio" src/
#   search_files "class.*Handler" .
search_files() {
    local pattern="$1"
    local path="${2:-.}"

    # Validate pattern
    if [[ -z "$pattern" ]]; then
        echo "ERROR: search_files requires a pattern" >&2
        return 2
    fi

    # Use ripgrep -l if available
    if [[ -n "$_GOBUILDME_HAS_RG" ]]; then
        rg -l "$pattern" "$path"
        return $?
    fi

    # Fall back to grep -l
    grep -rl "$pattern" "$path"
    return $?
}

# ---------------------------------------------------------------------------
# Shared source-file predicates (used by analyze-architecture + validate-architecture-docs)
# ---------------------------------------------------------------------------

# Returns the canonical list of source-file extensions to scan for.
# Consumed by has_source_files() — kept in one place to eliminate drift.
list_source_extensions() {
    echo "php py js ts java go rb cs rs kt swift cpp c"
}

list_architecture_relevant_manifests() {
    echo "package.json pyproject.toml go.mod Cargo.toml pom.xml build.gradle build.gradle.kts Gemfile composer.json setup.py setup.cfg CMakeLists.txt"
}

# has_source_files <scan_root>
# Returns 0 if the given directory contains at least one source file
# (matching list_source_extensions), excluding generated/vendored dirs.
# Uses absolute-safe exclude patterns (R5-1).
has_source_files() {
    local root="${1:-.}"
    local ext
    for ext in $(list_source_extensions); do
        if find "$root" -type f -name "*.$ext" \
            -not -path "*/.gobuildme/*" \
            -not -path "*/node_modules/*" \
            -not -path "*/venv/*" \
            -not -path "*/.venv/*" \
            -not -path "*/vendor/*" \
            -not -path "*/__pycache__/*" \
            -not -path "*/dist/*" \
            -not -path "*/build/*" \
            -not -path "*/.git/*" \
            -print -quit 2>/dev/null | grep -q .; then
            return 0
        fi
    done
    return 1
}

repo_has_architecture_relevant_artifacts() {
    local root="${1:-.}"
    local manifest=""
    for manifest in $(list_architecture_relevant_manifests); do
        if [[ -f "$root/$manifest" ]]; then
            return 0
        fi
    done
    has_source_files "$root"
}

# ---------------------------------------------------------------------------
# Workflow Enforcement Value Reader (shared across ready-to-push, check-prerequisites)
# ---------------------------------------------------------------------------

# Read a workflow_enforcement value from config.yaml, falling back to legacy manifest.json.
# Falls back to $2 (default) when common.sh is not loaded, config/manifest is missing, or key is absent.
#
# Usage: value=$(read_workflow_enforcement_value "key" "default")
read_workflow_enforcement_value() {
  local key="$1"
  local default_value="$2"
  local gbm_root=""
  local manifest_file=""
  local config_file=""
  local config_value=""
  local python_cmd=""
  if type get_gobuildme_root >/dev/null 2>&1; then
    gbm_root=$(get_gobuildme_root 2>/dev/null || echo "")
  fi
  manifest_file="${gbm_root}/.gobuildme/manifest.json"
  config_file="${gbm_root}/.gobuildme/config.yaml"
  if [ -n "$gbm_root" ] && [ -f "$config_file" ]; then
    config_value=$(_read_config_yaml_section_value "$config_file" "workflow_enforcement" "$key" 2>/dev/null | head -1)
    if [ -z "$config_value" ] && [ "$key" = "task_completion_gate" ]; then
      config_value=$(_read_config_yaml_section_value "$config_file" "workflow_enforcement" "task_gate_mode" 2>/dev/null | head -1)
    fi
    if [ -n "$config_value" ]; then
      echo "$config_value" | tr '[:upper:]' '[:lower:]'
      return 0
    fi
  fi
  if [ -n "$gbm_root" ] && [ -f "$manifest_file" ]; then
    if command -v python3 >/dev/null 2>&1; then
      python_cmd="python3"
    elif command -v python >/dev/null 2>&1; then
      python_cmd="python"
    fi
    if [ -n "$python_cmd" ]; then
      "$python_cmd" - "$manifest_file" "$key" "$default_value" <<'PYEOF' 2>/dev/null || echo "$default_value"
import json
import sys
from pathlib import Path

manifest_path, key, default = sys.argv[1:4]
try:
    data = json.load(open(manifest_path, "r", encoding="utf-8"))
    try:
        from gobuildme_cli.core.project_config import manifest_with_project_config
        data = manifest_with_project_config(Path(manifest_path).parent.parent, data)
    except Exception:
        pass
except Exception:
    print(default)
    raise SystemExit(0)

wf = data.get("workflow_enforcement", {}) if isinstance(data, dict) else {}
if not isinstance(wf, dict):
    print(default)
    raise SystemExit(0)

value = wf.get(key)
if value is None and key == "task_completion_gate":
    value = wf.get("task_gate_mode")
if value is None:
    value = default
print(str(value).strip().lower() or default)
PYEOF
      return 0
    fi
  fi
  echo "$default_value"
}

read_default_persona_value() {
  local root="$1"
  local value=""
  if [ -n "$root" ] && [ -f "$root/.gobuildme/config.yaml" ]; then
    value=$(_read_config_yaml_section_value "$root/.gobuildme/config.yaml" "personas" "default_persona" 2>/dev/null | head -1)
    if [ -n "$value" ]; then
      echo "$value"
      return 0
    fi
  fi
  if [ -n "$root" ] && [ -f "$root/.gobuildme/config/personas.yaml" ]; then
    yaml_get "$root/.gobuildme/config/personas.yaml" "default_persona" 2>/dev/null || echo ""
    return 0
  fi
  echo ""
}

read_project_context_value() {
  local key="$1"
  local default_value="$2"
  local gbm_root=""
  local manifest_file=""
  local python_cmd=""
  if type get_gobuildme_root >/dev/null 2>&1; then
    gbm_root=$(get_gobuildme_root 2>/dev/null || echo "")
  fi
  manifest_file="${gbm_root}/.gobuildme/manifest.json"
  if [ -n "$gbm_root" ] && [ -f "$manifest_file" ]; then
    if command -v python3 >/dev/null 2>&1; then
      python_cmd="python3"
    elif command -v python >/dev/null 2>&1; then
      python_cmd="python"
    fi
    if [ -n "$python_cmd" ]; then
      "$python_cmd" - "$manifest_file" "$key" "$default_value" <<'PYEOF' 2>/dev/null || echo "$default_value"
import json
import sys

manifest_path, key, default = sys.argv[1:4]
try:
    data = json.load(open(manifest_path, "r", encoding="utf-8"))
except Exception:
    print(default)
    raise SystemExit(0)

project_context = data.get("project_context", {}) if isinstance(data, dict) else {}
if not isinstance(project_context, dict):
    print(default)
    raise SystemExit(0)

value = project_context.get(key)
if value is None:
    value = default
print(str(value).strip().lower() or default)
PYEOF
      return 0
    fi
  fi
  echo "$default_value"
}

architecture_baseline_required() {
    local root="${1:-.}"
    local project_mode=""
    project_mode="$(read_project_context_value "project_mode" "unknown")"
    if [[ "$project_mode" == "existing" ]]; then
        return 0
    fi
    repo_has_architecture_relevant_artifacts "$root"
}

# Read or execute the manifest-backed test runner contract.
# Returns JSON when configured; exits non-zero when the contract is absent or invalid.
run_test_runner_contract() {
  local kind="${1:-full}"
  shift || true
  local gbm_root=""
  local manifest_file=""
  local script_dir=""
  local helper=""
  local args=()

  if type get_gobuildme_root >/dev/null 2>&1; then
    gbm_root=$(get_gobuildme_root 2>/dev/null || echo "")
  fi
  if [[ -z "$gbm_root" ]]; then
    return 3
  fi

  manifest_file="${gbm_root}/.gobuildme/manifest.json"
  [[ -f "$manifest_file" ]] || return 3

  script_dir="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  helper="$script_dir/../test-runner-contract.py"
  [[ -f "$helper" ]] || return 3

  if ! type invoke_gobuildme_python >/dev/null 2>&1; then
    return 3
  fi

  args=("$helper" "--manifest" "$manifest_file" "--kind" "$kind" "--execute" "--json")
  while [[ $# -gt 0 ]]; do
    args+=("--path" "$1")
    shift
  done

  invoke_gobuildme_python "${args[@]}"
}

# Run detection at source time
_detect_fast_tools
