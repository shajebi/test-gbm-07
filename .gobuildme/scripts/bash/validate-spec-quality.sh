#!/usr/bin/env bash
# Purpose : Prepare workspace/feature context for /gbm.validate.
# Why     : Keeps /gbm.validate runtime decoupled from /gbm.plan setup script wiring.
# How     : Reuses setup-plan path resolution and emits the same JSON contract for
#           validate consumers.

set -euo pipefail

SCRIPT_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "$SCRIPT_DIR/setup-plan.sh" "$@"

