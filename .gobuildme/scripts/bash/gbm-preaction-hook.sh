#!/usr/bin/env bash
# Purpose : Claude PreToolUse hook adapter for GoBuildMe action guards.
# Why     : Keeps shell logic thin and delegates deterministic decisions to the
#           shared Python policy engine via the harness CLI.

set -euo pipefail

SCRIPT_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "$SCRIPT_DIR/gbm-harness.sh" claude-hook --input-file -
