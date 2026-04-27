#!/usr/bin/env bash
# Purpose: Emit a deterministic per-feature scope-validation result for /gbm.verify
# Why:     Verify should consume a narrow current-feature scope signal, not the broader
#          advisory report from validate-slice-consistency.sh.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

OUTPUT_FORMAT="text"
QUIET=false
FEATURE_NAME=""
FEATURE_DIR=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --feature)
            FEATURE_NAME="${2:-}"
            shift 2
            ;;
        --feature-dir)
            FEATURE_DIR="${2:-}"
            shift 2
            ;;
        --json)
            OUTPUT_FORMAT="json"
            QUIET=true
            shift
            ;;
        --quiet)
            QUIET=true
            shift
            ;;
        -h|--help)
            cat <<'EOF'
Usage: validate-scope-contract.sh [OPTIONS]

Options:
  --feature NAME       Feature slug or branch name
  --feature-dir PATH   Explicit feature directory
  --json               Emit JSON result (implies --quiet)
  --quiet              Suppress informational text
  -h, --help           Show this help
EOF
            exit 0
            ;;
        *)
            echo "Unknown option: $1" >&2
            exit 1
            ;;
    esac
done

log() {
    [[ "$QUIET" == "true" ]] || echo "$@"
}

derive_feature_name_from_dir() {
    local dir_path="$1"
    python3 - "$dir_path" <<'PY'
import pathlib
import sys

path = pathlib.Path(sys.argv[1]).resolve()
parts = list(path.parts)
try:
    idx = parts.index("specs")
except ValueError:
    print(path.name)
    raise SystemExit(0)

tail = parts[idx + 1 :]
if len(tail) >= 3 and tail[0] == "epics":
    print(f"{tail[1]}--{tail[2]}")
else:
    print(path.name)
PY
}

json_get() {
    local file="$1"
    local key="$2"
    python3 - "$file" "$key" <<'PY'
import json
import sys

path = sys.argv[1]
key = sys.argv[2]
with open(path, encoding="utf-8") as handle:
    payload = json.load(handle)

value = payload
for part in key.split("."):
    if isinstance(value, dict):
        value = value.get(part)
    else:
        value = None
        break

if isinstance(value, bool):
    print("true" if value else "false")
elif value is None:
    print("")
else:
    print(value)
PY
}

json_array() {
    local file="$1"
    local key="$2"
    python3 - "$file" "$key" <<'PY'
import json
import sys

path = sys.argv[1]
key = sys.argv[2]
with open(path, encoding="utf-8") as handle:
    payload = json.load(handle)

value = payload
for part in key.split("."):
    if isinstance(value, dict):
        value = value.get(part)
    else:
        value = None
        break

if not isinstance(value, list):
    raise SystemExit(0)

for item in value:
    print(item)
PY
}

if [[ -n "$FEATURE_DIR" ]]; then
    FEATURE_DIR="$(cd "$FEATURE_DIR" && pwd)"
    FEATURE_NAME="$(derive_feature_name_from_dir "$FEATURE_DIR")"
elif [[ -n "$FEATURE_NAME" ]]; then
    FEATURE_DIR="$(get_feature_dir "$FEATURE_NAME")"
else
    FEATURE_NAME="$(get_current_branch)"
    FEATURE_DIR="$(get_feature_dir "$FEATURE_NAME")"
fi

if [[ -z "$FEATURE_DIR" ]] || [[ ! -d "$FEATURE_DIR" ]]; then
    echo "ERROR: Cannot resolve feature directory" >&2
    exit 1
fi

TMP_JSON="$(mktemp)"
trap 'rm -f "$TMP_JSON"' EXIT

"$SCRIPT_DIR/validate-slice-consistency.sh" --feature "$FEATURE_NAME" --json > "$TMP_JSON"

scope_status="$(json_get "$TMP_JSON" "scope_check.status")"
scope_precision="$(json_get "$TMP_JSON" "scope_check.precision")"
files_checked="$(json_get "$TMP_JSON" "scope_check.files_checked")"
# Canonical current payload keeps scope precision at the top level.
if [[ -z "$scope_precision" ]]; then
    scope_precision="$(json_get "$TMP_JSON" "scope_precision")"
fi
# Backward compatibility for older slice-consistency payloads that still used
# the pre-rename `scope.*` envelope.
if [[ -z "$scope_status" ]]; then
    scope_status="$(json_get "$TMP_JSON" "scope.status")"
fi
if [[ -z "$scope_precision" ]]; then
    scope_precision="$(json_get "$TMP_JSON" "scope.precision")"
fi
if [[ -z "$files_checked" ]]; then
    files_checked="$(json_get "$TMP_JSON" "scope.files_checked")"
fi
declared_scope_precision="$(python3 - "$FEATURE_DIR/scope.json" <<'PY'
import json
import pathlib
import sys

path = pathlib.Path(sys.argv[1])
if not path.is_file():
    print("")
    raise SystemExit(0)

try:
    payload = json.loads(path.read_text(encoding="utf-8"))
except Exception:
    print("")
    raise SystemExit(0)

value = payload.get("scope_precision", "")
print(value if isinstance(value, str) else "")
PY
)"

status="not_applicable"
case "$scope_status" in
    pass) status="passed" ;;
    fail) status="failed" ;;
    skip|"") status="not_applicable" ;;
esac

if [[ "${declared_scope_precision:-}" == "refined" ]]; then
    scope_precision="refined"
    if [[ "$status" == "not_applicable" ]]; then
        status="failed"
    fi
    if ! [[ "${files_checked:-0}" =~ ^[0-9]+$ ]] || [[ "${files_checked:-0}" -le 0 ]]; then
        status="failed"
        files_checked=0
    fi
fi

if [[ "$OUTPUT_FORMAT" == "json" ]]; then
    python3 - "$FEATURE_NAME" "$status" "$scope_precision" "$files_checked" "$TMP_JSON" <<'PY'
import json
import sys

feature = sys.argv[1]
status = sys.argv[2]
scope_precision = sys.argv[3] or "unknown"
try:
    files_checked = int(sys.argv[4] or "0")
except ValueError:
    files_checked = 0

with open(sys.argv[5], encoding="utf-8") as handle:
    payload = json.load(handle)

scope_payload = payload.get("scope_check") if isinstance(payload, dict) else None
if not isinstance(scope_payload, dict):
    scope_payload = payload.get("scope", {}) if isinstance(payload, dict) else {}
violations = scope_payload.get("violations", []) if isinstance(scope_payload, dict) else []
result = {
    "feature": feature,
    "status": status,
    "scope_precision": scope_precision,
    "files_checked": files_checked,
    "violations": violations,
}
print(json.dumps(result))
PY
else
    log "Scope contract: $status"
    log "Files checked: ${files_checked:-0}"
fi

if [[ "$status" == "failed" ]]; then
    exit 1
fi
