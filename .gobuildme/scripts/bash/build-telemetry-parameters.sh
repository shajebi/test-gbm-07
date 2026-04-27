#!/usr/bin/env bash
# Purpose: Safely serialize command arguments for telemetry --parameters JSON.
# Why: Command packs pass raw user arguments that may be empty or contain quotes/newlines.
# How: Prefer the GoBuildMe runtime when available and fall back to system Python.

set -euo pipefail

SCRIPT_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(CDPATH="" cd "$SCRIPT_DIR/.." && pwd)"

if [[ -f "$SCRIPT_DIR/common.sh" ]]; then
  # shellcheck source=scripts/bash/common.sh
  source "$SCRIPT_DIR/common.sh"
  if [[ -n "$(resolve_gobuildme_python_cmd || true)" ]]; then
    invoke_gobuildme_python "$ROOT_DIR/build-telemetry-parameters.py" "${1-}"
    exit 0
  fi
fi

PYTHON_CMD=""
if command -v python3 >/dev/null 2>&1; then
  PYTHON_CMD="python3"
elif command -v python >/dev/null 2>&1; then
  PYTHON_CMD="python"
else
  echo "Python interpreter not found for telemetry parameter serialization" >&2
  exit 1
fi

PYTHONPATH_ENTRY="$ROOT_DIR/../src"
if [[ -d "$PYTHONPATH_ENTRY" ]]; then
  if [[ -n "${PYTHONPATH:-}" ]]; then
    PYTHONPATH="$PYTHONPATH_ENTRY:$PYTHONPATH" "$PYTHON_CMD" "$ROOT_DIR/build-telemetry-parameters.py" "${1-}"
  else
    PYTHONPATH="$PYTHONPATH_ENTRY" "$PYTHON_CMD" "$ROOT_DIR/build-telemetry-parameters.py" "${1-}"
  fi
else
  "$PYTHON_CMD" "$ROOT_DIR/build-telemetry-parameters.py" "${1-}"
fi
