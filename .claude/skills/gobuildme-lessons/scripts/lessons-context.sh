#!/usr/bin/env bash
# Purpose : Wrapper script for lessons context collection as a standalone skill.
# Why     : Provides lessons context JSON for the gobuildme-lessons skill.
# How     : Sources the canonical lessons-context.sh from the project's scripts
#           directory if available, falling back to a minimal standalone
#           implementation when project scripts are not present.
#
# IMPORTANT: This script is a WRAPPER that references the canonical implementation
# in scripts/bash/lessons-context.sh. The canonical script contains the full
# parsing logic, path resolution, and JSON output. This wrapper exists so the
# skill can be invoked independently while keeping a single source of truth
# for the lessons context collection logic.
#
# Bash 3.2 compatible (no associative arrays, no declare -g, no readarray).
#
# Usage:
#   lessons-context.sh          # Returns JSON with lessons context

set -euo pipefail

SKILL_SCRIPT_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILL_ROOT="$(CDPATH="" cd "$SKILL_SCRIPT_DIR/.." && pwd)"
REPO_ROOT="$(CDPATH="" cd "$SKILL_ROOT/../.." && pwd)"

# --- Strategy 1: Use canonical project script if available ---
# The canonical implementation lives at scripts/bash/lessons-context.sh
# relative to the repository root. It sources common.sh for path resolution
# helpers (get_gobuildme_root, get_workspace_root, get_architecture_dirs, etc.)
# and handles the full parsing of lessons-learned.md.

CANONICAL_SCRIPT="$REPO_ROOT/scripts/bash/lessons-context.sh"

if [ -f "$CANONICAL_SCRIPT" ]; then
    exec bash "$CANONICAL_SCRIPT"
fi

# --- Strategy 2: Check installed project scripts (.gobuildme/scripts/bash/) ---
# When running inside a target project that has GoBuildMe installed, the
# scripts are at .gobuildme/scripts/bash/ relative to the project root.

# Walk up from current directory to find .gobuildme/
find_gobuildme_root() {
    local dir
    dir="$(pwd)"
    while [ "$dir" != "/" ]; do
        if [ -d "$dir/.gobuildme" ]; then
            printf '%s' "$dir"
            return 0
        fi
        dir="$(dirname "$dir")"
    done
    return 1
}

GBM_PROJECT_ROOT=""
GBM_PROJECT_ROOT=$(find_gobuildme_root 2>/dev/null || true)

if [ -n "$GBM_PROJECT_ROOT" ]; then
    INSTALLED_SCRIPT="$GBM_PROJECT_ROOT/.gobuildme/scripts/bash/lessons-context.sh"
    if [ -f "$INSTALLED_SCRIPT" ]; then
        exec bash "$INSTALLED_SCRIPT"
    fi
fi

# --- Strategy 3: Minimal standalone fallback ---
# When neither the canonical nor installed scripts are available, provide a
# minimal JSON output with empty/default values. This allows the skill to
# degrade gracefully rather than fail entirely.
#
# This fallback intentionally does NOT duplicate the full parsing logic from
# the canonical script. If full functionality is needed, install GoBuildMe
# in the project first.

# Determine basic context
BRANCH=""
if command -v git >/dev/null 2>&1; then
    BRANCH=$(git rev-parse --abbrev-ref HEAD 2>/dev/null || true)
fi

# Derive feature_slug from branch
FEATURE_SLUG=""
case "$BRANCH" in
    main|master|develop|dev|staging|production|prod|release/*)
        FEATURE_SLUG=""
        ;;
    *)
        if printf '%s' "$BRANCH" | grep -q -- '--'; then
            EPIC=$(printf '%s' "$BRANCH" | sed 's/--.*//')
            SLICE=$(printf '%s' "$BRANCH" | sed 's/.*--//')
            FEATURE_SLUG="${EPIC}/${SLICE}"
        else
            FEATURE_SLUG="$BRANCH"
        fi
        ;;
esac

# JSON-escape a string value using python3
json_escape() {
    python3 -c 'import json,sys; print(json.dumps(sys.argv[1]))' "$1"
}

WORKSPACE_ROOT=$(pwd)
ESCAPED_WORKSPACE_ROOT=$(json_escape "$WORKSPACE_ROOT")
ESCAPED_BRANCH=$(json_escape "${BRANCH:-}")
ESCAPED_FEATURE_SLUG=$(json_escape "$FEATURE_SLUG")

printf '{
  "gbm_root":%s,
  "workspace_root":%s,
  "branch":%s,
  "feature_slug":%s,
  "lessons_file":"",
  "lessons_target_path":"",
  "template_path":"",
  "grounding_context_path":"",
  "grounding_context_template_path":"",
  "architecture_dirs":[],
  "entries":[],
  "active_header":"",
  "counts":{"total":0,"promoted":0,"pending_promotion":0},
  "needs_archival":false,
  "SKILLS_MANIFEST_PATH":"",
  "_fallback":true,
  "_fallback_reason":"Canonical scripts not found. Install GoBuildMe for full functionality."
}\n' \
  "$ESCAPED_WORKSPACE_ROOT" \
  "$ESCAPED_WORKSPACE_ROOT" \
  "$ESCAPED_BRANCH" \
  "$ESCAPED_FEATURE_SLUG"
