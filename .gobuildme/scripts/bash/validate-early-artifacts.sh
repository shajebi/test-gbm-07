#!/usr/bin/env bash
# Purpose : Deterministic structural validation of early-phase SDD artifacts.
# Why     : Late-phase gates (ready-to-push.sh) exist, but early phases (request,
#           specify, plan, tasks, analyze) rely on behavioral enforcement only. This script
#           fills that gap with regex + section parsing — no LLM calls.
# How     : Accepts --phase and --feature-dir, loads plan_quality_gate from
#           manifest via common.sh, then runs phase-specific validators that emit
#           ERROR/WARNING/INFO lines and exit 0/1/2.
set -euo pipefail

# ---------------------------------------------------------------------------
# Source common helpers
# ---------------------------------------------------------------------------
SCRIPT_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh" 2>/dev/null || true

# ---------------------------------------------------------------------------
# Argument parsing (bash 3.2 compatible — no associative arrays)
# ---------------------------------------------------------------------------
PHASE=""
FEATURE_DIR=""

for arg in "$@"; do
    case "$arg" in
        --phase)     _NEXT="phase" ;;
        --phase=*)   PHASE="${arg#--phase=}" ;;
        --feature-dir)  _NEXT="feature-dir" ;;
        --feature-dir=*) FEATURE_DIR="${arg#--feature-dir=}" ;;
        --help|-h)
            cat <<'EOF'
Usage: validate-early-artifacts.sh --phase <request|specify|plan|tasks|analyze> --feature-dir <path>

Deterministic structural validation of early-phase SDD artifacts.

OPTIONS:
  --phase <phase>       Phase to validate: request, specify, plan, tasks, analyze
  --feature-dir <path>  Path to the feature directory containing artifacts

GATE CONTROL:
  Reads plan_quality_gate from config.yaml workflow_enforcement section, with legacy manifest fallback.
    off   — skip all checks
    warn  — emit warnings (exit 2 if any)
    block — emit errors (exit 1 if any)

EXIT CODES:
  0  All checks passed
  1  Block-level failures found
  2  Warnings only (no block-level failures)
EOF
            exit 0
            ;;
        *)
            if [ "${_NEXT:-}" = "phase" ]; then
                PHASE="$arg"
                _NEXT=""
            elif [ "${_NEXT:-}" = "feature-dir" ]; then
                FEATURE_DIR="$arg"
                _NEXT=""
            else
                echo "ERROR: Unknown option '$arg'. Use --help for usage." >&2
                exit 1
            fi
            ;;
    esac
done

# ---------------------------------------------------------------------------
# Validate required arguments
# ---------------------------------------------------------------------------
if [ -z "$PHASE" ]; then
    echo "ERROR: --phase is required (request|specify|plan|tasks|analyze)" >&2
    exit 1
fi

case "$PHASE" in
    request|specify|plan|tasks|analyze) ;;
    *)
        echo "ERROR: Invalid phase '$PHASE'. Must be request, specify, plan, tasks, or analyze." >&2
        exit 1
        ;;
esac

if [ -z "$FEATURE_DIR" ]; then
    echo "ERROR: --feature-dir is required." >&2
    exit 1
fi

if [ ! -d "$FEATURE_DIR" ]; then
    echo "ERROR: Feature directory not found: $FEATURE_DIR" >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# Read gate mode from config.yaml (off / warn / block), falling back to legacy manifest config.
# ---------------------------------------------------------------------------
GATE_MODE="warn"
if type read_workflow_enforcement_value >/dev/null 2>&1; then
    GATE_MODE=$(read_workflow_enforcement_value "plan_quality_gate" "warn")
fi

if [ "$GATE_MODE" = "off" ]; then
    echo "INFO: plan_quality_gate is off — skipping early-artifact validation."
    exit 0
fi

# ---------------------------------------------------------------------------
# Counters and output helpers
# ---------------------------------------------------------------------------
ERROR_COUNT=0
WARNING_COUNT=0

emit() {
    local severity="$1"
    shift
    local message="$*"
    if [ "$GATE_MODE" = "block" ]; then
        if [ "$severity" = "WARNING" ]; then
            severity="ERROR"
        fi
    fi
    echo "${severity}: ${message}"
    case "$severity" in
        ERROR)   ERROR_COUNT=$((ERROR_COUNT + 1)) ;;
        WARNING) WARNING_COUNT=$((WARNING_COUNT + 1)) ;;
    esac
}

# ---------------------------------------------------------------------------
# Shared: Placeholder detector
# Grep for TBD, TODO, [PLACEHOLDER], FIXME in the given file.
# ---------------------------------------------------------------------------
check_placeholders() {
    local filepath="$1"
    local basename
    basename=$(basename "$filepath")

    if [ ! -f "$filepath" ]; then
        emit "WARNING" "$basename not found at $filepath"
        return
    fi

    local count=0
    # Count lines containing placeholder tokens (case-insensitive for FIXME/TODO)
    count=$(grep -ciE '\bTBD\b|\bTODO\b|\[PLACEHOLDER\]|\bFIXME\b' "$filepath" 2>/dev/null) || true
    count=$(echo "$count" | head -1 | tr -d ' ')
    case "$count" in
        ''|*[!0-9]*) count=0 ;;
    esac

    if [ "$count" -gt 0 ]; then
        emit "WARNING" "$basename contains $count placeholder(s) (TBD/TODO/PLACEHOLDER/FIXME)"
    else
        echo "INFO: $basename — no placeholders found"
    fi
}

frontmatter_value() {
    local filepath="$1"
    local key="$2"
    awk -v key="$key" '
        BEGIN { in_frontmatter = 0 }
        NR == 1 && $0 ~ /^---[[:space:]]*$/ { in_frontmatter = 1; next }
        in_frontmatter && $0 ~ /^---[[:space:]]*$/ { exit }
        in_frontmatter && $0 ~ "^[[:space:]]*" key ":[[:space:]]*" {
            sub(/^[[:space:]]*[^:]+:[[:space:]]*/, "", $0)
            gsub(/["'"'"']/, "", $0)
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", $0)
            print tolower($0)
            exit
        }
    ' "$filepath" 2>/dev/null || true
}

lower_file_or_empty() {
    local filepath="$1"
    if [ -f "$filepath" ]; then
        tr '[:upper:]' '[:lower:]' < "$filepath"
    fi
}

contains_cookie_session_mechanics() {
    local text="$1"
    printf '%s' "$text" | grep -qiE \
        'session cookie|cookie[- ]based session|cookie[- ]backed session|sessionmiddleware|cookie dependency|set-cookie|uuid cookie|cookie-dict|session (id|identifier) cookie|cookie (stores|persists).{0,24}session (id|identifier)|session (id|identifier).{0,24}stored in cookie|signed cookie session|cookie session id'
}

early_artifact_sections() {
    invoke_gobuildme_python "$SCRIPT_DIR/../early-artifact-sections.py" "$@" 2>/dev/null || true
}

extract_section_lines() {
    local filepath="$1"
    local heading_regex="$2"
    [[ -f "$filepath" ]] || return 0
    early_artifact_sections extract --file "$filepath" --heading-regex "$heading_regex"
}

request_has_explicit_no_references_note() {
    local filepath="$1"
    local explicit_none
    explicit_none="$(early_artifact_sections references-field --file "$filepath" --field explicit_none | tr -d '[:space:]')"
    [[ "$explicit_none" == "true" ]]
}

count_end_state_suite_rows() {
    local filepath="$1"
    local mode="$2"
    extract_section_lines "$filepath" '^##[[:space:]]+End-State Verification Plan([[:space:]]*|$)' | awk -v mode="$mode" '
        function trim(value) {
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", value)
            return value
        }
        BEGIN { count = 0; required_col = 0 }
        /^\|/ {
            line = $0
            gsub(/\r$/, "", line)
            sub(/^[[:space:]]*\|/, "", line)
            sub(/\|[[:space:]]*$/, "", line)
            n = split(line, parts, "|")
            if (n < 1) {
                next
            }

            separator = 1
            for (i = 1; i <= n; i++) {
                parts[i] = trim(parts[i])
                if (parts[i] !~ /^:?-{3,}:?$/) {
                    separator = 0
                }
            }
            if (separator) {
                next
            }

            if (tolower(parts[1]) == "suite id") {
                required_col = 0
                for (i = 1; i <= n; i++) {
                    if (tolower(parts[i]) == "required") {
                        required_col = i
                        break
                    }
                }
                next
            }

            if (required_col <= 0 || required_col > n) {
                next
            }

            required = tolower(parts[required_col])
            if (mode == "required" && required ~ /^(yes|true|required|y|1)$/) {
                count++
            } else if (mode == "optional" && required ~ /^(no|false|optional|n|0)$/) {
                count++
            }
        }
        END { print count + 0 }
    ' 2>/dev/null || echo "0"
}

extract_spec_est_ids() {
    local filepath="$1"
    extract_section_lines "$filepath" '^##[[:space:]]+End-State Verification Outcomes([[:space:]]*|$)' | awk '
        function trim(value) {
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", value)
            return value
        }
        function emit_est(value) {
            if (match(value, /EST-[A-Za-z0-9_-]+/)) {
                print substr(value, RSTART, RLENGTH)
            }
        }
        /^[[:space:]]*[-*][[:space:]]+/ {
            emit_est($0)
            next
        }
        /^\|/ {
            line = $0
            gsub(/\r$/, "", line)
            sub(/^[[:space:]]*\|/, "", line)
            sub(/\|[[:space:]]*$/, "", line)
            n = split(line, parts, "|")
            if (n < 1) {
                next
            }

            separator = 1
            for (i = 1; i <= n; i++) {
                parts[i] = trim(parts[i])
                if (parts[i] !~ /^:?-{3,}:?$/) {
                    separator = 0
                }
            }
            if (separator) {
                next
            }

            if (tolower(parts[1]) == "id" || tolower(parts[1]) == "suite id") {
                id_col = 1
                next
            }

            if (id_col <= 0 || id_col > n) {
                id_col = 1
            }
            emit_est(parts[id_col])
        }
    ' 2>/dev/null | sort -u || true
}

count_markdown_list_entries_in_section() {
    local filepath="$1"
    local heading_regex="$2"
    [[ -f "$filepath" ]] || { echo "0"; return 0; }
    early_artifact_sections count-list --file "$filepath" --heading-regex "$heading_regex" | head -1 | tr -d '[:space:]'
}

extract_plan_suite_ids() {
    local filepath="$1"
    extract_section_lines "$filepath" '^##[[:space:]]+End-State Verification Plan([[:space:]]*|$)' | awk '
        function trim(value) {
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", value)
            return value
        }
        /^\|/ {
            line = $0
            gsub(/\r$/, "", line)
            sub(/^[[:space:]]*\|/, "", line)
            sub(/\|[[:space:]]*$/, "", line)
            n = split(line, parts, "|")
            if (n < 1) {
                next
            }

            separator = 1
            for (i = 1; i <= n; i++) {
                parts[i] = trim(parts[i])
                if (parts[i] !~ /^:?-{3,}:?$/) {
                    separator = 0
                }
            }
            if (separator) {
                next
            }

            if (tolower(parts[1]) == "suite id") {
                suite_col = 1
                for (i = 1; i <= n; i++) {
                    if (tolower(parts[i]) == "suite id") {
                        suite_col = i
                        break
                    }
                }
                next
            }

            if (suite_col <= 0 || suite_col > n) {
                next
            }

            suite_id = parts[suite_col]
            if (suite_id != "") {
                print suite_id
            }
        }
    ' 2>/dev/null | sort -u
}

extract_request_open_question_ids() {
    local filepath="$1"
    extract_section_lines "$filepath" '^##[[:space:]]+Open Questions([[:space:]]*|$)' | awk '
        /^[[:space:]]*([-*+][[:space:]]+|[0-9]+\.[[:space:]]+).+/ {
            count++
            printf("OQ-%02d\n", count)
        }
    ' 2>/dev/null || true
}

resolved_open_question_ids_in_decisions() {
    local filepath="$1"
    if [ ! -f "$filepath" ]; then
        return 0
    fi
    grep -oiE 'source_question:[[:space:]]*OQ-[0-9]+' "$filepath" 2>/dev/null | sed -E 's/.*(OQ-[0-9]+).*/\1/' | sort -u || true
}

resolved_open_question_ids_in_assumptions() {
    local filepath="$1"
    extract_section_lines "$filepath" '^##[[:space:]]+Assumptions[[:space:]]*&[[:space:]]*Unknowns([[:space:]]*|$)' | awk '
        function trim(value) {
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", value)
            return value
        }
        BEGIN { resolution_col = 0 }
        /^\|/ {
            line = $0
            gsub(/\r$/, "", line)
            sub(/^[[:space:]]*\|/, "", line)
            sub(/\|[[:space:]]*$/, "", line)
            n = split(line, parts, "|")
            if (n < 1) {
                next
            }

            separator = 1
            for (i = 1; i <= n; i++) {
                parts[i] = trim(parts[i])
                if (parts[i] !~ /^:?-{3,}:?$/) {
                    separator = 0
                }
            }
            if (separator) {
                next
            }

            if (tolower(parts[1]) == "id") {
                resolution_col = 0
                for (i = 1; i <= n; i++) {
                    if (tolower(parts[i]) == "resolution") {
                        resolution_col = i
                        break
                    }
                }
                next
            }

            if (resolution_col <= 0 || resolution_col > n) {
                next
            }

            resolution = tolower(parts[resolution_col])
            if (resolution == "" || resolution ~ /^pending/) {
                next
            }

            for (i = 1; i <= n; i++) {
                while (match(parts[i], /(OQ-[0-9]+)/)) {
                    print substr(parts[i], RSTART, RLENGTH)
                    parts[i] = substr(parts[i], RSTART + RLENGTH)
                }
            }
        }
    ' 2>/dev/null | sort -u || true
}

count_end_state_suite_type_rows() {
    local filepath="$1"
    local expected_type="$2"
    extract_section_lines "$filepath" '^##[[:space:]]+End-State Verification Plan([[:space:]]*|$)' | awk -v expected_type="$expected_type" '
        function trim(value) {
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", value)
            return value
        }
        BEGIN { count = 0; type_col = 0 }
        /^\|/ {
            line = $0
            gsub(/\r$/, "", line)
            sub(/^[[:space:]]*\|/, "", line)
            sub(/\|[[:space:]]*$/, "", line)
            n = split(line, parts, "|")
            if (n < 1) {
                next
            }

            separator = 1
            for (i = 1; i <= n; i++) {
                parts[i] = trim(parts[i])
                if (parts[i] !~ /^:?-{3,}:?$/) {
                    separator = 0
                }
            }
            if (separator) {
                next
            }

            if (tolower(parts[1]) == "suite id") {
                type_col = 0
                for (i = 1; i <= n; i++) {
                    normalized = tolower(parts[i])
                    if (normalized == "type" || normalized == "suite type") {
                        type_col = i
                        break
                    }
                }
                next
            }

            if (type_col <= 0 || type_col > n) {
                next
            }

            if (tolower(parts[type_col]) == tolower(expected_type)) {
                count++
            }
        }
        END { print count + 0 }
    ' 2>/dev/null || echo "0"
}

feature_declares_ui_surface() {
    local spec_path="$1"
    local request_path="$2"
    local pattern='frontend|browser|user interface|html|static files|root url|ux requirements|component architecture|theme toggle|keyboard input'

    if [ -f "$spec_path" ] && grep -qiE "$pattern" "$spec_path" 2>/dev/null; then
        return 0
    fi
    if [ -f "$request_path" ] && grep -qiE "$pattern" "$request_path" 2>/dev/null; then
        return 0
    fi
    return 1
}

json_skill_status() {
    local json_path="$1"
    local skill="$2"
    if [ ! -f "$json_path" ]; then
        return 0
    fi
    local py=""
    for candidate in "${PYTHON_CMD:-}" python3.11 python3 python; do
        if [ -n "$candidate" ] && command -v "$candidate" >/dev/null 2>&1; then
            py="$candidate"
            break
        fi
    done
    if [ -z "$py" ]; then
        return 0
    fi
    "$py" - "$json_path" "$skill" <<'PY' 2>/dev/null || true
import json
import sys

path = sys.argv[1]
skill = sys.argv[2]
try:
    payload = json.load(open(path, encoding="utf-8"))
except Exception:
    raise SystemExit(0)

for entry in payload.get("skills", []):
    if isinstance(entry, dict) and entry.get("skill") == skill:
        print(str(entry.get("status", "")).strip().lower())
        raise SystemExit(0)
PY
}

request_has_provider_backed_references() {
    local filepath="$1"
    local provider_backed
    provider_backed="$(early_artifact_sections references-field --file "$filepath" --field provider_backed | tr -d '[:space:]')"
    [[ "$provider_backed" == "true" ]]
}

# ---------------------------------------------------------------------------
# Phase: request — validate request.md + prospective spec.md
# ---------------------------------------------------------------------------
validate_request() {
    local request="$FEATURE_DIR/request.md"
    local spec="$FEATURE_DIR/spec.md"

    if [ ! -f "$request" ]; then
        emit "ERROR" "request.md not found in $FEATURE_DIR"
        return
    fi
    if [ ! -f "$spec" ]; then
        emit "ERROR" "spec.md not found in $FEATURE_DIR"
        return
    fi

    echo "INFO: Validating request.md (phase: request)"

    check_placeholders "$request"
    check_placeholders "$spec"

    local request_text
    request_text=$(cat "$request" 2>/dev/null || true)

    local missing_sections=""
    for heading in \
        '^## Summary([[:space:]]*|$)' \
        '^## Epic[[:space:]]*&[[:space:]]*PR Slice[[:space:]]+\(Incremental Delivery\)([[:space:]]*|$)' \
        '^## Goals([[:space:]]*|$)' \
        '^## Non-Goals([[:space:]]*|$)|^## Non-Goals[[:space:]]*/[[:space:]]*Out of Scope([[:space:]]*|$)' \
        '^## Assumptions([[:space:]]*|$)' \
        '^## Open Questions([[:space:]]*|$)|^## Open Questions[[:space:]]+\(to clarify\)([[:space:]]*|$)' \
        '^## References([[:space:]]*|$)'
    do
        if ! printf '%s' "$request_text" | grep -qiE "$heading"; then
            case "$heading" in
                '^## Summary'*) missing_sections="${missing_sections}${missing_sections:+, }## Summary" ;;
                '^## Epic'*) missing_sections="${missing_sections}${missing_sections:+, }## Epic & PR Slice (Incremental Delivery)" ;;
                '^## Goals'*) missing_sections="${missing_sections}${missing_sections:+, }## Goals" ;;
                '^## Non-Goals'*) missing_sections="${missing_sections}${missing_sections:+, }## Non-Goals" ;;
                '^## Assumptions'*) missing_sections="${missing_sections}${missing_sections:+, }## Assumptions" ;;
                '^## Open Questions'*) missing_sections="${missing_sections}${missing_sections:+, }## Open Questions" ;;
                '^## References'*) missing_sections="${missing_sections}${missing_sections:+, }## References" ;;
            esac
        fi
    done
    if [ -n "$missing_sections" ]; then
        emit "WARNING" "request.md missing required section(s): $missing_sections"
    else
        echo "INFO: request.md — all required sections present"
    fi

    local references_section
    references_section=$(extract_section_lines "$request" '^##[[:space:]]+References([[:space:]]*|$)')
    if [ -z "$(printf '%s' "$references_section" | tr -d '[:space:]')" ]; then
        emit "WARNING" "request.md must include a non-empty ## References section recording either listed references or an explicit none-provided outcome"
    else
        local reference_count
        reference_count=$(count_markdown_list_entries_in_section "$request" '^##[[:space:]]+References([[:space:]]*|$)')
        reference_count=$(echo "$reference_count" | head -1 | tr -d ' ')
        case "$reference_count" in
            ''|*[!0-9]*) reference_count=0 ;;
        esac
        if [ "$reference_count" -eq 0 ] && ! request_has_explicit_no_references_note "$request"; then
            emit "WARNING" "request.md ## References must either list concrete references or explicitly state that none were provided"
        fi
    fi
    if request_has_provider_backed_references "$request"; then
        local request_skills connectors_status
        request_skills="$FEATURE_DIR/validation/request-skills.json"
        connectors_status=$(json_skill_status "$request_skills" "gbm-connectors" | head -1 | tr -d ' ')
        if [ "$connectors_status" != "ran" ]; then
            emit "WARNING" "request.md includes provider-backed references; validation/request-skills.json must record gbm-connectors status=ran"
        fi
    fi

    local spec_artifact_type spec_workflow_mode
    spec_artifact_type=$(frontmatter_value "$spec" "artifact_type" | head -1 | tr -d ' ')
    spec_workflow_mode=$(frontmatter_value "$spec" "workflow_mode" | head -1 | tr -d ' ')
    if [ "$spec_artifact_type" != "spec" ]; then
        emit "WARNING" "request-phase spec.md must remain a prospective artifact with artifact_type: spec"
    fi
    if [ "$spec_workflow_mode" = "lite" ] || [ "$spec_workflow_mode" = "quickfix" ]; then
        emit "WARNING" "request-phase spec.md must not carry workflow_mode: $spec_workflow_mode"
    fi
    if grep -qiE '^[[:space:]]*created_timestamp:[[:space:]]*["'"'"']?\[[^]]+\]["'"'"']?[[:space:]]*$' "$request" 2>/dev/null; then
        emit "WARNING" "request.md still contains a placeholder created_timestamp"
    fi
    if grep -qiE '^[[:space:]]*created_timestamp:[[:space:]]*["'"'"']?\[[^]]+\]["'"'"']?[[:space:]]*$' "$spec" 2>/dev/null; then
        emit "WARNING" "spec.md still contains a placeholder created_timestamp"
    fi
}

# ---------------------------------------------------------------------------
# Phase: specify — validate spec.md
# ---------------------------------------------------------------------------
validate_specify() {
    local spec="$FEATURE_DIR/spec.md"
    local request="$FEATURE_DIR/request.md"
    local decisions="$FEATURE_DIR/decisions.md"

    if [ ! -f "$spec" ]; then
        emit "ERROR" "spec.md not found in $FEATURE_DIR"
        return
    fi

    echo "INFO: Validating spec.md (phase: specify)"

    # 1. Placeholder detector
    check_placeholders "$spec"

    # 1b. Lifecycle/frontmatter guardrails
    local artifact_type workflow_mode
    artifact_type=$(frontmatter_value "$spec" "artifact_type")
    workflow_mode=$(frontmatter_value "$spec" "workflow_mode")

    if [ "$artifact_type" = "spec" ]; then
        emit "ERROR" "spec.md is still a prospective request-phase artifact (artifact_type: spec)"
    fi
    if [ "$artifact_type" = "specify" ] && { [ "$workflow_mode" = "lite" ] || [ "$workflow_mode" = "quickfix" ]; }; then
        emit "ERROR" "spec.md still advertises workflow_mode: $workflow_mode after full /gbm.specify"
    fi
    if grep -qE '^[[:space:]]*created_timestamp:[[:space:]]*["'"'"'"'"'"']?\[[^]]+\]["'"'"'"'"'"']?[[:space:]]*$' "$spec" 2>/dev/null; then
        emit "ERROR" "spec.md still contains a placeholder created_timestamp"
    fi

    # 2. Required sections
    local missing_sections=""

    if ! grep -qiE '^## (Requirements|Functional Requirements)$' "$spec" 2>/dev/null; then
        missing_sections="${missing_sections}${missing_sections:+, }## Requirements"
    fi

    if ! grep -qi '^## Acceptance Criteria' "$spec" 2>/dev/null; then
        missing_sections="${missing_sections}${missing_sections:+, }## Acceptance Criteria"
    fi

    if ! grep -qiE '^## (NFRs / SLIs (&|and) SLOs|Non-Functional Requirements)' "$spec" 2>/dev/null; then
        missing_sections="${missing_sections}${missing_sections:+, }## NFRs / SLIs & SLOs"
    fi
    if ! grep -qi '^## Non-Goals' "$spec" 2>/dev/null; then
        missing_sections="${missing_sections}${missing_sections:+, }## Non-Goals"
    fi
    if ! grep -qi '^## Solution Brainstorm' "$spec" 2>/dev/null; then
        missing_sections="${missing_sections}${missing_sections:+, }## Solution Brainstorm"
    fi
    if ! grep -qi '^## End-State Verification Outcomes' "$spec" 2>/dev/null; then
        missing_sections="${missing_sections}${missing_sections:+, }## End-State Verification Outcomes"
    fi

    if [ -n "$missing_sections" ]; then
        emit "WARNING" "spec.md missing required section(s): $missing_sections"
    else
        echo "INFO: spec.md — all required sections present"
    fi

    local est_count
    est_count=$(extract_spec_est_ids "$spec" | awk 'NF { count += 1 } END { print count + 0 }')
    if [ "$est_count" -eq 0 ]; then
        emit "WARNING" "spec.md must declare at least one EST-* end-state outcome."
    else
        echo "INFO: spec.md — found $est_count end-state outcome(s)"
    fi

    local brainstorm_count
    brainstorm_count=$(count_markdown_list_entries_in_section "$spec" '^##[[:space:]]+Solution Brainstorm([[:space:]]*|$)')
    if [ "${brainstorm_count:-0}" -lt 2 ]; then
        emit "WARNING" "spec.md should capture at least two brainstormed solution options under ## Solution Brainstorm"
    fi

    if [ -f "$request" ]; then
        local request_reference_count reference_artifacts_count
        request_reference_count=$(count_markdown_list_entries_in_section "$request" '^##[[:space:]]+References([[:space:]]*|$)')
        if [ "${request_reference_count:-0}" -gt 0 ]; then
            if [ -d "$FEATURE_DIR/docs/references" ]; then
                reference_artifacts_count=0
                while IFS= read -r reference_file; do
                    [ -z "$reference_file" ] && continue
                    if grep -q '[^[:space:]]' "$reference_file" 2>/dev/null; then
                        reference_artifacts_count=$((reference_artifacts_count + 1))
                    fi
                done <<EOF
$(find "$FEATURE_DIR/docs/references" -type f -name '*.md' 2>/dev/null)
EOF
            else
                reference_artifacts_count=0
            fi
            case "$reference_artifacts_count" in
                ''|*[!0-9]*) reference_artifacts_count=0 ;;
            esac
            if [ "$reference_artifacts_count" -eq 0 ]; then
                emit "WARNING" "request.md references must be materialized under non-empty docs/references/*.md files before /gbm.specify succeeds"
            elif [ "$reference_artifacts_count" -lt "$request_reference_count" ]; then
                emit "WARNING" "request.md references should leave one non-empty docs/references/*.md artifact per listed reference before /gbm.specify succeeds"
            fi
        fi

        local request_open_question_ids resolved_open_question_ids unresolved_open_question_ids open_question_id
        request_open_question_ids=$(extract_request_open_question_ids "$request")
        if [ -n "$request_open_question_ids" ]; then
            resolved_open_question_ids="$(
                {
                    resolved_open_question_ids_in_decisions "$decisions"
                    resolved_open_question_ids_in_assumptions "$spec"
                } | sort -u
            )"
            unresolved_open_question_ids=""
            while IFS= read -r open_question_id; do
                [ -z "$open_question_id" ] && continue
                if ! printf '%s\n' "$resolved_open_question_ids" | grep -Fxq "$open_question_id"; then
                    unresolved_open_question_ids="${unresolved_open_question_ids}${unresolved_open_question_ids:+, }$open_question_id"
                fi
            done <<EOF
$request_open_question_ids
EOF
            if [ -n "$unresolved_open_question_ids" ]; then
                emit "WARNING" "request.md open questions must carry OQ-XX traceability into phase: specify decisions or non-pending Assumptions & Unknowns rows before /gbm.specify succeeds: $unresolved_open_question_ids"
            fi
        fi
    fi

    # 2b. Persona-specific required sections (if persona YAML exists)
    local persona_file="$FEATURE_DIR/persona.yaml"
    local persona=""
    if [ -f "$persona_file" ]; then
        persona=$(grep -E '^(default_persona|feature_persona):' "$persona_file" 2>/dev/null | tail -1 | sed 's/.*: *//' | tr -d '"' | tr -d "'")
    fi
    if [ -z "$persona" ]; then
        # Fallback: project-level canonical config
        local gbm_root
        gbm_root=$(get_gobuildme_root 2>/dev/null || echo "")
        if [ -n "$gbm_root" ]; then
            persona=$(read_default_persona_value "$gbm_root" 2>/dev/null || echo "")
        fi
    fi
    if [ -n "$persona" ]; then
            # Check persona-specific sections based on role
            case "$persona" in
                backend_engineer)
                    for s in "## Data Model" "## API Contract"; do
                        if ! grep -qi "^${s}" "$spec" 2>/dev/null; then
                            emit "WARNING" "spec.md missing persona-recommended section: $s (persona: $persona)"
                        fi
                    done ;;
                frontend_engineer)
                    for s in "## Component Architecture" "## UX Requirements"; do
                        if ! grep -qi "^${s}" "$spec" 2>/dev/null; then
                            emit "WARNING" "spec.md missing persona-recommended section: $s (persona: $persona)"
                        fi
                    done ;;
                security_compliance)
                    for s in "## Threat Model" "## Security Controls"; do
                        if ! grep -qi "^${s}" "$spec" 2>/dev/null; then
                            emit "WARNING" "spec.md missing persona-recommended section: $s (persona: $persona)"
                        fi
                    done ;;
                sre)
                    if ! grep -qi "^## SLO" "$spec" 2>/dev/null; then
                        emit "WARNING" "spec.md missing persona-recommended section: ## SLO (persona: $persona)"
                    fi ;;
            esac
    fi

    # 3. AC format lint
    # Each line under ## Acceptance Criteria starting with "- AC-" or "- Given"
    # should have Given/When/Then OR a testable assertion (contains "should", "must",
    # "shall", "verify", "ensure", "assert", "expect", "return", "produce").
    local in_ac_section=false
    local ac_lint_issues=0
    while IFS= read -r line; do
        # Detect entering/leaving AC section
        if echo "$line" | grep -q '^## Acceptance Criteria'; then
            in_ac_section=true
            continue
        fi
        # Another H2 exits the section
        if echo "$line" | grep -q '^## ' && [ "$in_ac_section" = true ]; then
            in_ac_section=false
            continue
        fi
        if [ "$in_ac_section" = true ]; then
            # Only lint lines starting with "- AC-" or "- Given"
            if echo "$line" | grep -qE '^\s*-\s+(AC-|Given )'; then
                # Check for Given/When/Then pattern
                has_gwt=false
                if echo "$line" | grep -qiE '\bGiven\b.*\bWhen\b.*\bThen\b'; then
                    has_gwt=true
                fi
                # Check for testable assertion keywords
                has_assertion=false
                if echo "$line" | grep -qiE '\bshould\b|\bmust\b|\bshall\b|\bverify\b|\bensure\b|\bassert\b|\bexpect\b|\breturn\b|\bproduce\b'; then
                    has_assertion=true
                fi
                if [ "$has_gwt" = false ] && [ "$has_assertion" = false ]; then
                    ac_lint_issues=$((ac_lint_issues + 1))
                    emit "WARNING" "spec.md AC line lacks Given/When/Then or testable assertion: $(echo "$line" | sed 's/^[[:space:]]*//' | cut -c1-80)"
                fi
            fi
        fi
    done < "$spec"

    if [ "$ac_lint_issues" -eq 0 ]; then
        echo "INFO: spec.md — all AC lines have testable format"
    fi

    # 4. Forbidden state/session over-inference
    local spec_lower request_lower decisions_lower
    spec_lower=$(lower_file_or_empty "$spec")
    request_lower=$(lower_file_or_empty "$request")
    decisions_lower=$(lower_file_or_empty "$decisions")
    local combined_lower="$request_lower
$decisions_lower"
    if contains_cookie_session_mechanics "$spec_lower" && ! contains_cookie_session_mechanics "$combined_lower"; then
        emit "ERROR" "spec.md introduces cookie-backed session mechanics without grounding in request.md or decisions.md"
    fi
}

# ---------------------------------------------------------------------------
# Phase: plan — validate plan.md
# ---------------------------------------------------------------------------
validate_plan() {
    local plan="$FEATURE_DIR/plan.md"
    local research="$FEATURE_DIR/research.md"
    local request="$FEATURE_DIR/request.md"
    local spec="$FEATURE_DIR/spec.md"
    local decisions="$FEATURE_DIR/decisions.md"
    local plan_skills="$FEATURE_DIR/validation/plan-skills.json"

    if [ ! -f "$plan" ]; then
        emit "ERROR" "plan.md not found in $FEATURE_DIR"
        return
    fi

    echo "INFO: Validating plan.md (phase: plan)"

    # 1. Placeholder detector
    check_placeholders "$plan"

    if [ ! -f "$research" ]; then
        emit "WARNING" "research.md not found in $FEATURE_DIR"
    else
        check_placeholders "$research"
        if ! grep -qi '^## Evidence Sources$' "$research" 2>/dev/null; then
            emit "WARNING" "research.md missing required section: ## Evidence Sources"
        fi

        local codebase_status external_status memory_status
        codebase_status=$(json_skill_status "$plan_skills" "gbm-research-codebase")
        external_status=$(json_skill_status "$plan_skills" "gbm-research")
        memory_status=$(json_skill_status "$plan_skills" "memex")

        if [ "$codebase_status" = "not_needed" ] && [ "$external_status" = "not_needed" ]; then
            if ! grep -Fq "No targeted codebase or external research was required; this document records local design reasoning based on request.md, spec.md, decisions.md, constitution, and loaded context." "$research" 2>/dev/null; then
                emit "WARNING" "research.md must explicitly disclose when it records local design reasoning without targeted codebase/external research"
            fi
        fi

        if [ "$codebase_status" != "ran" ] && [ "$external_status" != "ran" ] && [ "$memory_status" != "ran" ]; then
            local research_lower request_lower spec_lower decisions_lower
            research_lower=$(lower_file_or_empty "$research")
            request_lower=$(lower_file_or_empty "$request")
            spec_lower=$(lower_file_or_empty "$spec")
            decisions_lower=$(lower_file_or_empty "$decisions")
            local research_grounding="$request_lower
$spec_lower
$decisions_lower"
            if contains_cookie_session_mechanics "$research_lower" && ! contains_cookie_session_mechanics "$research_grounding"; then
                emit "WARNING" "research.md introduces cookie-backed session mechanics without grounded research or prior source context"
            fi
        fi
    fi

    # 2. No code bodies: fenced code blocks longer than 10 lines
    local in_block=false
    local block_lines=0
    local code_violations=0
    while IFS= read -r line; do
        if printf '%s' "$line" | grep -qE '^```'; then
            if [ "$in_block" = true ]; then
                # Closing fence
                in_block=false
                if [ "$block_lines" -gt 10 ]; then
                    code_violations=$((code_violations + 1))
                fi
                block_lines=0
            else
                # Opening fence
                in_block=true
                block_lines=0
            fi
        elif [ "$in_block" = true ]; then
            block_lines=$((block_lines + 1))
        fi
    done < "$plan"

    if [ "$code_violations" -gt 0 ]; then
        emit "WARNING" "plan.md contains $code_violations code block(s) exceeding 10 lines. Replace with signatures or pseudo-code."
    else
        echo "INFO: plan.md — no oversized code blocks"
    fi

    # 2b. End-state verification plan must exist, cover every EST outcome, and mark all suites required
    if ! grep -qi '^## End-State Verification Plan' "$plan" 2>/dev/null; then
        emit "WARNING" "plan.md missing required section: ## End-State Verification Plan"
    fi
    local required_suite_rows optional_suite_rows spec_est_count spec_est_ids plan_suite_ids missing_suite_ids extra_suite_ids suite_id ui_e2e_rows
    required_suite_rows=$(count_end_state_suite_rows "$plan" "required")
    required_suite_rows=$(echo "$required_suite_rows" | head -1 | tr -d ' ')
    case "$required_suite_rows" in
        ''|*[!0-9]*) required_suite_rows=0 ;;
    esac
    optional_suite_rows=$(count_end_state_suite_rows "$plan" "optional")
    optional_suite_rows=$(echo "$optional_suite_rows" | head -1 | tr -d ' ')
    case "$optional_suite_rows" in
        ''|*[!0-9]*) optional_suite_rows=0 ;;
    esac
    if [ "$required_suite_rows" -eq 0 ]; then
        emit "WARNING" "plan.md End-State Verification Plan must declare at least one Required=Yes suite row."
    else
        echo "INFO: plan.md — found $required_suite_rows required end-state suite row(s)"
    fi
    if [ "$optional_suite_rows" -gt 0 ]; then
        emit "WARNING" "plan.md End-State Verification Plan must not declare optional suites; every EST-* outcome must be Required=Yes."
    fi
    spec_est_count=$(extract_spec_est_ids "$spec" | awk 'NF { count += 1 } END { print count + 0 }')
    if [ "$spec_est_count" -gt 0 ] && [ "$required_suite_rows" -ne "$spec_est_count" ]; then
        emit "WARNING" "plan.md End-State Verification Plan must declare one Required=Yes suite row for every EST-* outcome in spec.md ($required_suite_rows planned vs $spec_est_count declared)."
    fi
    spec_est_ids=$(extract_spec_est_ids "$spec")
    plan_suite_ids=$(extract_plan_suite_ids "$plan")
    missing_suite_ids=""
    if [ -n "$spec_est_ids" ]; then
        while IFS= read -r suite_id; do
            [ -z "$suite_id" ] && continue
            if ! printf '%s\n' "$plan_suite_ids" | grep -Fxq "$suite_id"; then
                missing_suite_ids="${missing_suite_ids}${missing_suite_ids:+, }$suite_id"
            fi
        done <<EOF
$spec_est_ids
EOF
    fi
    if [ -n "$missing_suite_ids" ]; then
        emit "WARNING" "plan.md End-State Verification Plan must declare a suite row for every EST-* outcome in spec.md: $missing_suite_ids."
    fi
    extra_suite_ids=""
    if [ -n "$plan_suite_ids" ]; then
        while IFS= read -r suite_id; do
            [ -z "$suite_id" ] && continue
            if ! printf '%s\n' "$spec_est_ids" | grep -Fxq "$suite_id"; then
                extra_suite_ids="${extra_suite_ids}${extra_suite_ids:+, }$suite_id"
            fi
        done <<EOF
$plan_suite_ids
EOF
    fi
    if [ -n "$extra_suite_ids" ]; then
        emit "WARNING" "plan.md End-State Verification Plan suite IDs must correspond to EST-* outcomes declared in spec.md: $extra_suite_ids."
    fi
    ui_e2e_rows=$(count_end_state_suite_type_rows "$plan" "ui_e2e")
    ui_e2e_rows=$(echo "$ui_e2e_rows" | head -1 | tr -d ' ')
    case "$ui_e2e_rows" in
        ''|*[!0-9]*) ui_e2e_rows=0 ;;
    esac
    if feature_declares_ui_surface "$spec" "$request" && [ "$ui_e2e_rows" -eq 0 ]; then
        emit "WARNING" "plan.md End-State Verification Plan must include at least one ui_e2e suite when the feature declares UI/browser-facing behavior."
    fi

    # 4. Clarification staleness: check for unresolved items in clarifications
    local clarify_file="$FEATURE_DIR/clarifications.md"
    if [ -f "$clarify_file" ]; then
        local unresolved
        unresolved=$(grep -ciE '\bunresolved\b|\bopen\b|\bpending\b|\bTBD\b' "$clarify_file" 2>/dev/null || echo "0")
        if [ "$unresolved" -gt 0 ]; then
            emit "WARNING" "clarifications.md has $unresolved potentially unresolved item(s). Resolve before /gbm.plan."
        else
            echo "INFO: clarifications.md — no unresolved items detected"
        fi
    fi

    # 5. Policy compliance — run deterministic policy validator if available
    if command -v gobuildme >/dev/null 2>&1; then
        echo "INFO: Running policy compliance check (gobuildme policies validate --stage plan)"
        set +e
        _POLICY_JSON=$(gobuildme policies validate --stage plan --json 2>/dev/null)
        _POLICY_EXIT=$?
        set -e
        if [ "$_POLICY_EXIT" -eq 0 ]; then
            echo "INFO: Policy compliance: COMPLIANT"
        elif [ "$_POLICY_EXIT" -eq 1 ]; then
            _VERDICT=$(echo "$_POLICY_JSON" | python3 -c "import json,sys; print(json.load(sys.stdin).get('verdict','UNKNOWN'))" 2>/dev/null || echo "UNKNOWN")
            if [ "$_VERDICT" = "NON_COMPLIANT" ]; then
                emit "ERROR" "Policy compliance: NON_COMPLIANT. Run 'gobuildme policies validate' for details."
            else
                emit "WARNING" "Policy compliance: $_VERDICT. Run 'gobuildme policies validate' for details."
            fi
        else
            echo "INFO: Policy compliance check unavailable — skipped"
        fi
    fi
}

# ---------------------------------------------------------------------------
# Phase: tasks — validate tasks.md + spec.md (orphan AC detector)
# ---------------------------------------------------------------------------
validate_tasks() {
    local tasks="$FEATURE_DIR/tasks.md"
    local spec="$FEATURE_DIR/spec.md"

    if [ ! -f "$tasks" ]; then
        emit "ERROR" "tasks.md not found in $FEATURE_DIR"
        return
    fi

    echo "INFO: Validating tasks.md (phase: tasks)"

    if [ ! -f "$spec" ]; then
        emit "WARNING" "spec.md not found — cannot check AC orphans"
        return
    fi

    # Extract AC-IDs from spec.md under ## Acceptance Criteria
    # Look for patterns like "AC-001", "AC-1", "AC-LOGIN-01" etc.
    local in_ac_section=false
    local orphan_count=0
    local ac_count=0
    local ac_ids=""

    while IFS= read -r line; do
        if echo "$line" | grep -q '^## Acceptance Criteria'; then
            in_ac_section=true
            continue
        fi
        if echo "$line" | grep -q '^## ' && [ "$in_ac_section" = true ]; then
            in_ac_section=false
            continue
        fi
        if [ "$in_ac_section" = true ]; then
            # Extract AC-xxx identifiers
            local ids
            ids=$(printf '%s\n' "$line" | tr -cs '[:alnum:]_-' '\n' | grep -E '^AC-[A-Za-z0-9_-]+$' 2>/dev/null || true)
            if [ -n "$ids" ]; then
                ac_ids="${ac_ids}${ac_ids:+ }${ids}"
            fi
        fi
    done < "$spec"

    # Check each AC-ID appears in tasks.md
    if [ -n "$ac_ids" ]; then
        for ac_id in $ac_ids; do
            ac_count=$((ac_count + 1))
            if ! grep -q "$ac_id" "$tasks" 2>/dev/null; then
                orphan_count=$((orphan_count + 1))
                emit "WARNING" "AC orphan: $ac_id in spec.md not referenced in tasks.md"
            fi
        done
    fi

    if [ "$ac_count" -eq 0 ]; then
        echo "INFO: spec.md — no AC-IDs found to cross-reference"
    elif [ "$orphan_count" -eq 0 ]; then
        echo "INFO: tasks.md — all $ac_count AC-IDs from spec.md are referenced"
    fi
}

# ---------------------------------------------------------------------------
# Phase: analyze — cross-artifact consistency
# ---------------------------------------------------------------------------
validate_analyze() {
    local spec="$FEATURE_DIR/spec.md"
    local plan="$FEATURE_DIR/plan.md"
    local tasks="$FEATURE_DIR/tasks.md"

    echo "INFO: Validating cross-artifact consistency (phase: analyze)"

    local missing=""
    for artifact in "$spec" "$plan" "$tasks"; do
        if [ ! -f "$artifact" ]; then
            missing="${missing}${missing:+, }$(basename "$artifact")"
        fi
    done
    if [ -n "$missing" ]; then
        emit "WARNING" "Missing artifact(s) for cross-artifact check: $missing"
        return
    fi

    # Count ACs in spec.md (lines matching "AC-" pattern under ## Acceptance Criteria)
    local in_ac_section=false
    local ac_count=0
    while IFS= read -r line; do
        if echo "$line" | grep -q '^## Acceptance Criteria'; then
            in_ac_section=true
            continue
        fi
        if echo "$line" | grep -q '^## ' && [ "$in_ac_section" = true ]; then
            in_ac_section=false
            continue
        fi
        if [ "$in_ac_section" = true ]; then
            if printf '%s\n' "$line" | tr -cs '[:alnum:]_-' '\n' | grep -qE '^AC-[A-Za-z0-9_-]+$'; then
                ac_count=$((ac_count + 1))
            fi
        fi
    done < "$spec"

    # Count task groups in tasks.md (H2 or H3 headers that look like task groups)
    local task_group_count=0
    task_group_count=$(grep -cE '^#{2,3}\s+(Phase|Task|Group|Step)\b' "$tasks" 2>/dev/null || echo "0")

    # If no structured groups found, fall back to counting checkbox items as proxy
    if [ "$task_group_count" -eq 0 ]; then
        task_group_count=$(grep -cE '^\s*-\s*\[[ xX]\]' "$tasks" 2>/dev/null || echo "0")
    fi

    echo "INFO: spec.md AC count: $ac_count, tasks.md task group/item count: $task_group_count"

    # Warn if significantly mismatched (>50% difference)
    if [ "$ac_count" -gt 0 ] && [ "$task_group_count" -gt 0 ]; then
        local larger=$ac_count
        local smaller=$task_group_count
        if [ "$task_group_count" -gt "$ac_count" ]; then
            larger=$task_group_count
            smaller=$ac_count
        fi
        # Check if difference > 50% of larger
        local diff=$((larger - smaller))
        local threshold=$((larger / 2))
        if [ "$diff" -gt "$threshold" ]; then
            emit "WARNING" "AC count ($ac_count) and task count ($task_group_count) differ by >50% — review coverage alignment"
        else
            echo "INFO: AC-to-task ratio is within acceptable range"
        fi
    elif [ "$ac_count" -eq 0 ]; then
        emit "WARNING" "No AC-IDs found in spec.md — cannot assess coverage alignment"
    fi
}

# ---------------------------------------------------------------------------
# Dispatch to phase validator
# ---------------------------------------------------------------------------
case "$PHASE" in
    request)  validate_request ;;
    specify)  validate_specify ;;
    plan)     validate_plan ;;
    tasks)    validate_tasks ;;
    analyze)  validate_analyze ;;
esac

# ---------------------------------------------------------------------------
# Summary and exit code
# ---------------------------------------------------------------------------
echo ""
if [ "$ERROR_COUNT" -gt 0 ]; then
    echo "RESULT: $ERROR_COUNT error(s), $WARNING_COUNT warning(s) — validation FAILED"
    exit 1
elif [ "$WARNING_COUNT" -gt 0 ]; then
    echo "RESULT: 0 error(s), $WARNING_COUNT warning(s) — validation passed with warnings"
    exit 2
else
    echo "RESULT: All checks passed"
    exit 0
fi
