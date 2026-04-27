#!/usr/bin/env bash
# Purpose : Emit a deterministic per-feature locked-decisions validation result for /gbm.verify.
# Why     : Verify should consume a machine-readable locked-decision compliance signal instead
#           of relying on prose-only review findings.
# How     : Invokes the shared Python validator and forwards all arguments.
set -euo pipefail

SCRIPT_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PY_SCRIPT="$SCRIPT_DIR/../validate-locked-decisions.py"

is_compatible_python() {
    local candidate="$1"
    command -v "$candidate" >/dev/null 2>&1 || return 1
    "$candidate" -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 11) else 1)' >/dev/null 2>&1
}

for candidate in "${PYTHON_CMD:-}" python3.11 python3 python; do
    if [[ -n "$candidate" ]] && is_compatible_python "$candidate"; then
        exec "$candidate" "$PY_SCRIPT" "$@"
    fi
done

echo "ERROR: validate-locked-decisions requires Python 3.11+." >&2
exit 1
