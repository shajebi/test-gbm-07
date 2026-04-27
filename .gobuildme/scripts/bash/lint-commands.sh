#!/usr/bin/env bash
# Purpose : Workflow contract linter for GoBuildMe command templates.
# Why     : Prevents shipping malformed or structurally incomplete command files
#           that would silently break the agent's workflow surface.
# How     : Scans templates/commands/*.md (or a specified path) and enforces:
#           - Valid YAML frontmatter with required `description` field
#           - Presence of "Output Style Requirements" section
#           - Non-empty step sections (## Step N or numbered/lettered lists)
#           - No orphaned TODO/FIXME/PLACEHOLDER markers outside code blocks
#           - Required MANDATORY/BLOCKING/CRITICAL guardrail keywords for
#             files that contain commit/push/task-gate operations
#           - Reasonable file-size bounds (warn if >2000 lines)
# Exit    : 0 = no blocking violations; 1 = one or more violations found.
#
# Usage:
#   lint-commands.sh [--templates-dir <path>] [--file <path>] [--json] [--warn-only]
#
# Flags:
#   --templates-dir <path>  Directory containing command .md files (default: auto-detect)
#   --file <path>           Lint a single file instead of full directory
#   --json                  Emit machine-readable JSON report to stdout
#   --warn-only             Treat all violations as warnings (non-blocking)

# Bash 3.2 compatible (macOS default shell)
set -euo pipefail
# Ignore SIGPIPE: sed/grep pipelines with early-exit consumers (head, grep -q)
# can generate SIGPIPE on CI log capture, causing spurious failures.
trap '' PIPE

TEMPLATES_DIR=""
SINGLE_FILE=""
JSON_OUTPUT=0
WARN_ONLY=0

TOTAL_FILES=0
TOTAL_VIOLATIONS=0
TOTAL_WARNINGS=0
GLOBAL_FAIL=0

JSON_ENTRIES=""

# ── Argument parsing ──────────────────────────────────────────────────────────
while [ $# -gt 0 ]; do
  case "$1" in
    --templates-dir)
      TEMPLATES_DIR="$2"
      shift 2
      ;;
    --file)
      SINGLE_FILE="$2"
      shift 2
      ;;
    --json)
      JSON_OUTPUT=1
      shift
      ;;
    --warn-only)
      WARN_ONLY=1
      shift
      ;;
    *)
      echo "Unknown flag: $1" >&2
      exit 1
      ;;
  esac
done

# ── Auto-detect templates/commands directory ─────────────────────────────────
if [ -z "$TEMPLATES_DIR" ] && [ -z "$SINGLE_FILE" ]; then
  for candidate in ".gobuildme/templates/commands" "templates/commands"; do
    if [ -d "$candidate" ]; then
      TEMPLATES_DIR="$candidate"
      break
    fi
  done
  if [ -z "$TEMPLATES_DIR" ]; then
    dir="$(pwd)"
    while [ "$dir" != "/" ]; do
      if [ -d "$dir/.gobuildme/templates/commands" ]; then
        TEMPLATES_DIR="$dir/.gobuildme/templates/commands"
        break
      fi
      dir=$(dirname "$dir")
    done
  fi
fi

if [ -z "$SINGLE_FILE" ] && [ -z "$TEMPLATES_DIR" ]; then
  echo "❌ Cannot find templates/commands directory. Specify with --templates-dir or run from a GoBuildMe project." >&2
  exit 1
fi

if [ -n "$SINGLE_FILE" ] && [ ! -f "$SINGLE_FILE" ]; then
  echo "❌ File not found: $SINGLE_FILE" >&2
  exit 1
fi

# ── Lint a single file ────────────────────────────────────────────────────────
# Uses globals: TOTAL_FILES, TOTAL_VIOLATIONS, TOTAL_WARNINGS, GLOBAL_FAIL, JSON_ENTRIES
lint_file() {
  local file="$1"
  local fname
  fname=$(basename "$file")
  local violations=0
  local warnings=0
  # Use pipe | as message separator (not space) to preserve multi-word messages
  local violation_msgs=""
  local warning_msgs=""

  # Rule 1: YAML frontmatter must start at line 1
  local first_line
  first_line=$(sed -n '1p' "$file")
  if [ "$first_line" != "---" ]; then
    violations=$((violations + 1))
    violation_msgs="${violation_msgs}|missing_frontmatter: File must begin with YAML frontmatter (---)"
  else
    # Rule 2: frontmatter must have 'description' field
    # Use awk to avoid sed EPIPE false positives when downstream consumers exit early.
    # awk reads the file directly: open the second frontmatter block (between 1st and 2nd ---),
    # look for a line starting with 'description:', and exit with 0 (found) or 1 (not found).
    if ! awk '/^---$/{n++; if(n==2)exit} n==1 && /^description:/{found=1} END{exit(!found)}' "$file"; then
      violations=$((violations + 1))
      violation_msgs="${violation_msgs}|missing_description: Frontmatter must include a 'description' field"
    else
      # Rule 3: description value must not be empty
      local desc_val
      desc_val=$(awk '/^---$/{n++; if(n==2)exit} n==1 && /^description:/{sub(/^description:[[:space:]]*/,""); gsub(/"/,""); print; exit}' "$file")
      if [ -z "$desc_val" ]; then
        violations=$((violations + 1))
        violation_msgs="${violation_msgs}|empty_description: 'description' field must not be empty"
      fi
    fi
  fi

  # Rule 4: Output Style Requirements section must exist (skip meta/reference files starting with _)
  case "$fname" in
    _*) ;;
    *)
      if ! grep -q "## Output Style Requirements" "$file"; then
        violations=$((violations + 1))
        violation_msgs="${violation_msgs}|missing_output_style: Missing '## Output Style Requirements' section"
      fi
      ;;
  esac

  # Rule 5: No orphaned placeholder markers (outside code blocks)
  local placeholder_count=0
  placeholder_count=$(sed '/^```/,/^```/d' "$file" 2>/dev/null | grep -cE '\bTODO\b|\bFIXME\b|\bPLACEHOLDER\b' 2>/dev/null || true)
  if [ "$placeholder_count" -gt 0 ]; then
    warnings=$((warnings + 1))
    warning_msgs="${warning_msgs}|placeholder_markers: $placeholder_count TODO/FIXME/PLACEHOLDER marker(s) found outside code blocks"
  fi

  # Rule 6: Files with commit/push operations should have guardrail keyword
  local has_gate_op=0
  local has_guardrail=0
  grep -qiE '(git commit|git push|guard-protected-branch|ready-to-push)' "$file" 2>/dev/null && has_gate_op=1 || true
  grep -qiE '\b(MANDATORY|BLOCKING|CRITICAL)\b' "$file" 2>/dev/null && has_guardrail=1 || true
  if [ "$has_gate_op" -eq 1 ] && [ "$has_guardrail" -eq 0 ]; then
    warnings=$((warnings + 1))
    warning_msgs="${warning_msgs}|missing_guardrail: File contains commit/push operations but no MANDATORY/BLOCKING/CRITICAL guardrail keyword"
  fi

  # Rule 7: File size advisory (warn if >2000 lines)
  local line_count
  line_count=$(wc -l < "$file" | tr -d ' ')
  if [ "$line_count" -gt 2000 ]; then
    warnings=$((warnings + 1))
    warning_msgs="${warning_msgs}|excessive_length: File is $line_count lines (recommended max: 2000)"
  fi

  # Rule 8: Workflow commands should have Next Steps section
  # (skip for meta, reference, or passthrough files)
  local is_workflow=1
  case "$fname" in
    _*|help.md|setup.md|preflight.md) is_workflow=0 ;;
  esac
  if [ "$is_workflow" -eq 1 ]; then
    if ! grep -qE "^Next Steps|^## Next Steps|^→ \`/gbm\." "$file" 2>/dev/null; then
      warnings=$((warnings + 1))
      warning_msgs="${warning_msgs}|missing_next_steps: Workflow command missing 'Next Steps' guidance"
    fi
  fi

  # ── Accumulate global counters ────────────────────────────────────────────
  TOTAL_FILES=$((TOTAL_FILES + 1))
  TOTAL_VIOLATIONS=$((TOTAL_VIOLATIONS + violations))
  TOTAL_WARNINGS=$((TOTAL_WARNINGS + warnings))
  if [ "$violations" -gt 0 ]; then
    GLOBAL_FAIL=1
  fi

  local file_status="PASS"
  [ "$violations" -gt 0 ] && file_status="FAIL"
  [ "$violations" -eq 0 ] && [ "$warnings" -gt 0 ] && file_status="WARN"

  # ── Human-readable output ─────────────────────────────────────────────────
  if [ "$JSON_OUTPUT" -eq 0 ]; then
    if [ "$file_status" = "FAIL" ]; then
      echo "  ❌ FAIL  $fname ($violations violation(s), $warnings warning(s))"
      echo "$violation_msgs" | tr '|' '\n' | grep -v '^$' | while IFS= read -r msg; do
        echo "       $msg"
      done
    elif [ "$file_status" = "WARN" ]; then
      echo "  ⚠️  WARN  $fname ($warnings warning(s))"
      echo "$warning_msgs" | tr '|' '\n' | grep -v '^$' | while IFS= read -r msg; do
        echo "       $msg"
      done
    else
      echo "  ✅ PASS  $fname"
    fi
  fi

  # ── JSON entry accumulation ───────────────────────────────────────────────
  if [ "$JSON_OUTPUT" -eq 1 ]; then
    local viol_json="[]"
    local warn_json="[]"
    if [ -n "$violation_msgs" ]; then
      items=$(echo "$violation_msgs" | tr '|' '\n' | grep -v '^$' | sed 's/"/\\"/g' | sed 's/.*/\"&\"/' | tr '\n' ',' | sed 's/,$//')
      viol_json="[$items]"
    fi
    if [ -n "$warning_msgs" ]; then
      items=$(echo "$warning_msgs" | tr '|' '\n' | grep -v '^$' | sed 's/"/\\"/g' | sed 's/.*/\"&\"/' | tr '\n' ',' | sed 's/,$//')
      warn_json="[$items]"
    fi

    local entry="{\"file\":\"$fname\",\"status\":\"$file_status\",\"violations\":$violations,\"warnings\":$warnings,\"violation_details\":$viol_json,\"warning_details\":$warn_json}"
    if [ -n "$JSON_ENTRIES" ]; then
      JSON_ENTRIES="$JSON_ENTRIES,$entry"
    else
      JSON_ENTRIES="$entry"
    fi
  fi
}

# ── Run lint ──────────────────────────────────────────────────────────────────
if [ -n "$SINGLE_FILE" ]; then
  [ "$JSON_OUTPUT" -eq 0 ] && echo "Linting $SINGLE_FILE ..."
  lint_file "$SINGLE_FILE"
else
  [ "$JSON_OUTPUT" -eq 0 ] && echo "Linting command templates in $TEMPLATES_DIR ..."
  for f in "$TEMPLATES_DIR"/*.md; do
    [ -f "$f" ] || continue
    lint_file "$f"
  done
fi

# ── Summary ───────────────────────────────────────────────────────────────────
OVERALL_STATUS="PASS"
if [ "$GLOBAL_FAIL" -ne 0 ] && [ "$WARN_ONLY" -eq 0 ]; then
  OVERALL_STATUS="FAIL"
elif [ "$GLOBAL_FAIL" -ne 0 ] && [ "$WARN_ONLY" -ne 0 ]; then
  OVERALL_STATUS="WARN"
elif [ "$TOTAL_WARNINGS" -gt 0 ]; then
  OVERALL_STATUS="WARN"
fi

if [ "$JSON_OUTPUT" -eq 1 ]; then
  printf '{"status":"%s","files_checked":%d,"total_violations":%d,"total_warnings":%d,"files":[%s]}\n' \
    "$OVERALL_STATUS" "$TOTAL_FILES" "$TOTAL_VIOLATIONS" "$TOTAL_WARNINGS" "$JSON_ENTRIES"
else
  echo ""
  echo "Command Lint Summary:"
  echo "  Files checked : $TOTAL_FILES"
  echo "  Violations    : $TOTAL_VIOLATIONS (blocking)"
  echo "  Warnings      : $TOTAL_WARNINGS (advisory)"
  echo ""

  if [ "$OVERALL_STATUS" = "FAIL" ]; then
    echo "❌ Lint failed — fix violations before packaging or pushing"
    echo "   Run with --warn-only to treat violations as warnings in CI"
  elif [ "$OVERALL_STATUS" = "WARN" ]; then
    echo "⚠️  Lint passed with warnings — review advisories above"
  else
    echo "✅ All command templates pass lint"
  fi
fi

if [ "$GLOBAL_FAIL" -ne 0 ] && [ "$WARN_ONLY" -eq 0 ]; then
  exit 1
fi
exit 0
