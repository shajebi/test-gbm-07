#!/usr/bin/env bash
# Purpose : Resolve feature directory paths based on deployment mode.
# Why     : Provides a standalone, reusable entry point for resolving feature
#           artifact directories across single, monorepo, and workspace modes.
# How     : Sources detect-mode.sh for mode detection, then resolves the feature
#           directory using the same algorithm as common.sh get_feature_dir().
#
# Compatibility: Bash 3.2+ (macOS default)
#
# Usage:
#   source resolve-paths.sh
#   FEATURE_DIR=$(resolve_feature_path "my-feature")
#   echo "Feature directory: $FEATURE_DIR"
#
#   # Epic slice support
#   SLICE_DIR=$(resolve_feature_path "user-auth--backend-api")
#   echo "Slice directory: $SLICE_DIR"
#
#   # Direct invocation
#   ./resolve-paths.sh my-feature
#
# Arguments:
#   $1 - Feature name (required). If it contains "--", it is treated as an
#        epic slice in <epic>--<slice> format.

# =============================================================================
# SOURCE DETECTION
# =============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Source detect-mode.sh for MODE, GBM_ROOT, WORKSPACE_ROOT
# shellcheck disable=SC1091
. "$SCRIPT_DIR/detect-mode.sh"

# =============================================================================
# SLUG NORMALIZATION
# =============================================================================
# Converts input to kebab-case lowercase, preserving -- as epic/slice separator.
# =============================================================================

_normalize_slug() {
    local input="$1"
    local result
    # Step 1: Lowercase
    result=$(echo "$input" | tr '[:upper:]' '[:lower:]')
    # Step 2: Preserve -- by replacing with placeholder
    result=$(echo "$result" | sed 's/--/__DOUBLE_DASH__/g')
    # Step 3: Replace non-alphanumeric (except hyphens) with hyphens
    result=$(echo "$result" | sed 's/[^a-z0-9-]/-/g')
    # Step 4: Collapse multiple hyphens to single
    result=$(echo "$result" | sed 's/-\{2,\}/-/g')
    # Step 5: Restore -- separator
    result=$(echo "$result" | sed 's/__DOUBLE_DASH__/--/g')
    # Step 6: Trim leading/trailing hyphens
    result=$(echo "$result" | sed 's/^-//' | sed 's/-$//')
    echo "$result"
}

# =============================================================================
# FEATURE PATH RESOLUTION
# =============================================================================
# Resolves the feature directory path supporting:
#   1. Flat layout: .gobuildme/specs/<feature>/
#   2. Epic/slice layout: .gobuildme/specs/epics/<epic>/<slice>/
#   3. Slice-name-only search across epic directories
#
# Safety model:
#   - Rejects invalid/path-traversal slugs (e.g., ../../outside, foo/bar)
#   - Requires existing registry entry or directory for epic slices
#   - Returns non-zero for unresolved epic slices
# =============================================================================

_is_valid_feature_segment() {
    local segment="$1"
    [[ "$segment" =~ ^[a-zA-Z0-9][a-zA-Z0-9_-]*$ ]]
}

_is_valid_feature_slug() {
    local slug="$1"

    if [ -z "$slug" ]; then
        return 1
    fi

    # Block traversal/path separators early
    case "$slug" in
        *".."*|*"/"*|*"\\\\"*)
            return 1
            ;;
    esac

    if [[ "$slug" == *"--"* ]]; then
        # Must contain exactly one epic/slice delimiter with non-empty parts
        local left="${slug%%--*}"
        local right="${slug#*--}"
        if [ -z "$left" ] || [ -z "$right" ] || [[ "$right" == *"--"* ]]; then
            return 1
        fi
        _is_valid_feature_segment "$left" && _is_valid_feature_segment "$right"
        return $?
    fi

    _is_valid_feature_segment "$slug"
}

resolve_feature_path() {
    local feature_name="$1"

    if [ -z "$feature_name" ]; then
        echo "ERROR: resolve_feature_path requires a feature name argument" >&2
        return 1
    fi

    if ! _is_valid_feature_slug "$feature_name"; then
        echo "ERROR: Invalid feature slug '$feature_name'" >&2
        echo "       Allowed: alphanumeric with '-' or '_', optional single '--' for epic slices." >&2
        return 1
    fi

    # Require valid GoBuildMe root
    if [ -z "$GBM_ROOT" ] || [ ! -d "$GBM_ROOT/.gobuildme" ]; then
        echo "ERROR: Cannot resolve feature path - GoBuildMe not initialized" >&2
        echo "       Run 'gobuildme init .' to initialize GoBuildMe." >&2
        return 1
    fi

    local specs_root="$GBM_ROOT/.gobuildme/specs"

    # Step 1: Check flat layout first (existing feature)
    if [ -d "$specs_root/$feature_name" ]; then
        echo "$specs_root/$feature_name"
        return 0
    fi

    # Step 2: Parse feature_name for double-dash (epic/slice separator)
    case "$feature_name" in
        *--*)
            local epic_part="${feature_name%%--*}"
            local slice_part="${feature_name#*--}"
            local epic
            epic=$(_normalize_slug "$epic_part")
            local slice
            slice=$(_normalize_slug "$slice_part")

            # Check registry first (canonical source of truth)
            local registry="$specs_root/epics/$epic/slice-registry.yaml"
            if [ -f "$registry" ]; then
                if grep -qE "^[[:space:]]*slice_name:[[:space:]]*${slice}$" "$registry" 2>/dev/null; then
                    echo "$specs_root/epics/$epic/$slice"
                    return 0
                fi
            fi

            # Fallback to directory check
            if [ -d "$specs_root/epics/$epic/$slice" ]; then
                echo "$specs_root/epics/$epic/$slice"
                return 0
            fi

            echo "ERROR: Epic slice '$feature_name' not found." >&2
            echo "       Expected registry entry or directory at: $specs_root/epics/$epic/$slice" >&2
            echo "       Run /gbm.request on the slice branch to create/register this slice." >&2
            return 1
            ;;
    esac

    # Step 3: Search epics directory for matching slice (slice-name-only case)
    if [ -d "$specs_root/epics" ]; then
        for epic_dir in "$specs_root/epics"/*/; do
            if [ -d "$epic_dir$feature_name" ]; then
                echo "$epic_dir$feature_name"
                return 0
            fi
        done
    fi

    # Step 4: For simple features (no "--"): return flat path (may need to be created)
    echo "$specs_root/$feature_name"
    return 0
}

# =============================================================================
# RESOLVE CONSTITUTION PATH
# =============================================================================
# Constitution is always read from the workspace root.
# =============================================================================

resolve_constitution_path() {
    local root="${WORKSPACE_ROOT:-$GBM_ROOT}"
    if [ -n "$root" ]; then
        if [ -f "$root/.gobuildme/policies/constitution.md" ]; then
            echo "$root/.gobuildme/policies/constitution.md"
        else
            echo "$root/.gobuildme/memory/constitution.md"
        fi
    fi
}

# =============================================================================
# RESOLVE ARCHITECTURE DIRECTORIES
# =============================================================================
# Returns architecture directories in search order: module level -> root level.
# Output is one directory per line.
# =============================================================================

resolve_architecture_dirs() {
    if [ -z "$GBM_ROOT" ]; then
        return 0
    fi

    # 1. Module/repo level (nearest .gobuildme/)
    local module_arch_dir="$GBM_ROOT/.gobuildme/docs/technical/architecture"
    if [ -d "$module_arch_dir" ]; then
        echo "$module_arch_dir"
    fi

    # 2. Workspace/monorepo root level (if different)
    if [ -n "$WORKSPACE_ROOT" ] && [ "$WORKSPACE_ROOT" != "$GBM_ROOT" ]; then
        local root_arch_dir="$WORKSPACE_ROOT/.gobuildme/docs/technical/architecture"
        if [ -d "$root_arch_dir" ]; then
            echo "$root_arch_dir"
        fi
    fi
}

# =============================================================================
# DIRECT INVOCATION
# =============================================================================
# When invoked directly (not sourced), resolve the feature path from the
# first argument and print all resolved paths.
# =============================================================================

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    if [ $# -lt 1 ]; then
        echo "Usage: $0 <feature-name>" >&2
        echo "" >&2
        echo "Resolves feature directory path based on deployment mode." >&2
        echo "" >&2
        echo "Examples:" >&2
        echo "  $0 my-feature              # Flat layout" >&2
        echo "  $0 user-auth--backend-api   # Epic/slice layout" >&2
        exit 1
    fi

    FEATURE_NAME="$1"
    FEATURE_DIR=$(resolve_feature_path "$FEATURE_NAME")
    CONSTITUTION_PATH=$(resolve_constitution_path)

    echo "MODE=$MODE"
    echo "GBM_ROOT=$GBM_ROOT"
    echo "WORKSPACE_ROOT=$WORKSPACE_ROOT"
    echo "FEATURE_NAME=$FEATURE_NAME"
    echo "FEATURE_DIR=$FEATURE_DIR"
    echo "CONSTITUTION_PATH=$CONSTITUTION_PATH"

    # Architecture directories (colon-separated for easy parsing)
    ARCH_DIRS=""
    while IFS= read -r dir; do
        if [ -n "$dir" ]; then
            if [ -n "$ARCH_DIRS" ]; then
                ARCH_DIRS="$ARCH_DIRS:$dir"
            else
                ARCH_DIRS="$dir"
            fi
        fi
    done < <(resolve_architecture_dirs)
    echo "ARCHITECTURE_DIRS=$ARCH_DIRS"
fi
