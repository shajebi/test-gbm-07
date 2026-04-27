#!/usr/bin/env bash
# json-update.sh - Generic JSON field update helper
# Purpose: Atomic JSON field updates to eliminate AI agent infinite retry loops
# Usage: json-update.sh <file> --set "field=value" [--set "field2=value2"] [--append "arr=item"] [--append-json 'arr={"key":"value"}'] [--init] [--no-timestamp]
# Exit codes: 0=success, 1=general error, 2=invalid args, 127=no jq/python3

set -euo pipefail

# Globals
FILE=""
SETS=()
APPENDS=()
APPEND_JSONS=()
INIT=false
NO_TIMESTAMP=false

usage() {
    cat <<'EOF'
Usage: json-update.sh <file> [options]

Options:
  --set "field=value"      Set a field value (supports nested: "parent.child=value")
  --append "array=item"    Append item to array field
  --append-json "array={...}" Append a JSON value/object to array field
  --init                   Initialize new file if it doesn't exist
  --no-timestamp           Skip auto-updating updated_at field
  -h, --help               Show this help message

Examples:
  json-update.sh scope.json --set "scope_source=plan"
  json-update.sh matrix.json --set "proof_items[0].passes=true"
  json-update.sh scope.json --append "allowed_files=newfile.py"
  json-update.sh matrix.json --append-json 'proof_items={"id":"AC-1","passes":false}'
  json-update.sh new.json --init --set "feature=test"

Exit codes:
  0   Success
  1   General error (invalid JSON, write failure)
  2   Invalid arguments
  127 No jq or python3 available
EOF
    exit "${1:-0}"
}

error() {
    echo "Error: $1" >&2
    exit "${2:-1}"
}

# Parse arguments
parse_args() {
    [[ $# -eq 0 ]] && usage 2

    FILE="$1"
    shift

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --set)
                [[ $# -lt 2 ]] && error "Missing value for --set" 2
                SETS+=("$2")
                shift 2
                ;;
            --append)
                [[ $# -lt 2 ]] && error "Missing value for --append" 2
                APPENDS+=("$2")
                shift 2
                ;;
            --append-json)
                [[ $# -lt 2 ]] && error "Missing value for --append-json" 2
                APPEND_JSONS+=("$2")
                shift 2
                ;;
            --init)
                INIT=true
                shift
                ;;
            --no-timestamp)
                NO_TIMESTAMP=true
                shift
                ;;
            -h|--help)
                usage 0
                ;;
            *)
                error "Unknown option: $1" 2
                ;;
        esac
    done

    [[ -z "$FILE" ]] && error "File path required" 2
    [[ ${#SETS[@]} -eq 0 && ${#APPENDS[@]} -eq 0 && ${#APPEND_JSONS[@]} -eq 0 ]] && error "At least one --set, --append, or --append-json required" 2
    return 0
}

# Check for jq or python3
check_tools() {
    if command -v jq &>/dev/null; then
        echo "jq"
    elif command -v python3 &>/dev/null; then
        echo "python3"
    else
        error "Requires jq or python3" 127
    fi
}

# Initialize empty JSON file
init_file() {
    if [[ ! -f "$FILE" ]]; then
        if [[ "$INIT" == "true" ]]; then
            echo '{}' > "$FILE"
        else
            error "File not found: $FILE (use --init to create)" 1
        fi
    fi
}

# Validate JSON file
validate_json() {
    local tool="$1"
    if [[ "$tool" == "jq" ]]; then
        jq '.' "$FILE" >/dev/null 2>&1 || error "Invalid JSON in $FILE" 1
    else
        python3 -c "import json; json.load(open('$FILE'))" 2>/dev/null || error "Invalid JSON in $FILE" 1
    fi
}

# Convert field notation to jq path (e.g., "items[0].field" -> ".items[0].field")
json_encode_string() {
    local value="$1"
    printf '%s' "$value" | jq -Rs '.'
}

append_jq_key() {
    local current="$1"
    local key="$2"
    local encoded
    encoded=$(json_encode_string "$key")
    if [[ -n "$current" ]]; then
        printf '%s[%s]\n' "$current" "$encoded"
    else
        printf '.[%s]\n' "$encoded"
    fi
}

append_jq_index() {
    local current="$1"
    local index="$2"
    if [[ -n "$current" ]]; then
        printf '%s[%s]\n' "$current" "$index"
    else
        printf '.[%s]\n' "$index"
    fi
}

convert_to_jq_path() {
    local field="$1"
    local jq_path=""
    local token=""
    local bracket=""
    local char=""
    local quote=""
    local i=0
    local length=${#field}

    while (( i < length )); do
        char="${field:i:1}"
        if [[ -n "$quote" ]]; then
            if [[ "$char" == "\\" && $((i + 1)) -lt length ]]; then
                token+="${field:i+1:1}"
                ((i+=2))
                continue
            fi
            if [[ "$char" == "$quote" ]]; then
                quote=""
                ((i++))
                continue
            fi
            token+="$char"
            ((i++))
            continue
        fi

        case "$char" in
            "\\")
                if (( i + 1 < length )); then
                    token+="${field:i+1:1}"
                    ((i+=2))
                else
                    token+="$char"
                    ((i++))
                fi
                ;;
            ".")
                if [[ -n "$token" ]]; then
                    jq_path=$(append_jq_key "$jq_path" "$token")
                    token=""
                fi
                ((i++))
                ;;
            "[")
                if [[ -n "$token" ]]; then
                    jq_path=$(append_jq_key "$jq_path" "$token")
                    token=""
                fi
                bracket=""
                ((i++))
                while (( i < length )); do
                    char="${field:i:1}"
                    if [[ -n "$quote" ]]; then
                        if [[ "$char" == "\\" && $((i + 1)) -lt length ]]; then
                            bracket+="${field:i+1:1}"
                            ((i+=2))
                            continue
                        fi
                        if [[ "$char" == "$quote" ]]; then
                            quote=""
                            ((i++))
                            continue
                        fi
                        bracket+="$char"
                        ((i++))
                        continue
                    fi
                    case "$char" in
                        "'"|'"')
                            quote="$char"
                            ((i++))
                            ;;
                        "]")
                            break
                            ;;
                        *)
                            bracket+="$char"
                            ((i++))
                            ;;
                    esac
                done
                if [[ "$bracket" =~ ^[0-9]+$ ]]; then
                    jq_path=$(append_jq_index "$jq_path" "$bracket")
                elif [[ -n "$bracket" ]]; then
                    jq_path=$(append_jq_key "$jq_path" "$bracket")
                fi
                ((i++))
                ;;
            *)
                token+="$char"
                ((i++))
                ;;
        esac
    done

    if [[ -n "$token" ]]; then
        jq_path=$(append_jq_key "$jq_path" "$token")
    fi

    printf '%s\n' "${jq_path:-.}"
}

# JSON-encode a value (detect type: boolean, number, or string)
json_encode_value() {
    local value="$1"
    case "$value" in
        null) echo "null" ;;
        true|false) echo "$value" ;;
        ''|*[!0-9.-]*) printf '%s' "$value" | jq -Rs '.' ;;  # String - let jq handle escaping
        *) echo "$value" ;;  # Number
    esac
}

json_parse_value() {
    local value="$1"
    if command -v jq >/dev/null 2>&1; then
        printf '%s' "$value" | jq -c '.'
    else
        VALUE_TO_PARSE="$value" python3 - <<'PY'
import json
import os
print(json.dumps(json.loads(os.environ["VALUE_TO_PARSE"]), separators=(",", ":")))
PY
    fi
}

cleanup_stale_temp_files() {
    local file_path="$1"
    local current_pid="${2:-$$}"
    local candidate=""
    local suffix=""

    for candidate in "${file_path}.tmp."*; do
        [ -e "$candidate" ] || continue
        [ "$candidate" = "${file_path}.tmp.${current_pid}" ] && continue

        suffix="${candidate##*.tmp.}"
        if [[ "$suffix" =~ ^[0-9]+$ ]] && kill -0 "$suffix" 2>/dev/null; then
            continue
        fi

        rm -f "$candidate"
    done
}

# Update using jq
update_with_jq() {
    local tmp_file="${FILE}.tmp.$$"
    trap 'rm -f "${tmp_file:-}"' EXIT
    local jq_expr="."

    cleanup_stale_temp_files "$FILE" "$$"

    # Build jq expression for --set operations
    for set_arg in "${SETS[@]+"${SETS[@]}"}"; do
        [[ -z "$set_arg" ]] && continue
        local field="${set_arg%%=*}"
        local value="${set_arg#*=}"
        local jq_path
        jq_path=$(convert_to_jq_path "$field")
        jq_expr="$jq_expr | $jq_path = $(json_encode_value "$value")"
    done

    # Build jq expression for --append operations
    for append_arg in "${APPENDS[@]+"${APPENDS[@]}"}"; do
        [[ -z "$append_arg" ]] && continue
        local field="${append_arg%%=*}"
        local value="${append_arg#*=}"
        local jq_path
        jq_path=$(convert_to_jq_path "$field")
        local encoded_value
        encoded_value=$(json_encode_value "$value")
        jq_expr="$jq_expr | (if (($jq_path // []) | index($encoded_value)) == null then $jq_path = (($jq_path // []) + [$encoded_value]) else . end)"
    done

    for append_arg in "${APPEND_JSONS[@]+"${APPEND_JSONS[@]}"}"; do
        [[ -z "$append_arg" ]] && continue
        local field="${append_arg%%=*}"
        local value="${append_arg#*=}"
        local jq_path
        jq_path=$(convert_to_jq_path "$field")
        local encoded_value
        encoded_value=$(json_parse_value "$value") || error "Invalid JSON for --append-json: $field" 2
        jq_expr="$jq_expr | (if (($jq_path // []) | index($encoded_value)) == null then $jq_path = (($jq_path // []) + [$encoded_value]) else . end)"
    done

    # Add timestamp update unless --no-timestamp
    if [[ "$NO_TIMESTAMP" == "false" ]]; then
        local timestamp
        timestamp=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
        jq_expr="$jq_expr | .updated_at = \"$timestamp\""
    fi

    # Execute jq and write atomically
    jq "$jq_expr" "$FILE" > "$tmp_file" && mv "$tmp_file" "$FILE"
    cleanup_stale_temp_files "$FILE" "$$"
}

# Update using Python (fallback)
update_with_python() {
    local sets_file="${FILE}.sets.$$"
    local appends_file="${FILE}.appends.$$"
    local append_jsons_file="${FILE}.append_jsons.$$"
    trap 'rm -f "${sets_file:-}" "${appends_file:-}" "${append_jsons_file:-}"' RETURN

    : > "$sets_file"
    : > "$appends_file"
    : > "$append_jsons_file"

    local set_arg=""
    local append_arg=""
    local field=""
    local value=""

    for set_arg in "${SETS[@]+"${SETS[@]}"}"; do
        [[ -z "$set_arg" ]] && continue
        field="${set_arg%%=*}"
        value="${set_arg#*=}"
        printf '%s\0%s\0' "$field" "$value" >> "$sets_file"
    done

    for append_arg in "${APPENDS[@]+"${APPENDS[@]}"}"; do
        [[ -z "$append_arg" ]] && continue
        field="${append_arg%%=*}"
        value="${append_arg#*=}"
        printf '%s\0%s\0' "$field" "$value" >> "$appends_file"
    done

    for append_arg in "${APPEND_JSONS[@]+"${APPEND_JSONS[@]}"}"; do
        [[ -z "$append_arg" ]] && continue
        field="${append_arg%%=*}"
        value="${append_arg#*=}"
        printf '%s\0%s\0' "$field" "$value" >> "$append_jsons_file"
    done

    FILE_PATH="$FILE" NO_TIMESTAMP_FLAG="$NO_TIMESTAMP" SETS_FILE="$sets_file" APPENDS_FILE="$appends_file" APPEND_JSONS_FILE="$append_jsons_file" python3 <<'PYTHON_EOF'
import json
import os
import re
from datetime import datetime, timezone
from pathlib import Path

file_path = os.environ["FILE_PATH"]
no_timestamp = os.environ["NO_TIMESTAMP_FLAG"] == "true"


def load_pairs(path):
    payload = Path(path).read_bytes()
    if not payload:
        return []
    parts = payload.split(b"\0")
    if parts and parts[-1] == b"":
        parts.pop()
    if len(parts) % 2 != 0:
        raise SystemExit(f"Malformed key/value payload in {path}")
    pairs = []
    for idx in range(0, len(parts), 2):
        pairs.append((parts[idx].decode("utf-8"), parts[idx + 1].decode("utf-8")))
    return pairs


sets = load_pairs(os.environ["SETS_FILE"])
appends = load_pairs(os.environ["APPENDS_FILE"])
append_jsons = load_pairs(os.environ["APPEND_JSONS_FILE"])

def parse_field_path(path):
    parts = []
    token = []
    i = 0
    length = len(path)

    def flush_token():
        if token:
            parts.append("".join(token))
            token.clear()

    while i < length:
        char = path[i]
        if char == "\\" and i + 1 < length:
            token.append(path[i + 1])
            i += 2
            continue
        if char == ".":
            flush_token()
            i += 1
            continue
        if char == "[":
            flush_token()
            i += 1
            bracket = []
            quote = ""
            while i < length:
                char = path[i]
                if quote:
                    if char == "\\" and i + 1 < length:
                        bracket.append(path[i + 1])
                        i += 2
                        continue
                    if char == quote:
                        quote = ""
                        i += 1
                        continue
                    bracket.append(char)
                    i += 1
                    continue
                if char in {"'", '"'}:
                    quote = char
                    i += 1
                    continue
                if char == "]":
                    break
                bracket.append(char)
                i += 1
            raw = "".join(bracket)
            parts.append(int(raw) if raw.isdigit() else raw)
            i += 1
            continue
        token.append(char)
        i += 1

    flush_token()
    return parts


def set_nested(obj, path, value):
    """Set a nested value using dot/bracket notation."""
    parts = parse_field_path(path)

    current = obj
    for i, part in enumerate(parts[:-1]):
        if isinstance(current, list) and isinstance(part, int):
            current = current[part]
        else:
            if part not in current:
                next_part = parts[i + 1]
                current[part] = [] if isinstance(next_part, int) else {}
            current = current[part]

    final_key = parts[-1]

    # Type conversion for the value
    if value.lower() == 'null':
        value = None
    elif value.lower() == 'true':
        value = True
    elif value.lower() == 'false':
        value = False
    elif re.match(r'^-?\d+$', value):
        value = int(value)
    elif re.match(r'^-?\d+\.\d+$', value):
        value = float(value)

    if isinstance(current, list) and isinstance(final_key, int):
        current[final_key] = value
    else:
        current[final_key] = value


def append_nested(obj, path, value):
    parts = parse_field_path(path)
    current = obj
    for i, part in enumerate(parts[:-1]):
        next_part = parts[i + 1]
        if isinstance(current, list) and isinstance(part, int):
            while len(current) <= part:
                current.append([] if isinstance(next_part, int) else {})
            current = current[part]
        else:
            if part not in current:
                current[part] = [] if isinstance(next_part, int) else {}
            current = current[part]
    final_key = parts[-1]
    if isinstance(current, list) and isinstance(final_key, int):
        while len(current) <= final_key:
            current.append([])
        if not isinstance(current[final_key], list):
            current[final_key] = [current[final_key]]
        target = current[final_key]
    else:
        if final_key not in current:
            current[final_key] = []
        elif not isinstance(current[final_key], list):
            current[final_key] = [current[final_key]]
        target = current[final_key]
    if value not in target:
        target.append(value)

# Load existing JSON
with open(file_path, 'r') as f:
    data = json.load(f)

# Apply --set operations
for field, value in sets:
    set_nested(data, field, value)

# Apply --append operations
for field, value in appends:
    if value.lower() == 'null':
        value = None
    elif value.lower() == 'true':
        value = True
    elif value.lower() == 'false':
        value = False
    elif re.match(r'^-?\d+$', value):
        value = int(value)
    elif re.match(r'^-?\d+\.\d+$', value):
        value = float(value)

    append_nested(data, field, value)

for field, value in append_jsons:
    try:
        parsed_value = json.loads(value)
    except json.JSONDecodeError as exc:
        raise SystemExit(f"Invalid JSON for --append-json {field}: {exc}") from exc
    append_nested(data, field, parsed_value)

# Update timestamp unless --no-timestamp
if not no_timestamp:
    data['updated_at'] = datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')

# Write back atomically
with open(file_path, 'w') as f:
    json.dump(data, f, indent=2)
    f.write('\n')
PYTHON_EOF

    rm -f "$sets_file" "$appends_file" "$append_jsons_file"
}

# Main execution
main() {
    parse_args "$@"
    local tool
    tool=$(check_tools)
    init_file
    validate_json "$tool"

    if [[ "$tool" == "jq" ]]; then
        update_with_jq
    else
        update_with_python
    fi
}

main "$@"
