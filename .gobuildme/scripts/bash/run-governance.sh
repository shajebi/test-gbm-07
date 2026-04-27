#!/usr/bin/env bash
# Purpose : Thin bridge to the Python governance runner.
# Why     : Shell scripts should delegate gate evaluation to the canonical
#           Python runner instead of reimplementing gate logic in bash.
# How     : Calls `gobuildme governance run` with the appropriate flags
#           and returns its exit code. Falls back gracefully if the CLI
#           is not available.
#
# Usage:
#   scripts/bash/run-governance.sh [--feature SLUG] [--gates GATE1,GATE2] [--workflow-mode MODE] [--json]
#
# Exit codes:
#   0  — all gates passed (or warn-only failures)
#   1  — at least one blocking gate failed
#   2  — governance CLI not available (caller should fall back to shell logic)

set -euo pipefail

# --- Locate the gobuildme CLI ---
_SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$_SCRIPT_DIR/common.sh"

GBM_CLI=()
_PROJECT_ROOT="${_SCRIPT_DIR%/.gobuildme/scripts/bash}"
# Also check if we're running from the repo root
if [ "$_PROJECT_ROOT" = "$_SCRIPT_DIR" ]; then
    _PROJECT_ROOT="$(pwd)"
fi

_GBM_PYTHON="$(resolve_gobuildme_python_cmd || true)"
if [ -n "$_GBM_PYTHON" ]; then
    GBM_CLI=("$_GBM_PYTHON" "-m" "gobuildme_cli")
fi

if [ ${#GBM_CLI[@]} -eq 0 ]; then
    echo "INFO: gobuildme CLI not available — governance bridge cannot run." >&2
    exit 2
fi

# --- Parse arguments ---
FEATURE=""
GATES=""
WORKFLOW_MODE=""
JSON_FLAG=""

while [ $# -gt 0 ]; do
    case "$1" in
        --feature|-f)
            FEATURE="$2"
            shift 2
            ;;
        --gates|-g)
            GATES="$2"
            shift 2
            ;;
        --workflow-mode|-m)
            WORKFLOW_MODE="$2"
            shift 2
            ;;
        --json)
            JSON_FLAG="--json"
            shift
            ;;
        *)
            echo "Unknown argument: $1" >&2
            exit 1
            ;;
    esac
done

# --- Build command ---
CMD=("${GBM_CLI[@]}" "governance" "run")
if [ -n "$FEATURE" ]; then
    CMD+=(--feature "$FEATURE")
fi
if [ -n "$GATES" ]; then
    CMD+=(--gates "$GATES")
fi
if [ -n "$WORKFLOW_MODE" ]; then
    CMD+=(--workflow-mode "$WORKFLOW_MODE")
fi
if [ -n "$JSON_FLAG" ]; then
    CMD+=(--json)
fi

# --- Execute ---
exec "${CMD[@]}"
