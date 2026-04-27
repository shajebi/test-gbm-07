#!/usr/bin/env bash
# Purpose : Run the shared relevant-context helper with a Python 3.11+ interpreter.
# Why     : Target repos may have multiple Python binaries; command templates must stay deterministic.
# How     : Selects a compatible Python and forwards all args to scripts/relevant-context.py.
set -euo pipefail

SCRIPT_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PY_SCRIPT="$SCRIPT_DIR/../relevant-context.py"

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

echo "ERROR: relevant-context helper requires Python 3.11+." >&2
exit 1
