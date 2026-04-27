#!/usr/bin/env bash
# Purpose : Claude Stop/SubagentStop/TeammateIdle hook adapter for GoBuildMe continuation checks.

set -euo pipefail

SCRIPT_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "$SCRIPT_DIR/gbm-harness.sh" claude-hook --input-file -
