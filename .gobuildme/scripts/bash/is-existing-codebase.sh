#!/usr/bin/env bash
# is-existing-codebase.sh
# Detects if the current directory has an existing codebase (non-empty project with code files)
# Returns: exit 0 if existing codebase found, exit 1 if new/empty project

set -euo pipefail

SCRIPT_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "$SCRIPT_DIR/common.sh"

has_codebase=false
if repo_has_architecture_relevant_artifacts "."; then
    has_codebase=true
fi

if [ "$has_codebase" = true ]; then
    # Existing codebase detected
    exit 0
else
    # New/empty project (no code files found)
    exit 1
fi
