#!/usr/bin/env bash
# Purpose : Run the preflight stack before executing `/push`.
# Why     : Ensures developers run the full battery of checks prior to opening
#           a pull request, catching issues locally.
# How     : Loads common context and mode first, then sequentially invokes
#           format, lint, type, scope-aware tests, security, and branch-status
#           scripts, aggregating their output for review.
set -euo pipefail

# Load common.sh and feature paths first so mode is known before tests run.
COMMON_LOADED=false
if [ -f .gobuildme/scripts/bash/common.sh ]; then
  # shellcheck disable=SC1091
  source .gobuildme/scripts/bash/common.sh
  eval "$(get_feature_paths)"
  COMMON_LOADED=true
else
  echo "common.sh not found — feature-aware checks will be skipped"
fi

# Determine workflow mode for mode-specific gate behavior.
WORKFLOW_MODE="full"
if [ "$COMMON_LOADED" = true ] && [ -n "${FEATURE_DIR:-}" ]; then
  if [ -x .gobuildme/scripts/bash/get-feature-mode.sh ]; then
    DETECTED_MODE=$(.gobuildme/scripts/bash/get-feature-mode.sh --feature-dir "$FEATURE_DIR" 2>/dev/null || echo "full")
    case "$DETECTED_MODE" in
      full|lite|quickfix) WORKFLOW_MODE="$DETECTED_MODE" ;;
    esac
  fi
fi

normalize_gate_mode() {
  local value="$1"
  local default_value="$2"
  case "$value" in
    off|warn|block) echo "$value" ;;
    strict) echo "$default_value" ;;
    *) echo "$default_value" ;;
  esac
}

# Task completion gate (policy-driven via workflow_enforcement.task_completion_gate).
echo "== Task completion gate =="
TASK_GATE_MODE=$(read_workflow_enforcement_value "task_completion_gate" "block")
TASK_GATE_MODE=$(normalize_gate_mode "$TASK_GATE_MODE" "block")
if [ "$COMMON_LOADED" = true ] && [ -n "${FEATURE_DIR:-}" ]; then
  TASKS_FILE="$FEATURE_DIR/tasks.md"
  if [ -f "$TASKS_FILE" ]; then
    TOTAL_TASKS=$(grep -E -c '^- \[[ x]\]' "$TASKS_FILE" 2>/dev/null || echo 0)
    COMPLETED_TASKS=$(grep -E -c '^- \[x\]' "$TASKS_FILE" 2>/dev/null || echo 0)
    INCOMPLETE_TASKS=$(grep -E -c '^- \[ \]' "$TASKS_FILE" 2>/dev/null || echo 0)
    echo "Task summary: total=$TOTAL_TASKS completed=$COMPLETED_TASKS incomplete=$INCOMPLETE_TASKS mode=$TASK_GATE_MODE"
    if [ "$INCOMPLETE_TASKS" -gt 0 ]; then
      echo "Incomplete tasks:"
      grep -E '^- \[ \]' "$TASKS_FILE" | sed 's/^/  - /'
      case "$TASK_GATE_MODE" in
        block)
          echo "ERROR: Ready-to-push blocked by task_completion_gate=block ($INCOMPLETE_TASKS incomplete task(s))."
          exit 1
          ;;
        warn)
          echo "WARNING: task_completion_gate=warn ($INCOMPLETE_TASKS incomplete task(s)); continuing."
          ;;
        off)
          echo "INFO: task_completion_gate=off ($INCOMPLETE_TASKS incomplete task(s)); continuing."
          ;;
      esac
    else
      echo "Task completion gate passed."
    fi
  else
    case "$TASK_GATE_MODE" in
      block)
        echo "ERROR: Task completion gate blocked: tasks.md not found at '$TASKS_FILE'."
        exit 1
        ;;
      warn)
        echo "WARNING: tasks.md not found at '$TASKS_FILE' (task_completion_gate=warn); continuing."
        ;;
      off)
        echo "INFO: tasks.md not found at '$TASKS_FILE' (task_completion_gate=off); continuing."
        ;;
    esac
  fi
else
  echo "Skipped (feature context unavailable)"
fi

echo "== Pre-commit: format =="; .gobuildme/scripts/bash/run-format.sh || true

# Code quality gate (lint + type-check) — driven by workflow_enforcement.code_quality_gate.
CODE_QUALITY_GATE=$(read_workflow_enforcement_value "code_quality_gate" "warn")
echo "== Code quality gate (code_quality_gate=$CODE_QUALITY_GATE) =="
if [ "$CODE_QUALITY_GATE" = "off" ]; then
  echo "Skipped (code_quality_gate=off)"
else
  _CQ_FAILED=false
  _CQ_RAN=false
  echo "== Lint =="
  if [ -x .gobuildme/scripts/bash/run-lint.sh ]; then
    _CQ_RAN=true
    set +e; .gobuildme/scripts/bash/run-lint.sh; _LINT_EXIT=$?; set -e
    if [ "$_LINT_EXIT" -ne 0 ]; then _CQ_FAILED=true; echo "Lint failed (exit $_LINT_EXIT)"; fi
  else
    echo "run-lint.sh not found — skipped"
  fi
  echo "== Type check =="
  if [ -x .gobuildme/scripts/bash/run-type-check.sh ]; then
    _CQ_RAN=true
    set +e; .gobuildme/scripts/bash/run-type-check.sh; _TC_EXIT=$?; set -e
    if [ "$_TC_EXIT" -ne 0 ]; then _CQ_FAILED=true; echo "Type check failed (exit $_TC_EXIT)"; fi
  else
    echo "run-type-check.sh not found — skipped"
  fi
  if [ "$_CQ_FAILED" = true ]; then
    if [ "$CODE_QUALITY_GATE" = "block" ]; then
      echo "ERROR: Code quality checks failed (code_quality_gate=block)."
      exit 1
    else
      echo "WARNING: Code quality checks failed (code_quality_gate=warn)."
    fi
  elif [ "$_CQ_RAN" = false ]; then
    if [ "$CODE_QUALITY_GATE" = "block" ]; then
      echo "ERROR: No lint/type-check scripts found (code_quality_gate=block). Install run-lint.sh and/or run-type-check.sh."
      exit 1
    else
      echo "WARNING: No lint/type-check scripts found — code quality checks skipped."
    fi
  else
    echo "Code quality checks passed."
  fi
fi

# Tests: scope-aware scoped-first strategy in full mode; full suite otherwise.
echo "== Tests =="
SCOPE_FILE=""
if [ "$COMMON_LOADED" = true ] && [ -n "${FEATURE_DIR:-}" ]; then
  SCOPE_FILE="$FEATURE_DIR/scope.json"
fi

# Risk threshold: number of allowed_files above which we escalate to full suite.
SCOPE_RISK_THRESHOLD=10

RAN_SCOPED_TESTS=false
SCOPED_TEST_EXIT=0
if [ "$WORKFLOW_MODE" = "full" ] && [ -n "$SCOPE_FILE" ] && [ -f "$SCOPE_FILE" ]; then
  # Parse allowed_files from scope.json
  ALLOWED_FILES=$(python3 -c '
import json, sys
try:
    d = json.load(open(sys.argv[1]))
    files = d.get("allowed_files", [])
    print("\n".join(files))
except Exception:
    pass
' "$SCOPE_FILE" 2>/dev/null || true)

  FILE_COUNT=0
  if [ -n "$ALLOWED_FILES" ]; then
    FILE_COUNT=$(echo "$ALLOWED_FILES" | wc -l | tr -d ' ')
  fi

  if [ -n "$ALLOWED_FILES" ] && [ "$FILE_COUNT" -lt "$SCOPE_RISK_THRESHOLD" ]; then
    echo "Full-mode scoped-first strategy: $FILE_COUNT file(s) in scope.json — running targeted tests."
    # Derive test paths: look for test files co-located with allowed source files.
    TEST_PATHS=""
    while IFS= read -r src_file; do
      [ -z "$src_file" ] && continue
      src_dir=$(dirname "$src_file")
      # Common test discovery: files matching test_*.py, *_test.py, *.test.ts, etc.
      related=$(find "$src_dir" -maxdepth 2 \( \
        -name "test_*.py" -o -name "*_test.py" \
        -o -name "*.test.ts" -o -name "*.spec.ts" \
        -o -name "*.test.js" -o -name "*.spec.js" \
        -o -name "*_test.go" \
      \) 2>/dev/null | tr '\n' ' ')
      TEST_PATHS="$TEST_PATHS $related"
    done <<EOF
$ALLOWED_FILES
EOF

    TEST_PATHS=$(echo "$TEST_PATHS" | tr ' ' '\n' | sort -u | tr '\n' ' ' | xargs)

    if [ -n "$TEST_PATHS" ]; then
      echo "Scoped test targets: $TEST_PATHS"
      set +e
      CONFIGURED_SCOPED_EXIT=4
      if type run_test_runner_contract >/dev/null 2>&1; then
        # shellcheck disable=SC2086
        run_test_runner_contract scoped $TEST_PATHS >/dev/null 2>&1
        CONFIGURED_SCOPED_EXIT=$?
      fi
      if [ "$CONFIGURED_SCOPED_EXIT" -eq 0 ]; then
        SCOPED_TEST_EXIT=0
        RAN_SCOPED_TESTS=true
      elif [ "$CONFIGURED_SCOPED_EXIT" -ne 3 ] && [ "$CONFIGURED_SCOPED_EXIT" -ne 4 ]; then
        SCOPED_TEST_EXIT=$CONFIGURED_SCOPED_EXIT
        RAN_SCOPED_TESTS=true
      fi
      SCOPED_PYTHON_CMD=""
      if [ "$RAN_SCOPED_TESTS" != true ] && [ -x ".venv/bin/python" ]; then
        SCOPED_PYTHON_CMD=".venv/bin/python"
      elif [ "$RAN_SCOPED_TESTS" != true ] && command -v python3 >/dev/null 2>&1; then
        SCOPED_PYTHON_CMD="python3"
      elif [ "$RAN_SCOPED_TESTS" != true ] && command -v python >/dev/null 2>&1; then
        SCOPED_PYTHON_CMD="python"
      fi

      # shellcheck disable=SC2086
      if [ "$RAN_SCOPED_TESTS" != true ] && [ -n "$SCOPED_PYTHON_CMD" ] && "$SCOPED_PYTHON_CMD" -m pytest --version >/dev/null 2>&1; then
        "$SCOPED_PYTHON_CMD" -m pytest $TEST_PATHS -q 2>&1
        SCOPED_TEST_EXIT=$?
        RAN_SCOPED_TESTS=true
      elif [ "$RAN_SCOPED_TESTS" != true ] && command -v go >/dev/null 2>&1 && echo "$TEST_PATHS" | grep -q '_test.go'; then
        go test $(echo "$TEST_PATHS" | xargs dirname | sort -u | xargs) 2>&1
        SCOPED_TEST_EXIT=$?
        RAN_SCOPED_TESTS=true
      elif [ "$RAN_SCOPED_TESTS" != true ] && command -v npx >/dev/null 2>&1; then
        npx jest $TEST_PATHS --passWithNoTests 2>&1
        SCOPED_TEST_EXIT=$?
        RAN_SCOPED_TESTS=true
      elif [ "$RAN_SCOPED_TESTS" != true ]; then
        echo "No supported scoped test runner found — falling back to full suite."
      fi
      set -e
    else
      echo "No co-located test files found for scoped files — falling back to full suite."
    fi
  else
    echo "Scope has $FILE_COUNT file(s) — risk threshold ($SCOPE_RISK_THRESHOLD) exceeded or scope empty, running full suite."
  fi
fi

if [ "$RAN_SCOPED_TESTS" = true ] && [ "$SCOPED_TEST_EXIT" -eq 0 ]; then
  echo "✅ Scoped tests passed — full suite skipped (scope-first strategy)."
else
  if [ "$RAN_SCOPED_TESTS" = true ] && [ "$SCOPED_TEST_EXIT" -ne 0 ]; then
    echo "⚠️  Scoped tests failed (exit=$SCOPED_TEST_EXIT) — escalating to full suite."
  fi
  set +e
  .gobuildme/scripts/bash/run-tests.sh
  FULL_TEST_EXIT=$?
  set -e
  if [ "$FULL_TEST_EXIT" -ne 0 ]; then
    echo "ERROR: Full test suite failed (exit=$FULL_TEST_EXIT)."
    exit 1
  fi
fi

# Coverage gate (policy-driven via workflow_enforcement.coverage_gate_mode).
echo "== Coverage gate =="
COVERAGE_GATE_MODE=$(read_workflow_enforcement_value "coverage_gate_mode" "warn")
case "$COVERAGE_GATE_MODE" in
  off|warn|strict)
    ;;
  *)
    COVERAGE_GATE_MODE="warn"
    ;;
esac
if [ "$COVERAGE_GATE_MODE" = "off" ]; then
  echo "Coverage gate disabled (coverage_gate_mode=off)."
else
  COVERAGE_SCRIPT=".gobuildme/scripts/bash/validate-coverage.sh"
  if [ -x "$COVERAGE_SCRIPT" ]; then
    set +e
    "$COVERAGE_SCRIPT"
    COVERAGE_EXIT=$?
    set -e
    if [ "$COVERAGE_EXIT" -ne 0 ]; then
      case "$COVERAGE_GATE_MODE" in
        strict)
          echo "ERROR: Coverage validation failed (coverage_gate_mode=strict)."
          exit 1
          ;;
        warn)
          echo "WARNING: Coverage validation failed (coverage_gate_mode=warn); continuing."
          ;;
      esac
    fi
  else
    case "$COVERAGE_GATE_MODE" in
      strict)
        echo "ERROR: Coverage script missing at '$COVERAGE_SCRIPT' (coverage_gate_mode=strict)."
        exit 1
        ;;
      warn)
        echo "WARNING: Coverage script missing at '$COVERAGE_SCRIPT' (coverage_gate_mode=warn)."
        ;;
    esac
  fi
fi

echo "== Security =="; .gobuildme/scripts/bash/security-scan.sh || true
echo "== Branch status =="; .gobuildme/scripts/bash/branch-status.sh || true

# Clean delivery history gate (WIP/progress/fixup classifier).
echo "== Delivery history cleanliness =="
HISTORY_GATE_EXIT=0
HISTORY_GATE_OUTPUT=""
HISTORY_GATE_STATUS="unknown"
if command -v gobuildme >/dev/null 2>&1; then
  set +e
  HISTORY_GATE_OUTPUT=$(gobuildme harness clean-delivery-history --check-only --base-branch auto --json 2>&1)
  HISTORY_GATE_EXIT=$?
  set -e
elif [ -x .gobuildme/scripts/bash/gbm-harness.sh ]; then
  set +e
  HISTORY_GATE_OUTPUT=$(.gobuildme/scripts/bash/gbm-harness.sh clean-delivery-history --check-only --base-branch auto --json 2>&1)
  HISTORY_GATE_EXIT=$?
  set -e
else
  echo "Harness CLI unavailable - skipping clean-history gate"
  HISTORY_GATE_EXIT=0
fi

if [ -n "$HISTORY_GATE_OUTPUT" ]; then
  HISTORY_GATE_STATUS=$(printf '%s' "$HISTORY_GATE_OUTPUT" | python3 -c '
import json,sys
raw=sys.stdin.read().strip()
try:
    print(json.loads(raw).get("status","unknown"))
except Exception:
    print("unknown")
' 2>/dev/null || echo "unknown")
fi

if [ -n "$HISTORY_GATE_OUTPUT" ]; then
  echo "$HISTORY_GATE_OUTPUT"
fi

if [ "$HISTORY_GATE_EXIT" -ne 0 ]; then
  if [ "$HISTORY_GATE_STATUS" = "dirty" ]; then
    case "$WORKFLOW_MODE" in
      full)
        echo "ERROR: Dirty delivery history detected in full mode."
        echo "Run 'gobuildme harness clean-delivery-history --non-interactive' or clean commits manually."
        exit 1
        ;;
      lite)
        echo "ERROR: Dirty delivery history detected in lite mode."
        echo "Run 'gobuildme harness clean-delivery-history --non-interactive' or clean commits manually."
        exit 1
        ;;
      quickfix)
        echo "INFO: Dirty delivery history detected (quickfix mode advisory only)."
        ;;
    esac
  else
    case "$WORKFLOW_MODE" in
      full)
        echo "ERROR: Clean-history gate failed (status=$HISTORY_GATE_STATUS)."
        exit 1
        ;;
      lite)
        echo "ERROR: Clean-history gate failed (status=$HISTORY_GATE_STATUS)."
        exit 1
        ;;
      quickfix)
        echo "INFO: Clean-history gate execution failed (status=$HISTORY_GATE_STATUS)."
        ;;
    esac
  fi
fi

# Worktree/task branch completeness gate (full/lite block, quickfix advisory).
echo "== Task worktree completeness =="
ACTIVE_TASK_BRANCHES=$(git for-each-ref --format='%(refname:short)' refs/heads/gbm/task/ 2>/dev/null || true)
if [ -n "$ACTIVE_TASK_BRANCHES" ]; then
  echo "Detected pending task branches:"
  echo "$ACTIVE_TASK_BRANCHES" | sed 's/^/  - /'
  case "$WORKFLOW_MODE" in
    full)
      echo "ERROR: Pending gbm/task/* branches must be integrated or cleaned before push."
      exit 1
      ;;
    lite)
      echo "ERROR: Pending gbm/task/* branches must be integrated or cleaned before push."
      exit 1
      ;;
    quickfix)
      echo "INFO: Pending gbm/task/* branches detected (quickfix advisory only)."
      ;;
  esac
else
  echo "No pending gbm/task/* branches detected."
fi

# Harness finalization commit gate (full and lite modes).
echo "== Harness finalization state =="
if { [ "$WORKFLOW_MODE" = "full" ] || [ "$WORKFLOW_MODE" = "lite" ]; } && [ "$COMMON_LOADED" = true ] && [ -n "${CURRENT_BRANCH:-}" ]; then
  FINALIZATION_EXIT=0
  FINALIZATION_OUTPUT=""
  if command -v gobuildme >/dev/null 2>&1; then
    set +e
    FINALIZATION_OUTPUT=$(gobuildme harness finalize-delivery "$CURRENT_BRANCH" --check-only --json 2>&1)
    FINALIZATION_EXIT=$?
    set -e
  elif [ -x .gobuildme/scripts/bash/gbm-harness.sh ]; then
    set +e
    FINALIZATION_OUTPUT=$(.gobuildme/scripts/bash/gbm-harness.sh finalize-delivery "$CURRENT_BRANCH" --check-only --json 2>&1)
    FINALIZATION_EXIT=$?
    set -e
  else
    echo "Harness CLI unavailable - skipping finalization gate"
    FINALIZATION_EXIT=0
  fi

  if [ -n "$FINALIZATION_OUTPUT" ]; then
    echo "$FINALIZATION_OUTPUT"
  fi

  if [ "$FINALIZATION_EXIT" -ne 0 ]; then
    echo "ERROR: Harness finalization commit is missing or stale."
    echo "Run 'gobuildme harness finalize-delivery $CURRENT_BRANCH --auto-commit' and retry push."
    exit 1
  fi
else
  case "$WORKFLOW_MODE" in
    lite) echo "Skipped in lite mode (feature context unavailable)." ;;
    quickfix) echo "Skipped in quickfix mode (advisory workflow)." ;;
    *) echo "Skipped (feature context unavailable)." ;;
  esac
fi

# Slice scope consistency validation — advisory in full/lite, skipped for quickfix.
echo "== Slice scope validation =="
if [ "$COMMON_LOADED" = true ]; then
  case "$WORKFLOW_MODE" in
    quickfix)
      echo "  Skipped ($WORKFLOW_MODE mode — PR slicing is quickfix advisory only)"
      ;;
    *)
      if [ -f "${FEATURE_DIR:-}/scope.json" ]; then
        if [ -f .gobuildme/scripts/bash/validate-slice-consistency.sh ]; then
          set +e
          VALIDATION_OUTPUT=$(.gobuildme/scripts/bash/validate-slice-consistency.sh --feature "${CURRENT_BRANCH:-$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo "")}" 2>&1)
          set -e
          echo "$VALIDATION_OUTPUT"

          if echo "$VALIDATION_OUTPUT" | grep -qi 'violation\|WARN\|out.of.scope'; then
            echo "WARNING: Slice scope violations detected (advisory only)."
          else
            echo "Scope consistency check passed."
          fi
        else
          echo "Slice validation script not found — skipping"
        fi
      else
        echo "No scope.json found — slice validation skipped (standalone feature or not yet refined)"
      fi
      ;;
  esac
else
  echo "Skipped (common.sh not loaded)"
fi

# Advisory PRD presence (non-blocking)
echo "== PRD status =="
if [ "$COMMON_LOADED" = true ]; then
  if [ -f "$PRD" ]; then
    echo "PRD found: $PRD"
  else
    echo "PRD not found for current feature ($FEATURE_DIR) — optional unless changing user behavior/commitments."
  fi
else
  echo "Skipped (common.sh not loaded)"
fi

# Architecture lifecycle gate chain (validation + freshness, mode-aware severity).
# Honors workflow_enforcement.architecture_gate_mode (off|warn|block, default warn).
echo "== Architecture gate chain =="

ARCH_GATE_MODE=$(read_workflow_enforcement_value "architecture_gate_mode" "warn")
ARCH_GATE_VALIDATION="skipped"
ARCH_GATE_FRESHNESS="skipped"
ARCH_GATE_OVERALL="pass"

if [ "$ARCH_GATE_MODE" = "off" ]; then
  echo "Skipped (architecture_gate_mode=off)"
elif [ "$COMMON_LOADED" = true ]; then
  GBM_ROOT_PUSH=$(get_gobuildme_root 2>/dev/null || echo "")
  ARCH_DIRS=""
  if [ -n "$GBM_ROOT_PUSH" ]; then
    ARCH_DIRS=$(find "$GBM_ROOT_PUSH/.gobuildme/docs/technical/architecture" -name "*.md" 2>/dev/null | head -1 || echo "")
  fi

  # Step 1: Architecture validation — run validator when available, else fallback to docs presence.
  ARCH_VALIDATE_SCRIPT=".gobuildme/scripts/bash/validate-architecture.sh"
  if [ -x "$ARCH_VALIDATE_SCRIPT" ]; then
    set +e
    ARCH_VALIDATE_OUTPUT=$("$ARCH_VALIDATE_SCRIPT" 2>&1)
    ARCH_VALIDATE_EXIT=$?
    set -e
    echo "$ARCH_VALIDATE_OUTPUT"
    if [ "$ARCH_VALIDATE_EXIT" -eq 0 ]; then
      ARCH_GATE_VALIDATION="pass"
    else
      ARCH_GATE_VALIDATION="fail"
      if [ "$ARCH_GATE_MODE" = "block" ]; then
        ARCH_GATE_OVERALL="fail"
      else
        ARCH_GATE_OVERALL="warn"
      fi
    fi
  elif [ -n "$ARCH_DIRS" ]; then
    echo "  validation: architecture docs present (fallback: validator script missing)"
    ARCH_GATE_VALIDATION="pass"
  else
    echo "  validation: no architecture docs found"
    ARCH_GATE_VALIDATION="fail"
    if [ "$ARCH_GATE_MODE" = "block" ]; then
      ARCH_GATE_OVERALL="fail"
    else
      ARCH_GATE_OVERALL="warn"
    fi
  fi

  # Step 2: Architecture freshness — run freshness script if available.
  if [ -f .gobuildme/scripts/bash/check-architecture-freshness.sh ]; then
    set +e
    ARCH_FRESHNESS_OUTPUT=$(.gobuildme/scripts/bash/check-architecture-freshness.sh 2>&1)
    ARCH_FRESHNESS_EXIT=$?
    set -e
    echo "$ARCH_FRESHNESS_OUTPUT"
    if [ "$ARCH_FRESHNESS_EXIT" -eq 0 ]; then
      # Distinguish CURRENT (genuine pass) from UNKNOWN (no baseline — exits 0 by default).
      if echo "$ARCH_FRESHNESS_OUTPUT" | grep -q "^UNKNOWN:"; then
        ARCH_FRESHNESS_REASON=$(echo "$ARCH_FRESHNESS_OUTPUT" | grep "^UNKNOWN:" | head -1 | cut -d: -f2-)
        if architecture_baseline_required "$REPO_ROOT"; then
          echo "  ⚠️  Architecture freshness: UNKNOWN ($ARCH_FRESHNESS_REASON)"
          echo "     Run /gbm.architecture to establish a freshness baseline."
          ARCH_GATE_FRESHNESS="unknown"
          if [ "$ARCH_GATE_OVERALL" != "fail" ]; then ARCH_GATE_OVERALL="warn"; fi
        else
          echo "  ✓ Architecture freshness: deferred for greenfield repo without source/manifests"
          ARCH_GATE_FRESHNESS="skipped"
        fi
      else
        ARCH_GATE_FRESHNESS="pass"
      fi
    else
      ARCH_GATE_FRESHNESS="fail"
      if [ "$ARCH_GATE_MODE" = "block" ]; then
        ARCH_GATE_OVERALL="fail"
      else
        echo "WARNING: Architecture freshness check failed (architecture_gate_mode=$ARCH_GATE_MODE)."
        if [ "$ARCH_GATE_OVERALL" != "fail" ]; then ARCH_GATE_OVERALL="warn"; fi
      fi
    fi
  else
    echo "  freshness: check-architecture-freshness.sh not found — skipped"
    ARCH_GATE_FRESHNESS="skipped"
  fi
else
  echo "  Skipped (common.sh not loaded)"
fi

# Emit architecture gate telemetry event (fire-and-forget; stage=push).
if [ "$COMMON_LOADED" = true ]; then
  _arch_event_data=$(python3 -c "
import json, sys
print(json.dumps({
    'stage': 'push',
    'validation': sys.argv[1],
    'freshness': sys.argv[2],
    'overall': sys.argv[3],
    'workflow_mode': sys.argv[4],
}))" "$ARCH_GATE_VALIDATION" "$ARCH_GATE_FRESHNESS" "$ARCH_GATE_OVERALL" "${WORKFLOW_MODE:-unknown}" 2>/dev/null || echo "{}")
  .gobuildme/scripts/bash/get-telemetry-context.sh \
    --track-event \
    --event-type "arch_gate" \
    --event-data "$_arch_event_data" \
    --quiet 2>/dev/null || true
fi

if [ "$ARCH_GATE_OVERALL" = "fail" ]; then
  echo "ERROR: Architecture gate failed (mode: $WORKFLOW_MODE). Fix validation/freshness issues before pushing."
  exit 1
fi

# Multi-root ambiguity advisory (non-blocking — informational only).
echo "== Root ambiguity check =="
if [ "$COMMON_LOADED" = true ]; then
  if type get_gobuildme_root >/dev/null 2>&1; then
    # Bash implementation of multi-root detection
    ROOT_COUNT=0
    SEARCH_DIR="$(pwd)"
    while [ "$SEARCH_DIR" != "/" ]; do
      if [ -f "$SEARCH_DIR/.gobuildme/manifest.json" ]; then
        ROOT_COUNT=$((ROOT_COUNT + 1))
      fi
      SEARCH_DIR="$(dirname "$SEARCH_DIR")"
    done
    if [ "$ROOT_COUNT" -gt 1 ]; then
      echo "⚠️  Root ambiguity: $ROOT_COUNT candidate .gobuildme/ roots detected."
      echo "   Set GOBUILDME_TARGET_ROOT or GOBUILDME_WORKSPACE_ROOT to suppress this warning."
    else
      echo "No root ambiguity detected."
    fi
  else
    echo "Skipped (common.sh helpers unavailable)"
  fi
else
  echo "Skipped (common.sh not loaded)"
fi

# Surface drift check — ensures command files match the installed template set.
echo "== Command surface drift =="
SURFACE_DRIFT_EXIT=0
if [ -x .gobuildme/scripts/bash/check-surface-drift.sh ]; then
  set +e
  .gobuildme/scripts/bash/check-surface-drift.sh --project-root "$(pwd)"
  SURFACE_DRIFT_EXIT=$?
  set -e
  if [ "$SURFACE_DRIFT_EXIT" -ne 0 ]; then
    case "$WORKFLOW_MODE" in
      full)
        echo "ERROR: Surface drift detected in full mode — run 'gobuildme upgrade' to restore missing command files."
        exit 1
        ;;
      lite)
        echo "ERROR: Surface drift detected in lite mode — run 'gobuildme upgrade' to restore missing command files."
        exit 1
        ;;
      quickfix)
        echo "INFO: Surface drift detected (quickfix mode advisory only)."
        ;;
    esac
  fi
else
  echo "Skipped (check-surface-drift.sh not found)"
fi

# Command↔skill drift check — validates mode/persona-required skill bindings.
echo "== Command↔skill drift =="
SKILL_DRIFT_EXIT=0
if [ -x .gobuildme/scripts/bash/check-command-skill-drift.sh ]; then
  set +e
  if [ -n "${FEATURE_DIR:-}" ]; then
    .gobuildme/scripts/bash/check-command-skill-drift.sh --project-root "$(pwd)" --feature-dir "$FEATURE_DIR" --mode "$WORKFLOW_MODE"
  else
    .gobuildme/scripts/bash/check-command-skill-drift.sh --project-root "$(pwd)" --mode "$WORKFLOW_MODE"
  fi
  SKILL_DRIFT_EXIT=$?
  set -e
  if [ "$SKILL_DRIFT_EXIT" -ne 0 ]; then
    case "$WORKFLOW_MODE" in
      full)
        echo "ERROR: Required command↔skill bindings are missing/stale in full mode."
        echo "Install missing skills or run 'gobuildme upgrade --templates' and retry."
        exit 1
        ;;
      lite)
        echo "ERROR: Required command↔skill bindings are missing/stale in lite mode."
        echo "Install missing skills or run 'gobuildme upgrade --templates' and retry."
        exit 1
        ;;
      quickfix)
        echo "INFO: Command↔skill drift detected (quickfix advisory only)."
        ;;
    esac
  fi
else
  echo "Skipped (check-command-skill-drift.sh not found)"
fi

# Evidence gate — ensures passed verification items have verification_evidence (policy-driven).
echo "== Evidence coverage gate =="
EVIDENCE_GATE=$(read_workflow_enforcement_value "evidence_gate" "warn")
if [ "$EVIDENCE_GATE" = "off" ]; then
  echo "Skipped (evidence_gate=off)"
else
_FEATURE_SLUG="${CURRENT_BRANCH:-$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo "unknown")}"
_SAFE_FEATURE_SLUG="${_FEATURE_SLUG//[^A-Za-z0-9_.-]/_}"
_EVIDENCE_TMP=$(mktemp "/tmp/gbm_evidence_${_SAFE_FEATURE_SLUG}_XXXXXX.json")
trap 'rm -f "${_EVIDENCE_TMP:-}"' EXIT

_EVIDENCE_EXIT=0
set +e
if command -v gobuildme >/dev/null 2>&1; then
  gobuildme harness verify-status "$_FEATURE_SLUG" --evidence-check --json > "$_EVIDENCE_TMP" 2>/dev/null
  _EVIDENCE_EXIT=$?
elif [ -x .gobuildme/scripts/bash/gbm-harness.sh ]; then
  .gobuildme/scripts/bash/gbm-harness.sh verify-status "$_FEATURE_SLUG" --evidence-check --json > "$_EVIDENCE_TMP" 2>/dev/null
  _EVIDENCE_EXIT=$?
else
  _EVIDENCE_EXIT=3
fi
set -e

if [ "$_EVIDENCE_EXIT" -eq 0 ]; then
  echo "Evidence coverage check passed — all passed verification item(s) have verification_evidence."
elif [ "$_EVIDENCE_EXIT" -eq 2 ]; then
  _UNCOVERED=$(python3 -c "import json; print(json.load(open('$_EVIDENCE_TMP'))['count'])" 2>/dev/null || echo "?")
  if [ "$EVIDENCE_GATE" = "block" ]; then
    echo "ERROR: $_UNCOVERED passed verification item(s) missing verification_evidence (evidence_gate=block)."
    echo "Add verification_evidence to each passed verification item in verification-matrix.json, or set evidence_gate: warn."
    rm -f "${_EVIDENCE_TMP:-}"
    exit 1
  else
    echo "WARNING: $_UNCOVERED passed verification item(s) missing verification_evidence (evidence_gate=warn)."
    echo "Add verification_evidence to each passed verification item in verification-matrix.json."
  fi
elif [ "$_EVIDENCE_EXIT" -eq 3 ]; then
  if [ "$EVIDENCE_GATE" = "block" ]; then
    echo "ERROR: Evidence check unavailable (no gobuildme CLI / wrapper found) and evidence_gate=block."
    rm -f "${_EVIDENCE_TMP:-}"
    exit 1
  else
    echo "WARNING: Evidence check unavailable (no gobuildme CLI / wrapper) — proceeding (evidence_gate=warn)."
  fi
else
  if [ "$EVIDENCE_GATE" = "block" ]; then
    echo "ERROR: Evidence check failed (evidence_gate=block). Fix CLI/wrapper setup or set evidence_gate: warn."
    rm -f "${_EVIDENCE_TMP:-}"
    exit 1
  else
    echo "WARNING: Evidence check failed or unavailable — proceeding (evidence_gate=warn)."
  fi
fi
rm -f "${_EVIDENCE_TMP:-}"
fi  # end: evidence_gate != off

# Proof-of-truth gate — ensures proof-required verification items have passing proofs or valid waivers.
echo "== Proof-of-truth gate =="
PROOF_OF_TRUTH_GATE=$(read_workflow_enforcement_value "proof_of_truth_gate" "warn")
PROOF_OF_TRUTH_GATE=$(normalize_gate_mode "$PROOF_OF_TRUTH_GATE" "warn")
if [ "$PROOF_OF_TRUTH_GATE" = "off" ]; then
  echo "Skipped (proof_of_truth_gate=off)"
elif [ "$WORKFLOW_MODE" = "quickfix" ]; then
  echo "Skipped (quickfix mode — proof-of-truth is full-mode only)"
else
  _PROOF_EXIT=0
  set +e
  if command -v gobuildme >/dev/null 2>&1; then
    _PROOF_OUTPUT=$(gobuildme governance run --gate proof_of_truth_gate --json \
      --feature "${_FEATURE_SLUG:-}" --workflow-mode "$WORKFLOW_MODE" 2>&1)
    _PROOF_EXIT=$?
  else
    echo "INFO: gobuildme CLI not available — proof-of-truth gate skipped."
    _PROOF_EXIT=0
  fi
  set -e

  if [ "$_PROOF_EXIT" -ne 0 ]; then
    case "$PROOF_OF_TRUTH_GATE" in
      block)
        echo "ERROR: Proof-of-truth gate failed (proof_of_truth_gate=block)."
        echo "Ensure all proof-required verification items have passing proofs or valid waivers."
        if [ -n "${_PROOF_OUTPUT:-}" ]; then echo "$_PROOF_OUTPUT"; fi
        exit 1
        ;;
      warn)
        echo "WARNING: Proof-of-truth gate failed (proof_of_truth_gate=warn)."
        if [ -n "${_PROOF_OUTPUT:-}" ]; then echo "$_PROOF_OUTPUT"; fi
        ;;
    esac
  else
    echo "Proof-of-truth gate passed."
  fi
fi

# Runtime reality gate — ensures declared executable end-state suites produced
# current-HEAD runtime proof before review/push can claim success.
echo "== Runtime reality gate =="
RUNTIME_REALITY_GATE=$(read_workflow_enforcement_value "runtime_reality_gate_mode" "warn")
RUNTIME_REALITY_GATE=$(normalize_gate_mode "$RUNTIME_REALITY_GATE" "warn")
if [ "$RUNTIME_REALITY_GATE" = "off" ]; then
  echo "Skipped (runtime_reality_gate_mode=off)"
elif [ "$WORKFLOW_MODE" = "quickfix" ]; then
  echo "Skipped (quickfix mode — runtime reality is full/lite only)"
else
  _RUNTIME_EXIT=0
  set +e
  if command -v gobuildme >/dev/null 2>&1; then
    _RUNTIME_OUTPUT=$(gobuildme governance run --gate runtime_reality_gate_mode --json \
      --feature "${_FEATURE_SLUG:-}" --workflow-mode "$WORKFLOW_MODE" 2>&1)
    _RUNTIME_EXIT=$?
  else
    echo "INFO: gobuildme CLI not available — runtime reality gate skipped."
    _RUNTIME_EXIT=0
  fi
  set -e

  if [ "$_RUNTIME_EXIT" -ne 0 ]; then
    case "$RUNTIME_REALITY_GATE" in
      block)
        echo "ERROR: Runtime reality gate failed (runtime_reality_gate_mode=block)."
        echo "Ensure validation/runtime-reality.json exists and proves every declared executable end-state suite for the current HEAD."
        if [ -n "${_RUNTIME_OUTPUT:-}" ]; then echo "$_RUNTIME_OUTPUT"; fi
        exit 1
        ;;
      warn)
        echo "WARNING: Runtime reality gate failed (runtime_reality_gate_mode=warn)."
        if [ -n "${_RUNTIME_OUTPUT:-}" ]; then echo "$_RUNTIME_OUTPUT"; fi
        ;;
    esac
  else
    echo "Runtime reality gate passed."
  fi
fi

echo "== Policy compliance gate =="
if command -v gobuildme >/dev/null 2>&1; then
  set +e
  _POLICY_OUTPUT=$(gobuildme policies validate --json 2>/dev/null)
  _POLICY_EXIT=$?
  set -e
  if [ "$_POLICY_EXIT" -eq 0 ]; then
    echo "Policy compliance check passed."
  elif [ "$_POLICY_EXIT" -eq 1 ]; then
    _VERDICT=$(echo "$_POLICY_OUTPUT" | python3 -c "import json,sys; print(json.load(sys.stdin).get('verdict','UNKNOWN'))" 2>/dev/null || echo "UNKNOWN")
    if [ "$_VERDICT" = "NON_COMPLIANT" ]; then
      echo "ERROR: Policy compliance check failed (NON_COMPLIANT). Resolve block-enforcement violations before pushing."
      echo "Run: gobuildme policies validate"
      exit 1
    else
      echo "WARNING: Policy compliance issues detected ($_VERDICT). Review with: gobuildme policies validate"
    fi
  else
    echo "Policy compliance check unavailable — proceeding."
  fi
else
  echo "Skipped (gobuildme CLI not available)"
fi

# ---------------------------------------------------------------------------
# Governance runner — canonical gate evaluation (single source of truth).
#
# The inline gate checks above (task_completion, code_quality, coverage,
# evidence, architecture, policy) duplicate logic that now lives in the
# Python governance runner.  They are kept for backward-compatibility with
# environments that lack the gobuildme CLI.  When the CLI is available, the
# governance runner provides an authoritative second opinion and will block
# if any gate with a Python evaluator fails in blocking mode.
#
# TODO(future): Migrate inline gate sections above to rely solely on the
# governance runner output, removing the duplicated shell logic.
# ---------------------------------------------------------------------------
echo "== Governance runner (canonical gate evaluation) =="
_GOV_EXIT=0
if command -v gobuildme >/dev/null 2>&1; then
  _GOV_FEATURE="${_FEATURE_SLUG:-${CURRENT_BRANCH:-$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo "")}}"
  _GOV_CMD=(gobuildme governance run --json)
  if [ -n "$_GOV_FEATURE" ]; then
    _GOV_CMD+=(--feature "$_GOV_FEATURE")
  fi
  if [ -n "$WORKFLOW_MODE" ]; then
    _GOV_CMD+=(--workflow-mode "$WORKFLOW_MODE")
  fi

  set +e
  _GOV_OUTPUT=$("${_GOV_CMD[@]}" 2>&1)
  _GOV_EXIT=$?
  set -e

  if [ "$_GOV_EXIT" -ne 0 ] && [ -z "$_GOV_OUTPUT" ]; then
    echo "ERROR: Governance runner execution failed without diagnostic output."
    exit 1
  fi

  if [ -n "$_GOV_OUTPUT" ]; then
    echo "$_GOV_OUTPUT"
    # Extract blocking count for reporting.
    _GOV_BLOCKING=$(printf '%s' "$_GOV_OUTPUT" | python3 -c '
import json, sys
try:
    d = json.loads(sys.stdin.read().strip())
    print(d.get("blocking_count", 0))
except Exception:
    print("?")
' 2>/dev/null || echo "?")
    if [ "$_GOV_EXIT" -ne 0 ]; then
      echo "ERROR: Governance runner detected $_GOV_BLOCKING blocking gate failure(s)."
      echo "Run 'gobuildme governance run' for details."
      exit 1
    else
      echo "Governance runner passed (0 blocking failures)."
    fi
  else
    echo "WARNING: Governance runner produced no output — proceeding with inline gate results."
  fi
else
  echo "Skipped (gobuildme CLI not available — relying on inline gate checks above)"
fi

echo ""
echo "All checks executed. Review outputs above; if clean, you're ready to push."
