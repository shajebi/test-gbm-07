#!/usr/bin/env bash
# Purpose : Compute progress status and recommend next command for /gbm.resume.
# Why     : Replaces wasteful "Step 0: Orientation" that every command repeats.
# How     : Checks artifact existence, counts task completion (phase-aware),
#           determines next command via waterfall, outputs JSON.
#
# Usage:
#   resume-status.sh          # Returns JSON with progress and recommendation

set -euo pipefail

SCRIPT_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

# Helper: pipe lines to python3 for JSON-safe array encoding
json_array() {
  python3 -c 'import json,sys; print(json.dumps([l.rstrip("\n") for l in sys.stdin if l.strip()], ensure_ascii=True))'
}

# Helper: JSON-escape a string value
json_escape() {
  python3 -c 'import json,sys; print(json.dumps(sys.argv[1]))' "$1"
}

# Helper: convert a feature dir path to branch-form name
# Standalone: /path/specs/my-feature/ → my-feature
# Sliced:     /path/specs/epics/my-epic/my-slice/ → my-epic--my-slice
feature_dir_to_branch_name() {
  local dir="$1"
  local parent
  parent=$(basename "$(dirname "$dir")")
  local grandparent
  grandparent=$(basename "$(dirname "$(dirname "$dir")")")
  if [ "$grandparent" = "epics" ]; then
    # Sliced feature: epics/<epic>/<slice>/ → <epic>--<slice>
    printf '%s--%s' "$parent" "$(basename "$dir" | tr -d '/')"
  else
    basename "$dir" | tr -d '/'
  fi
}

# Read harness.progress_storage from config.yaml (defaults to ref; legacy manifest fallback).
read_progress_storage_mode() {
  local gbm_root="$1"
  local config_file="$gbm_root/.gobuildme/config.yaml"
  local manifest_file="$gbm_root/.gobuildme/manifest.json"
  if [ ! -f "$config_file" ] && [ ! -f "$manifest_file" ]; then
    echo "ref"
    return 0
  fi
  if [ -f "$config_file" ]; then
    local config_value
    config_value=$(awk '
      $0 ~ /^harness:[[:space:]]*$/ { in_section=1; next }
      in_section && $0 ~ /^[^[:space:]#][^:]*:/ { in_section=0 }
      in_section && $0 ~ /^[[:space:]]+progress_storage:[[:space:]]*/ {
        value=$0
        sub(/^[[:space:]]+progress_storage:[[:space:]]*/, "", value)
        gsub(/^[\"\047]|[\"\047]$/, "", value)
        print tolower(value)
        exit
      }
    ' "$config_file" 2>/dev/null | head -1)
    case "$config_value" in
      ref|delivery_branch)
        echo "$config_value"
        return 0
        ;;
    esac
  fi
  GBM_MANIFEST_FILE="$manifest_file" python3 -c "
	import json, os
	try:
	    manifest_file = os.environ.get('GBM_MANIFEST_FILE', '')
	    data = {}
	    if manifest_file and os.path.isfile(manifest_file):
	        with open(manifest_file, 'r', encoding='utf-8') as f:
	            loaded = json.load(f)
	        data = loaded if isinstance(loaded, dict) else {}
	    harness = data.get('harness', {}) if isinstance(data, dict) else {}
	    value = str(harness.get('progress_storage', 'ref')).strip().lower()
	    print(value if value in {'ref', 'delivery_branch'} else 'ref')
	except Exception:
	    print('ref')
	" 2>/dev/null || echo "ref"
}

checkpoint_value_from_content() {
  local key="$1"
  local content="$2"
  printf '%s\n' "$content" | awk -v key="$key" '
    index($0, key ":") == 1 {
      sub("^" key ":[[:space:]]*", "", $0)
      print
      exit
    }
  '
}

# Get GBM root and workspace root
GBM_ROOT=$(get_gobuildme_root)
WORKSPACE_ROOT=$(get_workspace_root)
BRANCH=$(get_current_branch)
MODE=$(get_mode)

# Check for protected branch — warn but continue (resume is read-only)
WARNING=""
AVAIL_FEATURES_JSON="[]"
IS_PROTECTED="false"
case "$BRANCH" in
  main|master|develop|dev|staging|production|prod)
    IS_PROTECTED="true"
    WARNING="On protected branch '$BRANCH'. Switch to a feature branch to resume work."
    # Include both standalone features and epic slices (branch-form names)
    AVAIL_FEATURES_JSON=$( (get_all_feature_dirs "$GBM_ROOT" 2>/dev/null || true) | while IFS= read -r d; do
      feature_dir_to_branch_name "$d"
    done | json_array)
    ;;
esac

# Resolve feature directory
FEATURE_DIR=$(get_feature_dir "$BRANCH")

# Check if feature directory exists
if [ ! -d "$FEATURE_DIR" ]; then
  # Output error JSON — include both standalone features and epic slices (branch-form names)
  AVAIL_FEATURES_JSON=$( (get_all_feature_dirs "$GBM_ROOT" 2>/dev/null || true) | while IFS= read -r d; do
    feature_dir_to_branch_name "$d"
  done | json_array)
  printf '{"error":"No feature directory found for branch %s. Run /gbm.request to start a new feature.","branch":"%s","gbm_root":"%s","workspace_root":"%s","available_features":%s}\n' \
    "$BRANCH" "$BRANCH" "$GBM_ROOT" "$WORKSPACE_ROOT" "$AVAIL_FEATURES_JSON"
  exit 0
fi

# Check workflow mode via shared resolver
WORKFLOW_MODE="full"
if [ -x "$SCRIPT_DIR/get-feature-mode.sh" ]; then
  DETECTED_MODE=$("$SCRIPT_DIR/get-feature-mode.sh" --feature-dir "$FEATURE_DIR" 2>/dev/null || echo "")
  case "$DETECTED_MODE" in
    lite|full|quickfix) WORKFLOW_MODE="$DETECTED_MODE" ;;
  esac
fi

FEATURE_SLUG=$(feature_dir_to_branch_name "$FEATURE_DIR")
GIT_ROOT=$(get_git_root 2>/dev/null || echo "")
PROGRESS_STORAGE=$(read_progress_storage_mode "$GBM_ROOT")
CHECKPOINT_AVAILABLE="false"
CHECKPOINT_SOURCE="none"
CHECKPOINT_TIMESTAMP=""
CHECKPOINT_COMMAND=""
CHECKPOINT_NEXT_CMD=""
CHECKPOINT_PERSONA=""

if [ "$PROGRESS_STORAGE" = "ref" ] && [ -n "$GIT_ROOT" ] && [ -n "$FEATURE_SLUG" ]; then
  CHECKPOINT_REF="refs/gbm/progress/$FEATURE_SLUG"
  if git -C "$GIT_ROOT" rev-parse --verify "${CHECKPOINT_REF}^{commit}" >/dev/null 2>&1; then
    CHECKPOINT_CONTENT=$(git -C "$GIT_ROOT" show "${CHECKPOINT_REF}:checkpoint.yaml" 2>/dev/null || echo "")
    if [ -n "$CHECKPOINT_CONTENT" ]; then
      CHECKPOINT_AVAILABLE="true"
      CHECKPOINT_SOURCE="progress_ref"
      CHECKPOINT_TIMESTAMP=$(checkpoint_value_from_content "timestamp" "$CHECKPOINT_CONTENT")
      CHECKPOINT_COMMAND=$(checkpoint_value_from_content "command" "$CHECKPOINT_CONTENT")
      CHECKPOINT_NEXT_CMD=$(checkpoint_value_from_content "next_command" "$CHECKPOINT_CONTENT")
      CHECKPOINT_PERSONA=$(checkpoint_value_from_content "persona" "$CHECKPOINT_CONTENT")
    fi
  fi
fi

if [ "$CHECKPOINT_AVAILABLE" != "true" ] && [ -f "$FEATURE_DIR/verification/checkpoint.yaml" ]; then
  CHECKPOINT_CONTENT=$(cat "$FEATURE_DIR/verification/checkpoint.yaml" 2>/dev/null || echo "")
  if [ -n "$CHECKPOINT_CONTENT" ]; then
    CHECKPOINT_AVAILABLE="true"
    CHECKPOINT_SOURCE="filesystem"
    CHECKPOINT_TIMESTAMP=$(checkpoint_value_from_content "timestamp" "$CHECKPOINT_CONTENT")
    CHECKPOINT_COMMAND=$(checkpoint_value_from_content "command" "$CHECKPOINT_CONTENT")
    CHECKPOINT_NEXT_CMD=$(checkpoint_value_from_content "next_command" "$CHECKPOINT_CONTENT")
    CHECKPOINT_PERSONA=$(checkpoint_value_from_content "persona" "$CHECKPOINT_CONTENT")
  fi
fi

RESUME_STATE_FILE="$FEATURE_DIR/verification/resume-state.json"
RESUME_STATE_LOADED="false"
RESUME_STATE_CURRENT_STAGE=""
RESUME_STATE_LAST_COMPLETED_STEP=""
RESUME_STATE_PHASE_OUTCOME=""
RESUME_STATE_BLOCKERS_JSON="[]"
RESUME_STATE_WARNINGS_JSON="[]"
CONTINUATION_PHASE=""
CONTINUATION_REASON=""
CONTINUATION_NEXT_CMD=""
CONTINUATION_ITEMS_JSON="[]"
if [ -f "$RESUME_STATE_FILE" ]; then
  RESUME_STATE_LOADED="true"
  RESUME_STATE_CURRENT_STAGE="$(python3 - "$RESUME_STATE_FILE" <<'PY' 2>/dev/null || echo ""
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
try:
    payload = json.loads(path.read_text(encoding="utf-8"))
except Exception:
    payload = {}
print(payload.get("current_stage") or "")
PY
)"
  RESUME_STATE_LAST_COMPLETED_STEP="$(python3 - "$RESUME_STATE_FILE" <<'PY' 2>/dev/null || echo ""
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
try:
    payload = json.loads(path.read_text(encoding="utf-8"))
except Exception:
    payload = {}
print(payload.get("last_completed_command") or "")
PY
)"
  RESUME_STATE_PHASE_OUTCOME="$(python3 - "$RESUME_STATE_FILE" <<'PY' 2>/dev/null || echo ""
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
try:
    payload = json.loads(path.read_text(encoding="utf-8"))
except Exception:
    payload = {}
print(payload.get("phase_outcome") or "")
PY
)"
  CONTINUATION_PHASE="$(python3 - "$RESUME_STATE_FILE" <<'PY' 2>/dev/null || echo ""
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
try:
    payload = json.loads(path.read_text(encoding="utf-8"))
except Exception:
    payload = {}
continuation = payload.get("continuation", {}) if isinstance(payload, dict) else {}
print(continuation.get("incomplete_phase") or "")
PY
)"
  CONTINUATION_REASON="$(python3 - "$RESUME_STATE_FILE" <<'PY' 2>/dev/null || echo ""
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
try:
    payload = json.loads(path.read_text(encoding="utf-8"))
except Exception:
    payload = {}
continuation = payload.get("continuation", {}) if isinstance(payload, dict) else {}
print(continuation.get("incomplete_reason") or "")
PY
)"
  CONTINUATION_NEXT_CMD="$(python3 - "$RESUME_STATE_FILE" <<'PY' 2>/dev/null || echo ""
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
try:
    payload = json.loads(path.read_text(encoding="utf-8"))
except Exception:
    payload = {}
continuation = payload.get("continuation", {}) if isinstance(payload, dict) else {}
print(continuation.get("mandatory_next_command") or payload.get("recommended_next_command") or "")
PY
)"
  CONTINUATION_ITEMS_JSON="$(python3 - "$RESUME_STATE_FILE" <<'PY' 2>/dev/null || echo "[]"
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
try:
    payload = json.loads(path.read_text(encoding="utf-8"))
except Exception:
    payload = {}
continuation = payload.get("continuation", {}) if isinstance(payload, dict) else {}
items = continuation.get("remaining_required_items") or []
if not isinstance(items, list):
    items = []
print(json.dumps([str(item).strip() for item in items if str(item).strip()], ensure_ascii=True))
PY
)"
  RESUME_STATE_BLOCKERS_JSON="$(python3 - "$RESUME_STATE_FILE" <<'PY' 2>/dev/null || echo "[]"
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
try:
    payload = json.loads(path.read_text(encoding="utf-8"))
except Exception:
    payload = {}
blockers = payload.get("blockers") or []
if not isinstance(blockers, list):
    blockers = []
print(json.dumps([str(item).strip() for item in blockers if str(item).strip()], ensure_ascii=True))
PY
)"
  RESUME_STATE_WARNINGS_JSON="$(python3 - "$RESUME_STATE_FILE" <<'PY' 2>/dev/null || echo "[]"
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
try:
    payload = json.loads(path.read_text(encoding="utf-8"))
except Exception:
    payload = {}
gate_summary = payload.get("gate_summary", {}) if isinstance(payload, dict) else {}
warnings = gate_summary.get("warnings") or []
if not isinstance(warnings, list):
    warnings = []
print(json.dumps([str(item).strip() for item in warnings if str(item).strip()], ensure_ascii=True))
PY
)"
fi

if [ "$RESUME_STATE_CURRENT_STAGE" = "tests" ]; then
  RESUME_STATE_CURRENT_STAGE="verify"
fi

# Artifact existence checks
TASKS="$FEATURE_DIR/tasks.md"
PROGRESS_FILE="$FEATURE_DIR/verification/gbm-progress.txt"
VERIFICATION_MATRIX="$FEATURE_DIR/verification/verification-matrix.json"

HAS_REQUEST="false";      [ -f "$FEATURE_DIR/request.md" ]      && HAS_REQUEST="true"
HAS_SPEC="false";         [ -f "$FEATURE_DIR/spec.md" ]        && HAS_SPEC="true"
HAS_PLAN="false";         [ -f "$FEATURE_DIR/plan.md" ]        && HAS_PLAN="true"
HAS_TASKS="false";        [ -f "$TASKS" ]                       && HAS_TASKS="true"
HAS_QUICKFIX_LOG="false"; [ -f "$FEATURE_DIR/quickfix-log.md" ] && HAS_QUICKFIX_LOG="true"
HAS_PROGRESS="false";     [ -f "$PROGRESS_FILE" ]               && HAS_PROGRESS="true"

# Task counting (bash 3.2 safe, excludes [~] removed tasks from totals)
TOTAL=0
COMPLETED=0
REMAINING=0
PERCENTAGE=0

if [ -f "$TASKS" ]; then
  TOTAL=$(grep -cE "^[[:space:]]*- \[[ xX]\]" "$TASKS" 2>/dev/null || true)
  TOTAL=${TOTAL:-0}
  COMPLETED=$(grep -cE "^[[:space:]]*- \[[xX]\]" "$TASKS" 2>/dev/null || true)
  COMPLETED=${COMPLETED:-0}
  REMAINING=$((TOTAL - COMPLETED))
  if [ "$TOTAL" -gt 0 ]; then
    PERCENTAGE=$((COMPLETED * 100 / TOTAL))
  fi
fi

# Phase-aware counting helpers
count_total() {
  local n
  n=$(grep -cE "^[[:space:]]*- \[[ xX]\][[:space:]]+${1}" "$TASKS" 2>/dev/null || true)
  echo "${n:-0}"
}
count_done() {
  local n
  n=$(grep -cE "^[[:space:]]*- \[[xX]\][[:space:]]+${1}" "$TASKS" 2>/dev/null || true)
  echo "${n:-0}"
}
rem_for() {
  if [ "$1" -gt "$2" ]; then echo $(($1 - $2)); else echo "0"; fi
}

# Phase patterns with label boundaries
BND="([.:)\\-]|[[:space:]]|$)"
PAT_P1="A[0-9]+${BND}"
PAT_P2="([1-3])${BND}"
PAT_P3="([4-5])${BND}"
PAT_P4="([6-9])${BND}"
PAT_P5="(1[0-2])${BND}"
PAT_P6="(1[3-4]|T0?2[2-4])${BND}"
PAT_P7="R[1-5]${BND}"
PAT_P8="T[1-3]${BND}"
PAT_P9="RV[1-4]${BND}"
PAT_P10="P[1-3]${BND}"

# Initialize phase counts
P1_T=0; P1_D=0; P1_R=0
P2_T=0; P2_D=0; P2_R=0
P3_T=0; P3_D=0; P3_R=0
P4_T=0; P4_D=0; P4_R=0
P5_T=0; P5_D=0; P5_R=0
P6_T=0; P6_D=0; P6_R=0
P7_T=0; P7_D=0; P7_R=0
P8_T=0; P8_D=0; P8_R=0
P9_T=0; P9_D=0; P9_R=0
P10_T=0; P10_D=0; P10_R=0

if [ -f "$TASKS" ] && [ "$WORKFLOW_MODE" = "full" ]; then
  P1_T=$(count_total "$PAT_P1");   P1_D=$(count_done "$PAT_P1");   P1_R=$(rem_for "$P1_T" "$P1_D")
  P2_T=$(count_total "$PAT_P2");   P2_D=$(count_done "$PAT_P2");   P2_R=$(rem_for "$P2_T" "$P2_D")
  P3_T=$(count_total "$PAT_P3");   P3_D=$(count_done "$PAT_P3");   P3_R=$(rem_for "$P3_T" "$P3_D")
  P4_T=$(count_total "$PAT_P4");   P4_D=$(count_done "$PAT_P4");   P4_R=$(rem_for "$P4_T" "$P4_D")
  P5_T=$(count_total "$PAT_P5");   P5_D=$(count_done "$PAT_P5");   P5_R=$(rem_for "$P5_T" "$P5_D")
  P6_T=$(count_total "$PAT_P6");   P6_D=$(count_done "$PAT_P6");   P6_R=$(rem_for "$P6_T" "$P6_D")
  P7_T=$(count_total "$PAT_P7");   P7_D=$(count_done "$PAT_P7");   P7_R=$(rem_for "$P7_T" "$P7_D")
  P8_T=$(count_total "$PAT_P8");   P8_D=$(count_done "$PAT_P8");   P8_R=$(rem_for "$P8_T" "$P8_D")
  P9_T=$(count_total "$PAT_P9");   P9_D=$(count_done "$PAT_P9");   P9_R=$(rem_for "$P9_T" "$P9_D")
  P10_T=$(count_total "$PAT_P10"); P10_D=$(count_done "$PAT_P10"); P10_R=$(rem_for "$P10_T" "$P10_D")
fi

# IMPL_REM = sum of Phases 2-7 remaining
IMPL_REM=$((P2_R + P3_R + P4_R + P5_R + P6_R + P7_R))

# Waterfall for next_command (mode-aware)
NEXT_CMD=""
LITE_STATE=""
case "$WORKFLOW_MODE" in
  lite)
    # lite.plan creates BOTH plan.md and tasks.md
    if [ ! -f "$FEATURE_DIR/request.md" ]; then
      NEXT_CMD="/gbm.lite.request"
    elif [ ! -f "$FEATURE_DIR/plan.md" ] || [ ! -f "$TASKS" ] || [ "$TOTAL" -eq 0 ]; then
      NEXT_CMD="/gbm.lite.plan"
    elif [ "$REMAINING" -gt 0 ]; then
      NEXT_CMD="/gbm.lite.implement"
    else
      # All tasks done — determine pushed state before recommending
      if [ "$CHECKPOINT_COMMAND" = "gbm.lite.push" ]; then
        NEXT_CMD=""  # feature_pushed will be set true below
      elif [ "$CHECKPOINT_AVAILABLE" = "true" ]; then
        # Checkpoint exists with non-push command — not yet pushed
        NEXT_CMD="/gbm.lite.push"
      else
        # No checkpoint at all — ambiguous (delivery_branch or no harness)
        LITE_STATE="ambiguous_pushed"
        NEXT_CMD=""  # template handles ambiguous state with conditional guidance
      fi
    fi
    ;;
  quickfix)
    if [ ! -f "$FEATURE_DIR/request.md" ]; then
      NEXT_CMD="/gbm.quickfix"
    elif [ -f "$FEATURE_DIR/quickfix-log.md" ]; then
      NEXT_CMD=""
    else
      NEXT_CMD="/gbm.quickfix"
    fi
    ;;
  full|*)
    if [ ! -f "$FEATURE_DIR/request.md" ]; then
      NEXT_CMD="/gbm.request"
    elif [ ! -f "$FEATURE_DIR/spec.md" ]; then
      NEXT_CMD="/gbm.specify"
    elif grep -q 'artifact_type' "$FEATURE_DIR/spec.md" 2>/dev/null && ! grep -q 'artifact_type.*specify' "$FEATURE_DIR/spec.md" 2>/dev/null; then
      # spec.md has artifact_type but NOT specify — still a minimal prospective artifact
      # Handles bare (spec), quoted ("spec"), and single-quoted ('spec') values
      NEXT_CMD="/gbm.specify"
    elif [ ! -f "$FEATURE_DIR/plan.md" ]; then
      NEXT_CMD="/gbm.plan"
    elif [ ! -f "$TASKS" ]; then
      NEXT_CMD="/gbm.tasks"
    elif [ "$TOTAL" -eq 0 ]; then
      NEXT_CMD="/gbm.tasks"
    elif [ "$P1_R" -gt 0 ]; then
      NEXT_CMD="/gbm.analyze"
    elif [ "$IMPL_REM" -gt 0 ]; then
      NEXT_CMD="/gbm.implement"
    elif [ "$P8_R" -gt 0 ]; then
      NEXT_CMD="/gbm.verify"
    elif [ "$P9_R" -gt 0 ]; then
      NEXT_CMD="/gbm.review"
    elif [ "$P10_R" -gt 0 ]; then
      NEXT_CMD="/gbm.push"
    elif [ "$P10_T" -eq 0 ]; then
      NEXT_CMD="/gbm.push"
    fi
    ;;
esac

# Prefer explicit checkpoint recommendation when available AND mode-compatible.
# A checkpoint from a different workflow mode (e.g., full checkpoint on a lite feature)
# must not override the mode-aware waterfall recommendation.
if [ -n "$CHECKPOINT_NEXT_CMD" ] && printf '%s' "$CHECKPOINT_NEXT_CMD" | grep -Eq '^/gbm(\.[A-Za-z0-9_.-]+)+$'; then
  CHECKPOINT_MODE_OK="false"
  case "$WORKFLOW_MODE" in
    lite)
      case "$CHECKPOINT_NEXT_CMD" in /gbm.lite.*) CHECKPOINT_MODE_OK="true" ;; esac
      ;;
    quickfix)
      case "$CHECKPOINT_NEXT_CMD" in /gbm.quickfix*) CHECKPOINT_MODE_OK="true" ;; esac
      ;;
    full|*)
      # Full-mode commands: /gbm.request, /gbm.specify, etc. — NOT /gbm.lite.* or /gbm.quickfix*
      case "$CHECKPOINT_NEXT_CMD" in
        /gbm.lite.*|/gbm.quickfix*) ;;  # reject
        *) CHECKPOINT_MODE_OK="true" ;;
      esac
      ;;
  esac
  if [ "$CHECKPOINT_MODE_OK" = "true" ]; then
    NEXT_CMD="$CHECKPOINT_NEXT_CMD"
  fi
fi

if [ "$RESUME_STATE_LOADED" = "true" ]; then
  NEXT_CMD="$CONTINUATION_NEXT_CMD"
fi

# Derive last_completed_step from artifacts (reverse waterfall, mode-aware)
LAST_COMPLETED_STEP=""
case "$WORKFLOW_MODE" in
  lite)
    if [ "$LITE_STATE" = "ambiguous_pushed" ]; then
      LAST_COMPLETED_STEP=""  # suppress in ambiguous state
    elif [ "$CHECKPOINT_COMMAND" = "gbm.lite.push" ]; then
      LAST_COMPLETED_STEP="/gbm.lite.push"
    elif [ "$REMAINING" -eq 0 ] && [ "$TOTAL" -gt 0 ]; then
      LAST_COMPLETED_STEP="/gbm.lite.implement"
    elif [ -f "$TASKS" ] && [ -f "$FEATURE_DIR/plan.md" ]; then
      LAST_COMPLETED_STEP="/gbm.lite.plan"
    elif [ -f "$FEATURE_DIR/request.md" ]; then
      LAST_COMPLETED_STEP="/gbm.lite.request"
    fi
    ;;
  quickfix)
    if [ -f "$FEATURE_DIR/quickfix-log.md" ]; then
      LAST_COMPLETED_STEP="/gbm.quickfix"
    elif [ -f "$FEATURE_DIR/request.md" ]; then
      LAST_COMPLETED_STEP="/gbm.quickfix"
    fi
    ;;
  full|*)
    if [ "$P10_T" -gt 0 ] && [ "$P10_R" -eq 0 ]; then
      LAST_COMPLETED_STEP="/gbm.push"
    elif [ "$P9_T" -gt 0 ] && [ "$P9_R" -eq 0 ]; then
      LAST_COMPLETED_STEP="/gbm.review"
    elif [ "$P8_T" -gt 0 ] && [ "$P8_R" -eq 0 ]; then
      LAST_COMPLETED_STEP="/gbm.verify"
    elif [ "$IMPL_REM" -eq 0 ] && [ "$P1_R" -eq 0 ] && [ "$TOTAL" -gt 0 ]; then
      LAST_COMPLETED_STEP="/gbm.implement"
    elif [ "$P1_T" -gt 0 ] && [ "$P1_R" -eq 0 ]; then
      LAST_COMPLETED_STEP="/gbm.analyze"
    elif [ -f "$TASKS" ] && [ "$TOTAL" -gt 0 ]; then
      LAST_COMPLETED_STEP="/gbm.tasks"
    elif [ -f "$FEATURE_DIR/plan.md" ]; then
      LAST_COMPLETED_STEP="/gbm.plan"
    elif [ -f "$FEATURE_DIR/spec.md" ]; then
      # Distinguish: enriched (specify), minimal (spec), or legacy (no artifact_type)
      if grep -q 'artifact_type.*specify' "$FEATURE_DIR/spec.md" 2>/dev/null; then
        LAST_COMPLETED_STEP="/gbm.specify"
      elif grep -q 'artifact_type' "$FEATURE_DIR/spec.md" 2>/dev/null; then
        # Has artifact_type but not specify — minimal prospective spec from /gbm.request
        LAST_COMPLETED_STEP="/gbm.request"
      else
        # No artifact_type at all — legacy spec, treat as specify done (backward compat)
        LAST_COMPLETED_STEP="/gbm.specify"
      fi
    elif [ -f "$FEATURE_DIR/request.md" ]; then
      LAST_COMPLETED_STEP="/gbm.request"
    fi
    ;;
esac

if [ "$RESUME_STATE_LOADED" = "true" ] && [ -n "$RESUME_STATE_LAST_COMPLETED_STEP" ]; then
  LAST_COMPLETED_STEP="$RESUME_STATE_LAST_COMPLETED_STEP"
fi

# feature_pushed check (mode-aware)
FEATURE_PUSHED="false"
case "$WORKFLOW_MODE" in
  lite)
    if [ "$CHECKPOINT_COMMAND" = "gbm.lite.push" ]; then
      FEATURE_PUSHED="true"
    fi
    # LITE_STATE already set by waterfall above
    ;;
  quickfix)
    if [ -f "$FEATURE_DIR/quickfix-log.md" ]; then
      FEATURE_PUSHED="true"
    fi
    ;;
  full|*)
    if [ "$P10_T" -gt 0 ] && [ "$P10_R" -eq 0 ]; then
      FEATURE_PUSHED="true"
    fi
    ;;
esac

if [ "$RESUME_STATE_LOADED" = "true" ] && [ -n "$RESUME_STATE_LAST_COMPLETED_STEP" ] && [ -z "$CONTINUATION_NEXT_CMD" ]; then
  case "$RESUME_STATE_LAST_COMPLETED_STEP" in
    /gbm.push|/gbm.lite.push|/gbm.quickfix)
      FEATURE_PUSHED="true"
      ;;
  esac
fi

# Next incomplete tasks (up to 5)
NEXT_TASKS_JSON="[]"
if [ -f "$TASKS" ]; then
  NEXT_TASKS_JSON=$( (grep -m5 -E "^[[:space:]]*-[[:space:]]*\[[[:space:]]\]" "$TASKS" 2>/dev/null || true) | json_array)
fi

# Extract last session block from gbm-progress.txt
LAST_SESSION_JSON="[]"
if [ -f "$PROGRESS_FILE" ]; then
  LAST_LINE=$( (grep -n "^### Session" "$PROGRESS_FILE" || true) | tail -1 | cut -d: -f1)
  if [ -n "$LAST_LINE" ]; then
    BLOCK=$(sed -n "${LAST_LINE},\$p" "$PROGRESS_FILE" | awk '
      NR==1 {print; next}
      /^### Session/ {exit}
      {print}
    ')
    LAST_SESSION=$(printf "%s\n" "$BLOCK" | awk '
      /^[[:space:]]*\*\*Status\*\*:/ {print; next}
      /^[[:space:]]*\*\*Phase\*\*:/ {print; next}
      /^[[:space:]]*\*\*Issues Encountered\*\*:/ {print; in_issues=1; in_next=0; next}
      /^[[:space:]]*\*\*Next Steps/ {print; in_next=1; in_issues=0; next}
      in_issues && /^[[:space:]]*-/ {print; next}
      in_next && /^[[:space:]]*[0-9]+\./ {print; next}
      /^[[:space:]]*\*\*/ {in_issues=0; in_next=0}
    ')
    LAST_SESSION_JSON=$(printf "%s\n" "$LAST_SESSION" | json_array)
  fi
fi

# Read persona (primary: feature_persona; fallback: driver for legacy)
PERSONA=""
PERSONA_FILE="$FEATURE_DIR/persona.yaml"
if [ -f "$PERSONA_FILE" ]; then
  PERSONA=$(yaml_get "$PERSONA_FILE" "feature_persona" 2>/dev/null || echo "")
  if [ -z "$PERSONA" ]; then
    PERSONA=$(yaml_get "$PERSONA_FILE" "driver" 2>/dev/null || echo "")
  fi
fi
if [ -z "$PERSONA" ]; then
  # Persona precedence: repo-level first, workspace fallback
  PERSONA=$(read_default_persona_value "$GBM_ROOT" 2>/dev/null || echo "")
  if [ -z "$PERSONA" ] && [ -n "$WORKSPACE_ROOT" ]; then
    PERSONA=$(read_default_persona_value "$WORKSPACE_ROOT" 2>/dev/null || echo "")
  fi
fi
if [ -z "$PERSONA" ] && [ -n "$CHECKPOINT_PERSONA" ]; then
  PERSONA="$CHECKPOINT_PERSONA"
fi

# Read participants from feature persona.yaml
PARTICIPANTS=""
if [ -f "$PERSONA_FILE" ]; then
  PARTICIPANTS=$(yaml_get "$PERSONA_FILE" "participants" 2>/dev/null || echo "")
fi

# Check git status
HAS_UNCOMMITTED="false"
if git status --porcelain 2>/dev/null | grep -q '^'; then
  HAS_UNCOMMITTED="true"
fi

# Verification matrix
VERIFICATION_JSON="{}"
if [ -f "$VERIFICATION_MATRIX" ]; then
  VERIFICATION_JSON=$(python3 -c "
import json
m=json.load(open('$VERIFICATION_MATRIX'))
proof_items=m.get('proof_items')
if not isinstance(proof_items,list):
    all_items=m.get('verification_items',[])
    if not isinstance(all_items,list):
        all_items=[]
    proof_items=[v for v in all_items if isinstance(v,dict) and v.get('type')!='policy_compliance']
total=len(proof_items); passing=sum(1 for v in proof_items if isinstance(v,dict) and v.get('passes')==True)
# missing_evidence mirrors validate_evidence_coverage(): proof items only
missing_evidence=sum(1 for v in proof_items if isinstance(v,dict) and v.get('passes') is True and (not v.get('verification_evidence') or (isinstance(v.get('verification_evidence'), str) and not v.get('verification_evidence').strip())))
print(json.dumps({'total':total,'passing':passing,'failing':total-passing,'missing_evidence':missing_evidence}))
" 2>/dev/null || echo '{}')
fi

# Evidence warning (full mode only): warn when next command is review/push but evidence gaps exist
EVIDENCE_WARNING=""
if [ "$WORKFLOW_MODE" = "full" ]; then
  _MISSING_EV=$(echo "$VERIFICATION_JSON" | python3 -c "import json,sys; print(json.load(sys.stdin).get('missing_evidence',0))" 2>/dev/null || echo "0")
  case "$NEXT_CMD" in
    /gbm.review|/gbm.push)
      if [ "$_MISSING_EV" -gt 0 ] 2>/dev/null; then
        EVIDENCE_WARNING="${_MISSING_EV} passed verification item(s) missing verification_evidence — may warn or block at review/push (depends on evidence_gate setting)"
      fi
      ;;
  esac
fi

# Architecture freshness — cheap projection using existing freshness script
ARCH_FRESHNESS="unknown"
if [ -f .gobuildme/scripts/bash/check-architecture-freshness.sh ]; then
  set +e
  _ARCH_OUTPUT=$(.gobuildme/scripts/bash/check-architecture-freshness.sh 2>/dev/null)
  _ARCH_EXIT=$?
  set -e
  if [ "$_ARCH_EXIT" -eq 0 ]; then
    if echo "$_ARCH_OUTPUT" | grep -q "^CURRENT:"; then
      ARCH_FRESHNESS="current"
    elif echo "$_ARCH_OUTPUT" | grep -q "^UNKNOWN:"; then
      ARCH_FRESHNESS="unknown"
    else
      ARCH_FRESHNESS="current"
    fi
  else
    ARCH_FRESHNESS="stale"
  fi
fi

# Epic/slice detection
EPIC_CONTEXT=""
if echo "$BRANCH" | grep -q -- '--'; then
  EPIC_PART=$(echo "$BRANCH" | sed 's/--.*//')
  SLICE_PART=$(echo "$BRANCH" | sed 's/.*--//')
  # Check slice registry
  REGISTRY=""
  if [ -n "${WORKSPACE_ROOT:-}" ] && [ -f "$WORKSPACE_ROOT/.gobuildme/specs/epics/$EPIC_PART/slice-registry.yaml" ]; then
    REGISTRY="$WORKSPACE_ROOT/.gobuildme/specs/epics/$EPIC_PART/slice-registry.yaml"
  elif [ -f "$GBM_ROOT/.gobuildme/specs/epics/$EPIC_PART/slice-registry.yaml" ]; then
    REGISTRY="$GBM_ROOT/.gobuildme/specs/epics/$EPIC_PART/slice-registry.yaml"
  fi
  if [ -n "$REGISTRY" ]; then
    EPIC_CONTEXT="epic:$EPIC_PART,slice:$SLICE_PART,registry:$REGISTRY"
  else
    EPIC_CONTEXT="epic:$EPIC_PART,slice:$SLICE_PART"
    # Orphan slice — no registry found (use workspace root if set, then GBM root)
    EXPECTED_REG_ROOT="${WORKSPACE_ROOT:-$GBM_ROOT}"
    EXPECTED_REG="$EXPECTED_REG_ROOT/.gobuildme/specs/epics/$EPIC_PART/slice-registry.yaml"
    if [ -z "$WARNING" ]; then
      WARNING="Orphan slice: no slice-registry.yaml found. Expected at $EXPECTED_REG. Run /gbm.request from epic root to create the registry."
    fi
  fi
fi

# Workspace repos resolution (Fix 20: context management)
WORKSPACE_REPOS_JSON="[]"
if [ "$MODE" = "workspace" ] || [ "$MODE" = "monorepo" ]; then
  # For epic--slice branches: resolve involved repos from slice registry
  if [ -n "${REGISTRY:-}" ] && [ -f "$REGISTRY" ]; then
    WORKSPACE_REPOS_JSON=$(grep -E 'repos:|relative_path:' "$REGISTRY" 2>/dev/null | \
      grep 'relative_path:' | sed 's/.*relative_path:[[:space:]]*//' | \
      sed "s/['\"]//g" | json_array 2>/dev/null || echo "[]")
  fi
  # Fallback: current repo only
  if [ "$WORKSPACE_REPOS_JSON" = "[]" ]; then
    CURRENT_REPO_REL=""
    if [ -n "$WORKSPACE_ROOT" ] && [ "$GBM_ROOT" != "$WORKSPACE_ROOT" ]; then
      CURRENT_REPO_REL=$(python3 -c "import os; print(os.path.relpath('$GBM_ROOT', '$WORKSPACE_ROOT'))" 2>/dev/null || true)
    fi
    if [ -n "$CURRENT_REPO_REL" ]; then
      WORKSPACE_REPOS_JSON=$(printf '%s\n' "$CURRENT_REPO_REL" | json_array)
    fi
  fi
fi

# Resolve context budget (dependency repos + trimming)
CONTEXT_BUDGET=$(resolve_context_budget "$WORKSPACE_REPOS_JSON" "$WORKSPACE_ROOT")
CONTEXT_SCOPE_REPOS=$(echo "$CONTEXT_BUDGET" | python3 -c "import json,sys; d=json.load(sys.stdin); print(json.dumps(d['repos']))" 2>/dev/null || echo "$WORKSPACE_REPOS_JSON")
CONTEXT_DEP_REPOS=$(echo "$CONTEXT_BUDGET" | python3 -c "import json,sys; d=json.load(sys.stdin); print(json.dumps(d['dependency_repos']))" 2>/dev/null || echo "[]")
CONTEXT_TOTAL_REPOS=$(echo "$CONTEXT_BUDGET" | python3 -c "import json,sys; d=json.load(sys.stdin); print(d['total_repos'])" 2>/dev/null || echo "0")
CONTEXT_TRUNCATED=$(echo "$CONTEXT_BUDGET" | python3 -c "import json,sys; d=json.load(sys.stdin); print('true' if d['truncated'] else 'false')" 2>/dev/null || echo "false")
CONTEXT_DROPPED_REPOS=$(echo "$CONTEXT_BUDGET" | python3 -c "import json,sys; d=json.load(sys.stdin); print(json.dumps(d['dropped_repos']))" 2>/dev/null || echo "[]")

# Build JSON output
ESCAPED_FEATURE_DIR=$(json_escape "$FEATURE_DIR")
ESCAPED_BRANCH=$(json_escape "$BRANCH")
ESCAPED_GBM_ROOT=$(json_escape "$GBM_ROOT")
ESCAPED_WORKSPACE_ROOT=$(json_escape "$WORKSPACE_ROOT")
ESCAPED_PERSONA=$(json_escape "$PERSONA")
ESCAPED_PARTICIPANTS=$(json_escape "$PARTICIPANTS")
ESCAPED_NEXT_CMD=$(json_escape "$NEXT_CMD")
ESCAPED_EPIC=$(json_escape "$EPIC_CONTEXT")
ESCAPED_LAST_STEP=$(json_escape "$LAST_COMPLETED_STEP")
ESCAPED_CHECKPOINT_SOURCE=$(json_escape "$CHECKPOINT_SOURCE")
ESCAPED_CHECKPOINT_TIMESTAMP=$(json_escape "$CHECKPOINT_TIMESTAMP")
ESCAPED_CHECKPOINT_COMMAND=$(json_escape "$CHECKPOINT_COMMAND")
ESCAPED_CHECKPOINT_NEXT=$(json_escape "$CHECKPOINT_NEXT_CMD")
ESCAPED_LITE_STATE=$(json_escape "$LITE_STATE")
ESCAPED_CONTINUATION_PHASE=$(json_escape "$CONTINUATION_PHASE")
ESCAPED_CONTINUATION_REASON=$(json_escape "$CONTINUATION_REASON")
ESCAPED_CONTINUATION_NEXT=$(json_escape "$CONTINUATION_NEXT_CMD")
ESCAPED_CURRENT_STAGE=$(json_escape "$RESUME_STATE_CURRENT_STAGE")
ESCAPED_PHASE_OUTCOME=$(json_escape "$RESUME_STATE_PHASE_OUTCOME")

printf '{
  "feature_dir":%s,
  "branch":%s,
  "gbm_root":%s,
  "workspace_root":%s,
  "mode":"%s",
  "workflow_mode":"%s",
  "artifacts":{"request":%s,"spec":%s,"plan":%s,"tasks":%s,"quickfix_log":%s},
  "task_progress":{"total":%d,"completed":%d,"remaining":%d,"percentage":%d},
  "phase_status":{
    "phase_1":{"total":%d,"done":%d,"remaining":%d},
    "phase_2":{"total":%d,"done":%d,"remaining":%d},
    "phase_3":{"total":%d,"done":%d,"remaining":%d},
    "phase_4":{"total":%d,"done":%d,"remaining":%d},
    "phase_5":{"total":%d,"done":%d,"remaining":%d},
    "phase_6":{"total":%d,"done":%d,"remaining":%d},
    "phase_7":{"total":%d,"done":%d,"remaining":%d},
    "phase_8":{"total":%d,"done":%d,"remaining":%d},
    "phase_9":{"total":%d,"done":%d,"remaining":%d},
    "phase_10":{"total":%d,"done":%d,"remaining":%d}
  },
  "verification":%s,
  "current_stage":%s,
  "phase_outcome":%s,
  "blockers":%s,
  "warnings":%s,
  "next_command":%s,
  "next_tasks":%s,
  "last_session_summary":%s,
  "last_completed_step":%s,
  "lite_state":%s,
  "feature_pushed":%s,
  "has_progress_notes":%s,
  "has_uncommitted_changes":%s,
  "checkpoint_available":%s,
  "checkpoint_source":%s,
  "checkpoint_timestamp":%s,
  "checkpoint_command":%s,
  "checkpoint_next_command":%s,
  "continuation":{"incomplete_phase":%s,"incomplete_reason":%s,"mandatory_next_command":%s,"remaining_required_items":%s},
  "persona":%s,
  "participants":%s,
  "epic_context":%s,
  "workspace_repos":%s,
  "context_scope":{"repos":%s,"dependency_repos":%s,"total_repos":%d},
  "truncated":%s,
  "dropped_repos":%s,
  "readiness":{"dirty_tree":%s,"branch_safety":%s,"architecture_freshness":%s,"task_completion":"%d/%d","missing_evidence":%s}%s%s%s
}\n' \
  "$ESCAPED_FEATURE_DIR" \
  "$ESCAPED_BRANCH" \
  "$ESCAPED_GBM_ROOT" \
  "$ESCAPED_WORKSPACE_ROOT" \
  "$MODE" \
  "$WORKFLOW_MODE" \
  "$HAS_REQUEST" "$HAS_SPEC" "$HAS_PLAN" "$HAS_TASKS" "$HAS_QUICKFIX_LOG" \
  "$TOTAL" "$COMPLETED" "$REMAINING" "$PERCENTAGE" \
  "$P1_T" "$P1_D" "$P1_R" \
  "$P2_T" "$P2_D" "$P2_R" \
  "$P3_T" "$P3_D" "$P3_R" \
  "$P4_T" "$P4_D" "$P4_R" \
  "$P5_T" "$P5_D" "$P5_R" \
  "$P6_T" "$P6_D" "$P6_R" \
  "$P7_T" "$P7_D" "$P7_R" \
  "$P8_T" "$P8_D" "$P8_R" \
  "$P9_T" "$P9_D" "$P9_R" \
  "$P10_T" "$P10_D" "$P10_R" \
  "$VERIFICATION_JSON" \
  "$ESCAPED_CURRENT_STAGE" \
  "$ESCAPED_PHASE_OUTCOME" \
  "$RESUME_STATE_BLOCKERS_JSON" \
  "$RESUME_STATE_WARNINGS_JSON" \
  "$ESCAPED_NEXT_CMD" \
  "$NEXT_TASKS_JSON" \
  "$LAST_SESSION_JSON" \
  "$ESCAPED_LAST_STEP" \
  "$ESCAPED_LITE_STATE" \
  "$FEATURE_PUSHED" \
  "$HAS_PROGRESS" \
  "$HAS_UNCOMMITTED" \
  "$CHECKPOINT_AVAILABLE" \
  "$ESCAPED_CHECKPOINT_SOURCE" \
  "$ESCAPED_CHECKPOINT_TIMESTAMP" \
  "$ESCAPED_CHECKPOINT_COMMAND" \
  "$ESCAPED_CHECKPOINT_NEXT" \
  "$ESCAPED_CONTINUATION_PHASE" \
  "$ESCAPED_CONTINUATION_REASON" \
  "$ESCAPED_CONTINUATION_NEXT" \
  "$CONTINUATION_ITEMS_JSON" \
  "$ESCAPED_PERSONA" \
  "$ESCAPED_PARTICIPANTS" \
  "$ESCAPED_EPIC" \
  "$WORKSPACE_REPOS_JSON" \
  "$CONTEXT_SCOPE_REPOS" "$CONTEXT_DEP_REPOS" "$CONTEXT_TOTAL_REPOS" \
  "$CONTEXT_TRUNCATED" \
  "$CONTEXT_DROPPED_REPOS" \
  "$HAS_UNCOMMITTED" \
  "$([ "$IS_PROTECTED" = "true" ] && echo '"protected"' || echo '"safe"')" \
  "$(json_escape "$ARCH_FRESHNESS")" \
  "$COMPLETED" "$TOTAL" \
  "$(echo "$VERIFICATION_JSON" | python3 -c "import json,sys; print(json.load(sys.stdin).get('missing_evidence',0))" 2>/dev/null || echo "0")" \
  "$([ -n "$WARNING" ] && printf ',"warning":%s' "$(json_escape "$WARNING")")" \
  "$([ "$IS_PROTECTED" = "true" ] && printf ',"available_features":%s' "$AVAIL_FEATURES_JSON")" \
  "$([ -n "$EVIDENCE_WARNING" ] && printf ',"evidence_warning":%s' "$(json_escape "$EVIDENCE_WARNING")")"
