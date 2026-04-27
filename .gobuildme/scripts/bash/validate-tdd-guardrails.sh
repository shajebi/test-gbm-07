#!/usr/bin/env bash
# Purpose : Validate TDD guardrails during feature implementation/review.
# Why     : Enforce mode-driven protection against test-modification anti-patterns.
# How     : Scans git diff (branch + working tree) for suspicious test-only edits.
#
# Exit codes:
#   0 - PASS / WARN / SKIP (off mode or no git)
#   1 - BLOCK (strict mode violation)

set -euo pipefail

SCRIPT_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

PHASE="implement"
MODE_OVERRIDE=""
BASE_BRANCH=""

usage() {
  cat <<'EOF'
Usage: validate-tdd-guardrails.sh [--phase <implement|review>] [--mode <off|warn|batched|strict>] [--base <branch>]

Examples:
  validate-tdd-guardrails.sh
  validate-tdd-guardrails.sh --phase implement
  validate-tdd-guardrails.sh --mode strict --base develop
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --phase)
      PHASE="${2:-implement}"
      shift 2
      ;;
    --mode)
      MODE_OVERRIDE="${2:-}"
      shift 2
      ;;
    --base)
      BASE_BRANCH="${2:-}"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  echo "SKIP:no_git"
  exit 0
fi

if [[ -f "$SCRIPT_DIR/common.sh" ]]; then
  # shellcheck disable=SC1091
  source "$SCRIPT_DIR/common.sh"
fi

resolve_tdd_mode() {
  local mode="$MODE_OVERRIDE"
  if [[ -z "$mode" ]]; then
    local git_root constitution_path manifest_path
    git_root="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
    constitution_path=$(get_constitution_path 2>/dev/null || echo "$git_root/.gobuildme/policies/constitution.md")
    manifest_path="$git_root/.gobuildme/manifest.json"

    # Canonical source: config.yaml workflow_enforcement.tdd_mode
    if type read_workflow_enforcement_value >/dev/null 2>&1; then
      mode="$(read_workflow_enforcement_value "tdd_mode" "" 2>/dev/null || echo "")"
    fi

    # Backward compatibility: legacy manifest workflow_enforcement.tdd_mode
    if [[ -z "$mode" && -f "$manifest_path" ]]; then
      mode="$(python3 -c '
import json,sys
try:
    d=json.load(open(sys.argv[1],"r",encoding="utf-8"))
    wf=d.get("workflow_enforcement",{}) if isinstance(d,dict) else {}
    print(str(wf.get("tdd_mode","")).strip().lower())
except Exception:
    print("")
' "$manifest_path" 2>/dev/null || echo "")"
    fi

    if type get_constitution_path >/dev/null 2>&1; then
      constitution_path="$(get_constitution_path 2>/dev/null || echo "$constitution_path")"
    fi

    # Backward compatibility: constitution fallback when manifest key is missing.
    if [[ -z "$mode" ]]; then
      mode="$(grep -E '^[[:space:]]*tdd_mode:' "$constitution_path" 2>/dev/null | sed 's/.*tdd_mode:[[:space:]]*//' | sed 's/#.*$//' | tr -d ' ' | sed -E "s/^[\"']?//; s/[\"']?$//" || echo "strict")"
    fi
  fi

  case "$mode" in
    off|warn|batched|strict) echo "$mode" ;;
    *) echo "strict" ;;
  esac
}

resolve_default_branch() {
  if [[ -n "$BASE_BRANCH" ]]; then
    echo "$BASE_BRANCH"
    return
  fi

  local branch
  branch="$(git symbolic-ref refs/remotes/origin/HEAD 2>/dev/null | sed 's@^refs/remotes/origin/@@')"
  if [[ -n "$branch" ]]; then
    echo "$branch"
    return
  fi

  for candidate in main master develop dev staging production prod; do
    if git show-ref --verify --quiet "refs/remotes/origin/$candidate" 2>/dev/null || \
       git show-ref --verify --quiet "refs/heads/$candidate" 2>/dev/null; then
      echo "$candidate"
      return
    fi
  done

  echo ""
}

is_test_file() {
  local file="$1"
  [[ "$file" =~ (^|/)(tests?|__tests__)/ ]] || \
  [[ "$file" =~ \.(test|spec)\.(ts|tsx|js|jsx|py|java|go|rb|rs|php|cs)$ ]] || \
  [[ "$file" =~ _test\.(go|py|rb|rs|php)$ ]] || \
  [[ "$file" =~ Test\.(java|cs)$ ]]
}

is_documentation_file() {
  local file="$1"
  [[ "$file" =~ (^|/)(docs?|documentation)/ ]] || \
  [[ "$file" =~ \.(md|mdx|rst|txt|adoc)$ ]] || \
  [[ "$file" =~ (^|/)(README|CHANGELOG|LICENSE)(\.[^/]+)?$ ]]
}

is_spec_or_contract_file() {
  local file="$1"
  [[ "$file" =~ (^|/)(request\.md|spec\.md|plan\.md|ADR-[^/]+\.md)$ ]] || \
  [[ "$file" =~ (^|/)(openapi|swagger)\.(yaml|yml|json)$ ]] || \
  [[ "$file" =~ \.proto$ ]] || \
  [[ "$file" =~ \.graphql$ ]] || \
  [[ "$file" =~ (^|/)(types|interfaces|contracts)/ ]]
}

MODE="$(resolve_tdd_mode)"
if [[ "$MODE" == "off" ]]; then
  echo "SKIP:mode_off:phase=$PHASE"
  exit 0
fi

DEFAULT_BRANCH="$(resolve_default_branch)"
MERGE_BASE=""
if [[ -n "$DEFAULT_BRANCH" ]]; then
  MERGE_BASE="$(git merge-base "origin/$DEFAULT_BRANCH" HEAD 2>/dev/null || git merge-base "$DEFAULT_BRANCH" HEAD 2>/dev/null || echo "")"
fi

if [[ -z "$MERGE_BASE" && "$PHASE" == "review" ]]; then
  if [[ "$MODE" == "strict" ]]; then
    echo "BLOCK:tdd_guardrail:phase=$PHASE:mode=$MODE:reason=no_merge_base"
    echo "Cannot determine merge base in strict review mode."
    exit 1
  fi
  echo "WARN:tdd_guardrail:phase=$PHASE:mode=$MODE:reason=no_merge_base"
  echo "Proceeding with partial validation against working tree only."
fi

tmp_files="$(mktemp)"
tmp_sorted="$(mktemp)"
trap 'rm -f "$tmp_files" "$tmp_sorted"' EXIT

if [[ -n "$MERGE_BASE" ]]; then
  git diff --name-only "$MERGE_BASE"..HEAD >>"$tmp_files" 2>/dev/null || true
fi
git diff --name-only >>"$tmp_files" 2>/dev/null || true
git diff --cached --name-only >>"$tmp_files" 2>/dev/null || true
git ls-files --others --exclude-standard >>"$tmp_files" 2>/dev/null || true

sort -u "$tmp_files" | sed '/^$/d' >"$tmp_sorted"

if [[ ! -s "$tmp_sorted" ]]; then
  echo "PASS:tdd_guardrail:phase=$PHASE:mode=$MODE:no_changes"
  exit 0
fi

TEST_FILES=()
IMPL_FILES=()
SPEC_FILES=()

while IFS= read -r file; do
  [[ -z "$file" ]] && continue
  if is_test_file "$file"; then
    TEST_FILES+=("$file")
  elif ! is_documentation_file "$file"; then
    # Only count non-doc files as implementation changes for review heuristics.
    # Doc-only edits must not bypass test-only strict review checks.
    IMPL_FILES+=("$file")
  fi

  if is_spec_or_contract_file "$file"; then
    SPEC_FILES+=("$file")
  fi
done <"$tmp_sorted"

HAS_SPEC_CHANGE=false
if (( ${#SPEC_FILES[@]} > 0 )); then
  HAS_SPEC_CHANGE=true
fi

ASSERTION_ONLY=false
if (( ${#TEST_FILES[@]} > 0 )); then
  DIFF_TEXT=""
  if [[ -n "$MERGE_BASE" ]]; then
    DIFF_TEXT+=$'\n'"$(git diff -U0 "$MERGE_BASE"..HEAD -- "${TEST_FILES[@]}" 2>/dev/null || true)"
  fi
  DIFF_TEXT+=$'\n'"$(git diff -U0 -- "${TEST_FILES[@]}" 2>/dev/null || true)"
  DIFF_TEXT+=$'\n'"$(git diff --cached -U0 -- "${TEST_FILES[@]}" 2>/dev/null || true)"

  ADDED_ASSERTIONS="$(printf '%s\n' "$DIFF_TEXT" | grep -E '^\+[^+].*(toBe\(|toEqual\(|toContain\(|toMatch\(|assertEqual\(|assertEquals\(|assertThat\(|expect\(|assert[[:space:]])' || true)"
  REMOVED_ASSERTIONS="$(printf '%s\n' "$DIFF_TEXT" | grep -E '^\-[^-].*(toBe\(|toEqual\(|toContain\(|toMatch\(|assertEqual\(|assertEquals\(|assertThat\(|expect\(|assert[[:space:]])' || true)"
  STRUCTURAL_CHANGES="$(printf '%s\n' "$DIFF_TEXT" | grep -E '^[+-][^+-].*(\b(it|test|describe|context|scenario)\s*\(|def[[:space:]]+test_|func[[:space:]]+Test|class[[:space:]]+Test|beforeEach\(|afterEach\(|@pytest\.mark)' || true)"

  if [[ -n "$ADDED_ASSERTIONS" && -n "$REMOVED_ASSERTIONS" && -z "$STRUCTURAL_CHANGES" ]]; then
    ASSERTION_ONLY=true
  fi
fi

REASONS=()
if [[ "$PHASE" == "review" ]] && (( ${#TEST_FILES[@]} > 0 )) && (( ${#IMPL_FILES[@]} == 0 )) && [[ "$HAS_SPEC_CHANGE" == false ]]; then
  REASONS+=("test_files_changed_without_implementation_or_spec")
fi

if [[ "$ASSERTION_ONLY" == true && "$HAS_SPEC_CHANGE" == false ]]; then
  REASONS+=("assertion_value_changes_without_spec_contract_update")
fi

if (( ${#REASONS[@]} == 0 )); then
  if [[ -z "$MERGE_BASE" ]]; then
    echo "PASS:tdd_guardrail:phase=$PHASE:mode=$MODE:partial_validation_no_merge_base"
  else
    echo "PASS:tdd_guardrail:phase=$PHASE:mode=$MODE"
  fi
  exit 0
fi

REASON_STR="$(printf '%s' "${REASONS[0]}")"
for ((i=1; i<${#REASONS[@]}; i++)); do
  REASON_STR+=",${REASONS[$i]}"
done

if [[ "$MODE" == "strict" ]]; then
  echo "BLOCK:tdd_guardrail:phase=$PHASE:mode=$MODE:reasons=$REASON_STR"
  if (( ${#TEST_FILES[@]} > 0 )); then
    echo "Test files: ${TEST_FILES[*]}"
  fi
  if [[ "$HAS_SPEC_CHANGE" == false ]]; then
    echo "No spec/contract changes detected."
  fi
  exit 1
fi

echo "WARN:tdd_guardrail:phase=$PHASE:mode=$MODE:reasons=$REASON_STR"
if (( ${#TEST_FILES[@]} > 0 )); then
  echo "Test files: ${TEST_FILES[*]}"
fi
if [[ "$HAS_SPEC_CHANGE" == false ]]; then
  echo "No spec/contract changes detected. Document rationale or revert test edits."
fi
exit 0
