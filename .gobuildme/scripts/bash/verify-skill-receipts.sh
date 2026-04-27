#!/usr/bin/env bash
# Purpose : Verify required and recommended skill receipts for a command.
# Why     : Prevents commands from silently skipping required discovery/quality skills.
# How     : Invokes the shared Python receipt helper in verify mode.
set -euo pipefail

SCRIPT_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PY_SCRIPT="$SCRIPT_DIR/../skill-receipts.py"

is_compatible_python() {
    local candidate="$1"
    command -v "$candidate" >/dev/null 2>&1 || return 1
    "$candidate" -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 11) else 1)' >/dev/null 2>&1
}

for candidate in "${PYTHON_CMD:-}" python3.11 python3 python; do
    if [[ -n "$candidate" ]] && is_compatible_python "$candidate"; then
        exec "$candidate" "$PY_SCRIPT" verify "$@"
    fi
done

echo "ERROR: verify-skill-receipts requires Python 3.11+." >&2
exit 1
