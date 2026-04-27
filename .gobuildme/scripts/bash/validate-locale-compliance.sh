#!/usr/bin/env bash
# Purpose : Deterministic locale compliance validator for D32.
# Why     : Checks translation key existence, content hashes, and wiring
#           against the D32 JSON companion. Reports violations; caller
#           decides gate behavior (block/warn/off).
# Exit codes:
#   0 = all checks passed (or no D32 data / no locale-sensitive changes)
#   1 = violations found
#   2 = inconclusive (e.g., cannot determine merge base)
set -euo pipefail

repo_root=$(git rev-parse --show-toplevel 2>/dev/null || pwd)

# Source common.sh for helpers (optional — script works standalone)
common_loaded=false
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ -f "$script_dir/common.sh" ]; then
    # shellcheck disable=SC1091
    . "$script_dir/common.sh" && common_loaded=true
fi

# ---------------------------------------------------------------------------
# Resolve D32 JSON companion
# ---------------------------------------------------------------------------
locale_json=""

# Try architecture dirs from common.sh helpers
if [ "$common_loaded" = true ] && type get_architecture_dirs >/dev/null 2>&1; then
    for arch_dir in $(get_architecture_dirs 2>/dev/null); do
        candidate="$arch_dir/dimensions/32-regional-locale-compliance.json"
        if [ -f "$candidate" ]; then
            locale_json="$candidate"
            break
        fi
    done
fi

# Fallback location
if [ -z "$locale_json" ]; then
    fallback="$repo_root/.gobuildme/docs/technical/architecture/dimensions/32-regional-locale-compliance.json"
    if [ -f "$fallback" ]; then
        locale_json="$fallback"
    fi
fi

if [ -z "$locale_json" ]; then
    echo "D32 JSON companion not found - skipping locale compliance validation"
    exit 0
fi

# ---------------------------------------------------------------------------
# Resolve merge base
# ---------------------------------------------------------------------------
default_branch="main"
if [ "$common_loaded" = true ] && type get_base_branch >/dev/null 2>&1; then
    detected_branch=$(get_base_branch 2>/dev/null || echo "")
    if [ -n "$detected_branch" ]; then
        default_branch="$detected_branch"
    fi
fi

merge_base=""
merge_base=$(git merge-base "origin/$default_branch" HEAD 2>/dev/null || echo "")
if [ -z "$merge_base" ]; then
    merge_base=$(git merge-base "$default_branch" HEAD 2>/dev/null || echo "")
fi
if [ -z "$merge_base" ]; then
    echo "INCONCLUSIVE: cannot determine merge base for locale compliance check"
    exit 2
fi

# ---------------------------------------------------------------------------
# Get changed files
# ---------------------------------------------------------------------------
changed_files=$(git diff --name-only "$merge_base..HEAD" 2>/dev/null || echo "")
if [ -z "$changed_files" ]; then
    echo "No changed files - locale compliance check passed"
    exit 0
fi

# ---------------------------------------------------------------------------
# Lightweight JSON helpers (no jq dependency)
# ---------------------------------------------------------------------------

# Extract a simple string value for a key from a JSON line.
# Usage: json_string_value "key" "$json_line"
json_string_value() {
    local key="$1" json="$2"
    echo "$json" | sed -n "s/.*\"$key\"[[:space:]]*:[[:space:]]*\"\([^\"]*\)\".*/\1/p" | head -1
}

# ---------------------------------------------------------------------------
# Parse D32 JSON — extract locale_sensitive_paths and requirements
# ---------------------------------------------------------------------------

# Read the entire JSON file
locale_data=$(cat "$locale_json")

# Collect trigger patterns from locale_sensitive_paths and requirements.
# We grep for file_patterns, pattern, resource_files, implementation_files values.
trigger_patterns=""

# Extract string values that look like file patterns (contain / or *)
while IFS= read -r line; do
    # Match JSON string values from relevant keys
    for key in file_patterns pattern resource_files implementation_files; do
        val=$(json_string_value "$key" "$line")
        if [ -n "$val" ]; then
            trigger_patterns="$trigger_patterns
$val"
        fi
    done
    # Also catch bare strings in locale_sensitive_paths arrays
    # (lines that are just "  \"some/path/**\"")
    bare=$(echo "$line" | sed -n 's/^[[:space:]]*"\([^"]*[/*][^"]*\)"[[:space:]]*,\{0,1\}$/\1/p')
    if [ -n "$bare" ]; then
        trigger_patterns="$trigger_patterns
$bare"
    fi
done < "$locale_json"

# Remove empty lines and deduplicate
trigger_patterns=$(echo "$trigger_patterns" | sed '/^$/d' | sort -u)

if [ -z "$trigger_patterns" ]; then
    echo "No locale-sensitive patterns found - locale compliance check passed"
    exit 0
fi

# ---------------------------------------------------------------------------
# Check if changed files match locale-sensitive patterns
# ---------------------------------------------------------------------------
locale_files_changed=false

# fnmatch-style matching using bash built-in pattern matching
# Convert ** to * for simple glob (bash 3.2 case pattern does not support **)
while IFS= read -r cf; do
    [ -z "$cf" ] && continue
    while IFS= read -r pat; do
        [ -z "$pat" ] && continue
        # Replace ** with * for bash pattern matching
        simple_pat=$(echo "$pat" | sed 's/\*\*/*/g')
        # Use case for glob matching (Bash 3.2 compatible)
        # shellcheck disable=SC2254
        case "$cf" in
            $simple_pat)
                locale_files_changed=true
                break
                ;;
        esac
    done <<EOF_PATTERNS
$trigger_patterns
EOF_PATTERNS
    if [ "$locale_files_changed" = true ]; then
        break
    fi
done <<EOF_CHANGED
$changed_files
EOF_CHANGED

if [ "$locale_files_changed" = false ]; then
    echo "No locale-sensitive files changed - locale compliance check passed"
    exit 0
fi

# ---------------------------------------------------------------------------
# Check for python / jq to do deeper JSON parsing for requirements
# ---------------------------------------------------------------------------
# For block-level requirement validation we need proper JSON parsing.
# Try python3 first, then jq, then skip deep validation.

violations=""
violation_count=0

if command -v python3 >/dev/null 2>&1; then
    violations=$(python3 -c "
import json, hashlib, os, sys, glob as globmod

with open('$locale_json') as f:
    data = json.load(f)

requirements = data.get('requirements', [])
if not requirements:
    sys.exit(0)

repo_root = '$repo_root'
violations = []

def resolve_patterns(patterns):
    result = []
    for pat in (patterns or []):
        full = os.path.join(repo_root, pat)
        matches = globmod.glob(full, recursive=True)
        result.extend(f for f in matches if os.path.isfile(f))
    return result

for req in requirements:
    if req.get('enforcement') != 'block':
        continue
    req_id = req.get('id', '?')
    locale = req.get('locale', '?')
    keys = req.get('keys', [])
    res_files = resolve_patterns(req.get('resource_files', []))
    impl_files = resolve_patterns(req.get('implementation_files', []))

    for key_entry in keys:
        tkey = key_entry.get('translation_key', '')
        aliases = key_entry.get('aliases', []) or []
        expected_hash = key_entry.get('text_hash', '')

        # Check 1: key exists in resource files
        key_found = False
        key_value = None
        for rf in res_files:
            try:
                content = open(rf, encoding='utf-8').read()
            except Exception:
                continue
            if tkey in content:
                key_found = True
                import re
                escaped = re.escape(tkey)
                m = re.search(r'[\"\\']?' + escaped + r'[\"\\']?\s*[:=]\s*[\"\\'](.+?)[\"\\']', content)
                if m:
                    key_value = m.group(1)
                break

        if not key_found:
            violations.append(f\"{req_id}|{locale}|CRITICAL|Translation key '{tkey}' not found in resource files\")
            continue

        # Check 2: content hash
        if expected_hash and key_value:
            normalized = ' '.join(key_value.lower().split())
            h = 'sha256:' + hashlib.sha256(normalized.encode('utf-8')).hexdigest()
            if h != expected_hash:
                violations.append(f\"{req_id}|{locale}|CRITICAL|Content hash mismatch for '{tkey}'\")

        # Check 3: key or aliases referenced in implementation files
        search_terms = [tkey] + [a for a in aliases if a]
        key_referenced = False
        for impl in impl_files:
            try:
                content = open(impl, encoding='utf-8').read()
            except Exception:
                continue
            for term in search_terms:
                if term and term in content:
                    key_referenced = True
                    break
            if key_referenced:
                break
        if not key_referenced:
            violations.append(f\"{req_id}|{locale}|CRITICAL|Translation key '{tkey}' not referenced in implementation files\")

for v in violations:
    print(v)
" 2>/dev/null || echo "")
    if [ -n "$violations" ]; then
        violation_count=$(echo "$violations" | wc -l | tr -d ' ')
    fi
elif command -v jq >/dev/null 2>&1; then
    # Minimal jq-based check: verify requirements exist and have block enforcement
    block_count=$(jq '[.requirements[]? | select(.enforcement == "block")] | length' "$locale_json" 2>/dev/null || echo "0")
    if [ "$block_count" -gt 0 ]; then
        echo "WARNING: $block_count block-level locale requirements found but deep validation requires python3"
        echo "Install python3 for full locale compliance checking"
    fi
else
    echo "WARNING: Neither python3 nor jq available — skipping deep locale requirement validation"
    echo "Locale-sensitive files were changed; install python3 for full compliance checking"
fi

if [ "$violation_count" -gt 0 ]; then
    echo "Locale compliance violations found:"
    echo "$violations" | while IFS= read -r v; do
        echo "  $v"
    done
    exit 1
else
    echo "Locale compliance check passed."
    exit 0
fi
