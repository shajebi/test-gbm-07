#!/usr/bin/env bash
# Purpose : Claude SessionStart hook adapter for GoBuildMe continuation reload.

set -euo pipefail

SCRIPT_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "$SCRIPT_DIR/gbm-harness.sh" claude-hook --input-file -
