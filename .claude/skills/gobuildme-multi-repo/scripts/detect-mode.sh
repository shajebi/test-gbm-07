#!/usr/bin/env bash
# Purpose : Detect GoBuildMe deployment mode and resolve root paths.
# Why     : Provides a standalone, reusable entry point for determining whether
#           the current project uses single, monorepo, or workspace mode.
# How     : Sources common.sh if available, otherwise implements detection inline.
#           Outputs MODE, GBM_ROOT, and WORKSPACE_ROOT variables.
#
# Compatibility: Bash 3.2+ (macOS default)
#
# Usage:
#   source detect-mode.sh
#   echo "Mode: $MODE"
#   echo "GoBuildMe Root: $GBM_ROOT"
#   echo "Workspace Root: $WORKSPACE_ROOT"
#
# Environment variable overrides:
#   GOBUILDME_MODE           - Force deployment mode
#   GOBUILDME_TARGET_ROOT    - Override GoBuildMe root
#   GOBUILDME_WORKSPACE_ROOT - Override workspace root

# =============================================================================
# ATTEMPT TO SOURCE COMMON.SH
# =============================================================================
# If common.sh is available (running inside a GoBuildMe-initialized project),
# source it to reuse the canonical implementations. Otherwise, implement
# detection inline using the same algorithms.
# =============================================================================

_DETECT_MODE_SOURCED_COMMON=""

_try_source_common() {
    # Strategy 1: Walk up from CWD to find .gobuildme/scripts/bash/common.sh
    local dir
    dir="$(pwd)"
    while [ "$dir" != "/" ]; do
        if [ -f "$dir/.gobuildme/scripts/bash/common.sh" ]; then
            # shellcheck disable=SC1091
            . "$dir/.gobuildme/scripts/bash/common.sh"
            _DETECT_MODE_SOURCED_COMMON="1"
            return 0
        fi
        dir="$(dirname "$dir")"
    done

    # Strategy 2: Relative to this script (if running from gobuildme repo)
    local script_dir
    script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    local repo_common="$script_dir/../../../scripts/bash/common.sh"
    if [ -f "$repo_common" ]; then
        # shellcheck disable=SC1090
        . "$repo_common"
        _DETECT_MODE_SOURCED_COMMON="1"
        return 0
    fi

    return 1
}

_try_source_common

# =============================================================================
# INLINE IMPLEMENTATION (used when common.sh is not available)
# =============================================================================
# These functions mirror the logic in scripts/bash/common.sh and
# src/gobuildme_cli/core/roots.py. They use only bash 3.2-compatible constructs.
# =============================================================================

if [ -z "$_DETECT_MODE_SOURCED_COMMON" ]; then

    # Read mode from manifest.json without jq dependency.
    # Uses grep/sed for portable JSON parsing.
    #
    # Returns the mode value or empty string on failure.
    _read_manifest_mode() {
        local manifest="$1"
        if [ -f "$manifest" ]; then
            grep -o '"mode"[[:space:]]*:[[:space:]]*"[^"]*"' "$manifest" 2>/dev/null | \
                sed 's/.*"mode"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/' | head -1
        fi
    }

    # Internal helper to check workspace mode without recursion.
    _get_workspace_root_internal() {
        if [ -n "${GOBUILDME_WORKSPACE_ROOT:-}" ]; then
            echo "$GOBUILDME_WORKSPACE_ROOT"
            return 0
        fi
        local dir
        dir="$(pwd)"
        while [ "$dir" != "/" ]; do
            if [ -d "$dir/.gobuildme" ]; then
                local manifest="$dir/.gobuildme/manifest.json"
                local mode
                mode=$(_read_manifest_mode "$manifest")
                if [ "$mode" = "workspace" ] || [ "$mode" = "monorepo" ]; then
                    echo "$dir"
                    return 0
                fi
            fi
            dir="$(dirname "$dir")"
        done
    }

    # Returns nearest .gobuildme/ from CWD (for feature artifacts).
    # Honors GOBUILDME_TARGET_ROOT but NOT GOBUILDME_WORKSPACE_ROOT.
    #
    # Fallback behavior differs by mode:
    #   Monorepo:  Falls back to monorepo root (modules share same git repo)
    #   Workspace: Returns empty if repo not initialized (repos are separate)
    #   Single:    Falls back to git root (backward compat)
    get_gobuildme_root() {
        # 1. Honor explicit override
        if [ -n "${GOBUILDME_TARGET_ROOT:-}" ]; then
            echo "$GOBUILDME_TARGET_ROOT"
            return 0
        fi

        # 2. Walk up from CWD to find nearest .gobuildme/
        local dir
        dir="$(pwd)"
        while [ "$dir" != "/" ]; do
            if [ -d "$dir/.gobuildme" ]; then
                echo "$dir"
                return 0
            fi
            dir="$(dirname "$dir")"
        done

        # 3. Check mode to determine fallback behavior
        local workspace_root
        workspace_root=$(_get_workspace_root_internal)
        if [ -n "$workspace_root" ]; then
            local mode
            mode=$(_read_manifest_mode "$workspace_root/.gobuildme/manifest.json")

            # MONOREPO mode: Fall back to monorepo root
            if [ "$mode" = "monorepo" ]; then
                echo "$workspace_root"
                return 0
            fi

            # WORKSPACE mode: Require explicit init
            return 1
        fi

        # 4. SINGLE-REPO mode: Fall back to git root (backward compat)
        local git_root
        git_root=$(git rev-parse --show-toplevel 2>/dev/null)
        if [ -n "$git_root" ]; then
            echo "$git_root"
        fi
    }

    # Returns workspace/monorepo root (for constitution, global settings).
    # Requires explicit mode: workspace or monorepo in manifest.json.
    get_workspace_root() {
        # 1. Honor explicit override
        if [ -n "${GOBUILDME_WORKSPACE_ROOT:-}" ]; then
            echo "$GOBUILDME_WORKSPACE_ROOT"
            return 0
        fi

        # 2. Find outermost .gobuildme/ with explicit workspace/monorepo mode
        local dir
        dir="$(pwd)"
        local workspace_candidate=""

        while [ "$dir" != "/" ]; do
            if [ -d "$dir/.gobuildme" ]; then
                local manifest="$dir/.gobuildme/manifest.json"
                local mode
                mode=$(_read_manifest_mode "$manifest")
                if [ "$mode" = "workspace" ] || [ "$mode" = "monorepo" ]; then
                    workspace_candidate="$dir"
                    # Continue walking up to find outermost
                fi
            fi
            dir="$(dirname "$dir")"
        done

        # 3. Return workspace root if found, else nearest .gobuildme/
        if [ -n "$workspace_candidate" ]; then
            echo "$workspace_candidate"
        else
            get_gobuildme_root
        fi
    }

    # Returns deployment mode: "single" | "monorepo" | "workspace".
    # Walks UP to find outermost manifest with mode (not nearest).
    get_mode() {
        # Check env override first
        if [ -n "${GOBUILDME_MODE:-}" ]; then
            echo "$GOBUILDME_MODE"
            return 0
        fi

        # Walk up to find outermost .gobuildme/ with mode in manifest
        local dir
        dir="$(pwd)"
        local found_mode="single"

        while [ "$dir" != "/" ]; do
            if [ -d "$dir/.gobuildme" ]; then
                local manifest="$dir/.gobuildme/manifest.json"
                local mode
                mode=$(_read_manifest_mode "$manifest")
                if [ -n "$mode" ]; then
                    found_mode="$mode"
                    # Continue walking up to find outermost
                fi
            fi
            dir="$(dirname "$dir")"
        done

        echo "$found_mode"
    }

fi  # end of inline implementation guard

# =============================================================================
# DETECT AND EXPORT
# =============================================================================
# Run detection and set variables for the caller.
# =============================================================================

MODE=$(get_mode)
GBM_ROOT=$(get_gobuildme_root)
WORKSPACE_ROOT=$(get_workspace_root)

# Output for non-sourced usage (script invoked directly)
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    echo "MODE=$MODE"
    echo "GBM_ROOT=$GBM_ROOT"
    echo "WORKSPACE_ROOT=$WORKSPACE_ROOT"
fi
