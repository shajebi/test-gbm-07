#!/usr/bin/env bash
# ============================================================================
# post-command-hook.sh - Orchestrate post-command actions
# ============================================================================
#
# This script is called after GoBuildMe commands complete. It orchestrates
# all post-command actions with proper separation of concerns:
#   0. Command-completion validation for feature-scoped success claims
#   1. Telemetry tracking (if enabled)
#   2. Auto-upload to S3 (if enabled)
#   3. Skills registry / manifest refresh (non-blocking)
#   4. Progress checkpointing (mode-aware, non-blocking)
#   5. Architecture lifecycle stage status (non-blocking)
#   6. Session state write (non-blocking) — survives context compaction
#
# Usage:
#   post-command-hook.sh --command <name> --status <success|failure> [OPTIONS]
#
# Options:
#   --command <name>      Command name (e.g., gbm.specify)
#   --status <status>     Command status (success or failure)
#   --feature-dir <path>  Path to feature spec directory
#   --command-id <uuid>   Unique command execution ID
#   --start-time <ms>     Command start time in milliseconds
#
# Environment Variables:
#   GBM_SKIP_TELEMETRY=true     Skip telemetry for this command
#   GBM_SKIP_AUTO_UPLOAD=true   Skip auto-upload for this command
#
# ============================================================================

set -euo pipefail

# Get script directory
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# ============================================================================
# ARGUMENT PARSING
# ============================================================================

# Logging setup
LOG_FILE="${GBM_HOOK_LOG:-}"
DEBUG="${GBM_HOOK_DEBUG:-false}"

log() {
  local level="$1"
  shift
  local message="$*"
  local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
  local log_line="[$timestamp] [$level] $message"

  # Always log to file if LOG_FILE is set
  if [ -n "$LOG_FILE" ]; then
    echo "$log_line" >> "$LOG_FILE"
  fi

  # Log to stderr if DEBUG is true
  if [ "$DEBUG" = "true" ]; then
    echo "$log_line" >&2
  fi
}

resolve_gobuildme_python_cmd() {
  local repo_src="$SCRIPT_DIR/../../src"
  local candidate=""
  local resolved=""
  local seen=""

  for candidate in "${GBM_PYTHON_CMD:-}" "${PYTHON_CMD:-}" python3.11 python3 python; do
    [ -n "$candidate" ] || continue
    if [[ "$candidate" == */* ]]; then
      resolved="$candidate"
    else
      resolved="$(command -v "$candidate" 2>/dev/null || true)"
    fi
    [ -n "$resolved" ] || continue
    case " $seen " in
      *" $resolved "*) continue ;;
    esac
    seen="$seen $resolved"

    if "$resolved" -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 11) else 1)' >/dev/null 2>&1 && "$resolved" -c "import gobuildme_cli" >/dev/null 2>&1; then
      echo "$resolved"
      return 0
    fi
    if [ -d "$repo_src" ] && PYTHONPATH="$repo_src:${PYTHONPATH:-}" "$resolved" -c "import gobuildme_cli" >/dev/null 2>&1; then
      echo "$resolved"
      return 0
    fi
  done
  return 1
}

invoke_gobuildme_python() {
  local python_cmd=""
  local repo_src="$SCRIPT_DIR/../../src"

  python_cmd="$(resolve_gobuildme_python_cmd || true)"
  [ -n "$python_cmd" ] || return 1

  if [ -d "$repo_src" ]; then
    PYTHONPATH="$repo_src:${PYTHONPATH:-}" "$python_cmd" "$@"
    return $?
  fi

  "$python_cmd" "$@"
}

refresh_resume_state_for_feature_dir() {
  local feature_dir="$1"
  local python_cmd=""

  [ -n "$feature_dir" ] || return 0
  [ -d "$feature_dir" ] || return 0

  python_cmd="$(resolve_gobuildme_python_cmd || true)"
  [ -n "$python_cmd" ] || return 0

  invoke_gobuildme_python - "$feature_dir" >/dev/null 2>&1 <<'PY' || true
import sys
from pathlib import Path

from gobuildme_cli.harness.resume_state import _command_rank, _detect_workflow_mode, generate_resume_state, write_resume_state


def _feature_slug_and_dir(path: Path) -> tuple[str, Path] | None:
    parts = path.parts
    for idx in range(len(parts) - 1):
        if parts[idx] != ".gobuildme" or idx + 1 >= len(parts) or parts[idx + 1] != "specs":
            continue
        tail = parts[idx + 2 :]
        if len(tail) == 1 and tail[0] not in {"epics", "system", "archive"}:
            return tail[0], path
        if len(tail) == 3 and tail[0] == "epics":
            return f"{tail[1]}--{tail[2]}", path
        return None
    return None


feature_dir = Path(sys.argv[1]).resolve()
resolved = _feature_slug_and_dir(feature_dir)
if resolved is None:
    raise SystemExit(0)

feature_slug, feature_dir = resolved
workflow_mode = _detect_workflow_mode(feature_dir, feature_slug, fallback="full")
state = generate_resume_state(feature_dir=feature_dir, feature_slug=feature_slug, workflow_mode=workflow_mode)
write_resume_state(state, feature_dir / "verification")
PY
}

capture_governance_snapshot_for_feature_dir() {
  local feature_dir="$1"
  local command_name="$2"
  local python_cmd=""

  [ -n "$feature_dir" ] || return 0
  [ -d "$feature_dir" ] || return 0

  python_cmd="$(resolve_gobuildme_python_cmd || true)"
  [ -n "$python_cmd" ] || return 0

  if ! invoke_gobuildme_python - "$feature_dir" "$command_name" >/dev/null 2>&1 <<'PY'
import sys
from pathlib import Path

from gobuildme_cli.core.config_schema import normalize_workflow_enforcement
from gobuildme_cli.core.project_config import manifest_with_project_config
from gobuildme_cli.harness.autonomy_controller import capture_governance_snapshot, load_governance_snapshot


def _feature_slug_and_dir(path: Path) -> tuple[str, Path] | None:
    parts = path.parts
    for idx in range(len(parts) - 1):
        if parts[idx] != ".gobuildme" or idx + 1 >= len(parts) or parts[idx + 1] != "specs":
            continue
        tail = parts[idx + 2 :]
        if len(tail) == 1 and tail[0] not in {"epics", "system", "archive"}:
            return tail[0], path
        if len(tail) == 3 and tail[0] == "epics":
            return f"{tail[1]}--{tail[2]}", path
        return None
    return None


feature_dir = Path(sys.argv[1]).resolve()
command_name = str(sys.argv[2] or "").strip().lstrip("/")
resolved = _feature_slug_and_dir(feature_dir)
if resolved is None:
    raise SystemExit(0)
feature_slug, feature_dir = resolved
project_root = feature_dir
while project_root.name != ".gobuildme":
    project_root = project_root.parent
project_root = project_root.parent

snapshot = load_governance_snapshot(project_root, feature_slug)
if snapshot is not None:
    raise SystemExit(0)

manifest_path = project_root / ".gobuildme" / "manifest.json"
try:
    import json

    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    manifest = manifest_with_project_config(project_root, manifest)
except Exception:
    manifest = {}
workflow_enforcement = normalize_workflow_enforcement(manifest.get("workflow_enforcement", {}))
source = "post_command_fallback"

capture_governance_snapshot(
    project_root=project_root,
    scope_key=feature_slug,
    feature=feature_slug,
    workflow_enforcement=workflow_enforcement,
    source=source,
)
PY
  then
    echo "WARN: GoBuildMe governance snapshot capture failed for ${command_name:-unknown-command}" >&2
  fi
}

update_active_command_state_for_project_root() {
  local project_root="$1"
  local command_name="$2"
  local command_status="$3"
  local feature_dir="$4"
  local python_cmd=""
  local result=""

  [ -n "$project_root" ] || return 0
  [ -d "$project_root" ] || return 0
  [ -n "$command_name" ] || return 0

  python_cmd="$(resolve_gobuildme_python_cmd || true)"
  [ -n "$python_cmd" ] || return 0

  result="$(invoke_gobuildme_python - "$project_root" "$command_name" "$command_status" "$feature_dir" <<'PY' 2>/dev/null || true
import sys
import json
from pathlib import Path

from gobuildme_cli.core.config_schema import normalize_harness_config
from gobuildme_cli.harness.autonomy_controller import arm_active_command_continuation, clear_active_command_state
from gobuildme_cli.harness.resume_state import _command_rank, _detect_workflow_mode, generate_resume_state, write_resume_state

project_root = Path(sys.argv[1]).resolve()
command_name = str(sys.argv[2] or "").strip().lstrip("/")
command_status = str(sys.argv[3] or "").strip().lower()
feature_dir_arg = str(sys.argv[4] or "").strip()


def _feature_slug_from_dir(path: Path) -> str:
    parts = path.parts
    for idx in range(len(parts) - 1):
        if parts[idx] != ".gobuildme" or idx + 1 >= len(parts) or parts[idx + 1] != "specs":
            continue
        tail = parts[idx + 2 :]
        if len(tail) == 1 and tail[0] not in {"epics", "system", "archive"}:
            return tail[0]
        if len(tail) == 3 and tail[0] == "epics":
            return f"{tail[1]}--{tail[2]}"
        return ""
    return ""


def _clear() -> None:
    clear_active_command_state(project_root, expected_command_name=command_name)
    print("cleared")


def _resume_next_command(payload: dict) -> str:
    continuation = payload.get("continuation", {}) if isinstance(payload.get("continuation", {}), dict) else {}
    return str(
        continuation.get("mandatory_next_command")
        or payload.get("recommended_next_command")
        or ""
    ).strip()


def _successor_command(completed_command: str, mode: str) -> str:
    normalized = completed_command if completed_command.startswith("/") else f"/{completed_command}"
    orders = {
        "full": [
            "/gbm.request",
            "/gbm.specify",
            "/gbm.clarify",
            "/gbm.plan",
            "/gbm.tasks",
            "/gbm.analyze",
            "/gbm.implement",
            "/gbm.verify",
            "/gbm.review",
            "/gbm.push",
        ],
        "lite": ["/gbm.lite.request", "/gbm.lite.plan", "/gbm.lite.implement", "/gbm.lite.push"],
        "quickfix": ["/gbm.quickfix"],
    }
    order = orders.get(mode, orders["full"])
    try:
        return order[order.index(normalized) + 1]
    except (ValueError, IndexError):
        return ""


try:
    manifest = json.loads((project_root / ".gobuildme" / "manifest.json").read_text(encoding="utf-8"))
    from gobuildme_cli.core.project_config import manifest_with_project_config

    manifest = manifest_with_project_config(project_root, manifest)
except Exception:
    manifest = {}

harness = normalize_harness_config(manifest.get("harness", {}), agent=manifest.get("agent", ""))
if harness.execution_mode != "autonomous" or command_status != "success" or not feature_dir_arg:
    _clear()
    raise SystemExit(0)

feature_dir = Path(feature_dir_arg).resolve()
if not feature_dir.is_dir():
    _clear()
    raise SystemExit(0)

feature_slug = _feature_slug_from_dir(feature_dir)
workflow_mode = _detect_workflow_mode(feature_dir, feature_slug, fallback="full")
previous_resume = {}
try:
    previous_resume = json.loads((feature_dir / "verification" / "resume-state.json").read_text(encoding="utf-8"))
except Exception:
    previous_resume = {}
resume_state = generate_resume_state(feature_dir=feature_dir, feature_slug=feature_slug, workflow_mode=workflow_mode)
if resume_state is None:
    _clear()
    raise SystemExit(0)

next_command = str(
    resume_state.continuation.mandatory_next_command
    or resume_state.recommended_next_command
    or ""
).strip()
completed_rank = _command_rank(command_name, workflow_mode)
next_rank = _command_rank(next_command, workflow_mode)
if completed_rank and next_rank and next_rank <= completed_rank:
    previous_next = _resume_next_command(previous_resume)
    previous_rank = _command_rank(previous_next, workflow_mode)
    fallback_next = previous_next if previous_rank > completed_rank else _successor_command(command_name, workflow_mode)
    fallback_rank = _command_rank(fallback_next, workflow_mode)
    if fallback_rank > completed_rank:
        next_command = fallback_next
        resume_state.recommended_next_command = fallback_next
        resume_state.continuation.mandatory_next_command = fallback_next
write_resume_state(resume_state, feature_dir / "verification")
if not next_command.startswith("/gbm."):
    _clear()
    raise SystemExit(0)

feature_slug = str(resume_state.feature or feature_slug).strip()
next_state = arm_active_command_continuation(
    project_root,
    completed_command_name=command_name,
    next_command_name=next_command,
    feature=feature_slug,
)
if next_state is None:
    _clear()
    raise SystemExit(0)

print(f"armed:{next_state.command_name}")
PY
)"
  printf '%s' "$result"
}

clear_active_command_env_exports() {
  local env_file="${CLAUDE_ENV_FILE:-}"
  [ -n "$env_file" ] || return 0

  cat >>"$env_file" <<'EOF'
export GOBUILDME_ACTIVE_ROOT=''
EOF
}

set_active_command_env_exports() {
  local project_root="$1"
  local env_file="${CLAUDE_ENV_FILE:-}"
  [ -n "$env_file" ] || return 0
  [ -n "$project_root" ] || return 0

  cat >>"$env_file" <<EOF
export GOBUILDME_ACTIVE_ROOT='$project_root'
EOF
}

refresh_readiness_state_for_path() {
  local command_name="$1"
  local command_status="$2"
  local target_path="$3"
  local python_cmd=""
  local refresh_script=""

  [ -n "$command_name" ] || return 0
  [ -n "$target_path" ] || return 0
  [ -d "$target_path" ] || return 0

  python_cmd="$(resolve_gobuildme_python_cmd || true)"
  refresh_script="$SCRIPT_DIR/../refresh-readiness-state.py"
  [ -n "$python_cmd" ] || return 0
  [ -f "$refresh_script" ] || return 0

  invoke_gobuildme_python "$refresh_script" \
    --command "$command_name" \
    --status "$command_status" \
    --feature-dir "$target_path" \
    --json >/dev/null 2>&1 || true
}

resolve_request_targeting_for_feature_dir() {
  local feature_dir="$1"
  local python_cmd=""

  [ -n "$feature_dir" ] || return 0
  [ -d "$feature_dir" ] || return 0

  python_cmd="$(resolve_gobuildme_python_cmd || true)"
  [ -n "$python_cmd" ] || return 0

  invoke_gobuildme_python - "$feature_dir" <<'PY'
import json
import sys
from pathlib import Path

from gobuildme_cli.core.request_targeting import auto_resolve_request_targeting

payload = auto_resolve_request_targeting(feature_dir=Path(sys.argv[1]))
print(json.dumps(payload, sort_keys=True))
PY
}

prune_stale_scope_temp_files() {
  local start_path="${1:-$PWD}"
  local gbm_root=""
  local specs_root=""
  local tmp_path=""
  local suffix=""

  gbm_root="$(find_gbm_root "$start_path" 2>/dev/null || echo "")"
  [ -n "$gbm_root" ] || return 0

  specs_root="$gbm_root/.gobuildme/specs"
  [ -d "$specs_root" ] || return 0

  while IFS= read -r -d '' tmp_path; do
    suffix="${tmp_path##*.tmp.}"
    if [[ "$suffix" =~ ^[0-9]+$ ]] && kill -0 "$suffix" 2>/dev/null; then
      continue
    fi
    rm -f "$tmp_path" || true
  done < <(find "$specs_root" -type f -name 'scope.json.tmp.*' -print0 2>/dev/null)
}

log "INFO" "post-command-hook.sh started with args: $*"

COMMAND_NAME=""
STATUS=""
FEATURE_DIR=""
COMMAND_ID=""
START_TIME=""
RESULTS=""
ERROR=""
QUIET=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --command)
      COMMAND_NAME="$2"
      shift 2
      ;;
    --status)
      STATUS="$2"
      shift 2
      ;;
    --feature-dir)
      FEATURE_DIR="$2"
      shift 2
      ;;
    --command-id)
      COMMAND_ID="$2"
      shift 2
      ;;
    --start-time)
      START_TIME="$2"
      shift 2
      ;;
    --results)
      RESULTS="$2"
      shift 2
      ;;
    --error)
      ERROR="$2"
      shift 2
      ;;
    --quiet)
      QUIET="true"
      shift
      ;;
    *)
      shift
      ;;
  esac
done

# ============================================================================
# HELPER FUNCTIONS
# ============================================================================

# Check if a command generates artifacts that should trigger auto-upload
is_artifact_generating_command() {
  local cmd_name="$1"
  case "$cmd_name" in
    gbm.request|gbm.specify|gbm.clarify|gbm.plan|gbm.tasks|\
    gbm.architecture|gbm.implement|gbm.tests|gbm.verify|gbm.review|\
    gbm.lite.request|gbm.lite.plan|gbm.lite.implement|gbm.lite.push|\
    gbm.quickfix|gbm.setup)
      return 0
      ;;
    *)
      return 1
      ;;
  esac
}

# Check whether a command is feature-scoped and therefore must provide --feature-dir
# when it claims success. Non-feature repo/global commands intentionally return false.
requires_feature_dir_for_success() {
  local cmd_name="$1"
  case "$cmd_name" in
    gbm.request|gbm.specify|gbm.clarify|gbm.plan|gbm.tasks|\
    gbm.analyze|gbm.implement|gbm.tests|gbm.verify|gbm.review|gbm.push|\
    gbm.lite.request|gbm.lite.plan|gbm.lite.implement|gbm.lite.push|\
    gbm.quickfix|gbm.architecture|gbm.persona|gbm.iterate|\
    gbm.docs|gbm.document|gbm.fact-check|gbm.preflight|gbm.ready-to-push|\
    gbm.branch-status|gbm.upload-spec|gbm.checklist|gbm.design|\
    gbm.pm.discover|gbm.pm.interview|gbm.pm.research|gbm.pm.stories|\
    gbm.pm.align|gbm.pm.handoff|gbm.pm.prd|gbm.pm.validate-problem|\
    gbm.qa.plan|gbm.qa.tasks|gbm.qa.implement|gbm.qa.review-tests|gbm.qa.generate-fixtures|gbm.qa.scaffold-tests|\
    gbm.validate-architecture|gbm.validate-conventions|gbm.validate-constitution|\
    gbm.constitution|gbm.ci-setup|gbm.ci-matrix|gbm.security-setup)
      return 0
      ;;
    *)
      return 1
      ;;
  esac
}

late_phase_checker_relpath() {
  local cmd_name="$1"
  case "$cmd_name" in
    gbm.tests|gbm.verify)
      echo "validation/tests-checker.json"
      ;;
    gbm.review)
      echo "validation/review-checker.json"
      ;;
    gbm.push)
      echo "validation/push-checker.json"
      ;;
    *)
      echo ""
      ;;
  esac
}

should_archive_late_phase_run() {
  local cmd_name="$1"
  local feature_dir="$2"
  local checker_rel
  checker_rel="$(late_phase_checker_relpath "$cmd_name")"
  [ -n "$checker_rel" ] && [ -f "$feature_dir/$checker_rel" ]
}

# Resolve nearest GoBuildMe root.
# Priority:
#   1) GOBUILDME_TARGET_ROOT override (when valid)
#   2) nearest .gobuildme from provided start path (or CWD)
find_gbm_root() {
  local start_path="${1:-$PWD}"

  if [[ -n "${GOBUILDME_TARGET_ROOT:-}" ]] && [[ -d "${GOBUILDME_TARGET_ROOT}/.gobuildme" ]]; then
    echo "$GOBUILDME_TARGET_ROOT"
    return 0
  fi

  local dir="$start_path"
  if [[ -f "$dir" ]]; then
    dir="$(dirname "$dir")"
  fi
  while [ -n "$dir" ] && [ "$dir" != "/" ]; do
    if [ -d "$dir/.gobuildme" ]; then
      echo "$dir"
      return 0
    fi
    dir="$(dirname "$dir")"
  done
  if [ -d "/.gobuildme" ]; then
    echo "/"
    return 0
  fi
  echo ""
  return 1
}

# Read harness.progress_storage from config.yaml (defaults to ref; legacy manifest fallback).
get_progress_storage_mode() {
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

# Convert FEATURE_DIR path to feature slug.
#   .../.gobuildme/specs/<feature>                -> <feature>
#   .../.gobuildme/specs/epics/<epic>/<slice>     -> <epic>--<slice>
feature_slug_from_dir() {
  local feature_dir="$1"
  local normalized="${feature_dir%/}"
  if [ -z "$normalized" ]; then
    return 1
  fi
  if [[ "$normalized" == *"/specs/epics/"* ]]; then
    local slice
    local epic
    slice="$(basename "$normalized")"
    epic="$(basename "$(dirname "$normalized")")"
    if [ -n "$epic" ] && [ -n "$slice" ]; then
      printf '%s--%s' "$epic" "$slice"
      return 0
    fi
    return 1
  fi
  basename "$normalized"
}

resolve_feature_workflow_mode() {
  local feature_dir="$1"
  local mode="full"
  local mode_script="$SCRIPT_DIR/get-feature-mode.sh"
  if [ -n "$feature_dir" ] && [ -x "$mode_script" ]; then
    local detected
    detected="$("$mode_script" --feature-dir "$feature_dir" 2>/dev/null || echo "")"
    case "$detected" in
      lite|full|quickfix)
        mode="$detected"
        ;;
    esac
  fi
  echo "$mode"
}

should_checkpoint_for_mode() {
  local workflow_mode="$1"
  local cmd_name="$2"
  case "$workflow_mode" in
    quickfix)
      return 1
      ;;
    lite)
      case "$cmd_name" in
        gbm.lite.implement|gbm.lite.push)
          return 0
          ;;
        *)
          return 1
          ;;
      esac
      ;;
    full|*)
      case "$cmd_name" in
        gbm.request|gbm.specify|gbm.plan|gbm.tasks|gbm.analyze|gbm.implement|gbm.tests|gbm.verify|gbm.review|gbm.push|gbm.iterate)
          return 0
          ;;
        *)
          return 1
          ;;
      esac
      ;;
  esac
}

architecture_stage_for_command() {
  local cmd_name="$1"
  case "$cmd_name" in
    gbm.specify) echo "specify" ;;
    gbm.plan) echo "plan" ;;
    gbm.tasks) echo "tasks" ;;
    gbm.implement) echo "implement" ;;
    gbm.analyze|gbm.review) echo "review" ;;
    *)
      echo ""
      ;;
  esac
}

emit_architecture_gate_event() {
  local workflow_mode="$1"
  local stage="$2"
  local validation_status="$3"
  local freshness_status="$4"
  local command_id="${5:-}"

  # Compute overall from validation + freshness, mirroring prior logic
  local overall="pass"
  if [ "$validation_status" = "fail" ] || [ "$freshness_status" = "fail" ]; then
    if [ "$workflow_mode" = "full" ]; then
      overall="fail"
    else
      overall="warn"
    fi
  elif [ "$validation_status" = "warn" ] || [ "$freshness_status" = "warn" ]; then
    overall="warn"
  fi

  local event_data
  event_data=$(python3 -c "
import json, sys
print(json.dumps({
    'stage': sys.argv[1],
    'validation': sys.argv[2],
    'freshness': sys.argv[3],
    'overall': sys.argv[4],
    'workflow_mode': sys.argv[5],
}))" "$stage" "$validation_status" "$freshness_status" "$overall" "$workflow_mode" 2>/dev/null || echo "{}")

  local cmd_arg=""
  if [ -n "$command_id" ]; then
    cmd_arg="--command-id $command_id"
  fi

  # Fire-and-forget: errors are non-blocking (exit 0 from get-telemetry-context.sh)
  # shellcheck disable=SC2086
  "$SCRIPT_DIR/get-telemetry-context.sh" \
    --track-event \
    --event-type "arch_gate" \
    --event-data "$event_data" \
    $cmd_arg \
    --quiet 2>/dev/null || true
}

# Read auto-upload settings from config.yaml, with legacy manifest fallback.
# Accepts optional start path (defaults to PWD) to handle subdirectory invocations.
get_auto_upload_config() {
  local start_path="${1:-$PWD}"
  local gbm_root
  gbm_root="$(find_gbm_root "$start_path" 2>/dev/null || echo "")"
  local config_file
  local manifest_file
  if [ -n "$gbm_root" ]; then
    config_file="$gbm_root/.gobuildme/config.yaml"
    manifest_file="$gbm_root/.gobuildme/manifest.json"
  else
    config_file=".gobuildme/config.yaml"
    manifest_file=".gobuildme/manifest.json"
  fi

  if [ -f "$config_file" ]; then
    local enabled
    local bucket
    enabled=$(awk '
      $0 ~ /^upload_spec:[[:space:]]*$/ { in_section=1; next }
      in_section && $0 ~ /^[^[:space:]#][^:]*:/ { in_section=0 }
      in_section && $0 ~ /^[[:space:]]+auto_upload:[[:space:]]*/ {
        value=$0
        sub(/^[[:space:]]+auto_upload:[[:space:]]*/, "", value)
        gsub(/^[\"\047]|[\"\047]$/, "", value)
        print tolower(value)
        exit
      }
    ' "$config_file" 2>/dev/null | head -1)
    bucket=$(awk '
      $0 ~ /^upload_spec:[[:space:]]*$/ { in_section=1; next }
      in_section && $0 ~ /^[^[:space:]#][^:]*:/ { in_section=0 }
      in_section && $0 ~ /^[[:space:]]+s3_bucket:[[:space:]]*/ {
        value=$0
        sub(/^[[:space:]]+s3_bucket:[[:space:]]*/, "", value)
        gsub(/^[\"\047]|[\"\047]$/, "", value)
        print value
        exit
      }
    ' "$config_file" 2>/dev/null | head -1)
    case "$enabled" in
      true|yes|1) enabled="true" ;;
      *) enabled="false" ;;
    esac
    if [ -z "$bucket" ]; then
      bucket="tools-ai-agents-spec-driven-development-gfm"
    fi
    echo "$enabled|$bucket"
  elif [ -f "$manifest_file" ]; then
    # Pass path via env var to avoid single-quote injection when paths contain "'"
    GBM_MANIFEST_FILE="$manifest_file" python3 -c "
	import json, os
	try:
	    manifest_file = os.environ.get('GBM_MANIFEST_FILE', '')
	    data = {}
	    if manifest_file and os.path.isfile(manifest_file):
	        with open(manifest_file, 'r', encoding='utf-8') as f:
	            loaded = json.load(f)
	        data = loaded if isinstance(loaded, dict) else {}
	    upload_spec = data.get('upload_spec', {}) if isinstance(data, dict) else {}
	    enabled = 'true' if upload_spec.get('auto_upload', False) else 'false'
	    bucket = upload_spec.get('s3_bucket', 'tools-ai-agents-spec-driven-development-gfm')
	    print(f'{enabled}|{bucket}')
	except:
	    print('false|tools-ai-agents-spec-driven-development-gfm')
	" 2>/dev/null || echo "false|tools-ai-agents-spec-driven-development-gfm"
  else
    echo "false|tools-ai-agents-spec-driven-development-gfm"
  fi
}

# Trigger async upload of spec directory
trigger_auto_upload() {
  local feature_dir="$1"
  local bucket="$2"
  
  local upload_script="$SCRIPT_DIR/upload-spec.sh"
  
  if [ -f "$upload_script" ]; then
    # Run upload asynchronously in background
    # Use nohup to prevent hangup, redirect output to /dev/null
    (
      GBM_S3_BUCKET="$bucket" \
      nohup "$upload_script" "$feature_dir" --quiet >/dev/null 2>&1 &
    ) &
    disown 2>/dev/null || true
  fi
}

# ============================================================================
# MAIN EXECUTION
# ============================================================================

log "INFO" "Parsed args: command=$COMMAND_NAME status=$STATUS feature_dir=$FEATURE_DIR command_id=$COMMAND_ID"

HOOK_FAILURE=false
HOOK_FAILURE_REASON=""

# Validate required arguments
if [ -z "$COMMAND_NAME" ]; then
  log "WARN" "No --command specified"
fi
if [ -z "$STATUS" ]; then
  log "WARN" "No --status specified"
fi

if [ "$STATUS" = "success" ] && [ -n "$COMMAND_NAME" ] && requires_feature_dir_for_success "$COMMAND_NAME" && [ -z "$FEATURE_DIR" ]; then
  log "ERROR" "Feature-scoped success command '$COMMAND_NAME' missing --feature-dir"
  HOOK_FAILURE=true
  HOOK_FAILURE_REASON="Feature-scoped success command missing --feature-dir"
  STATUS="failure"
  ERROR="${ERROR:-feature-scoped success command missing --feature-dir}"
fi

# 0. COMMAND COMPLETION VALIDATION (blocking for success claims)
# ----------------------------------------------------------------------------
log "INFO" "=== Phase 0: Command Completion Validation ==="
COMPLETION_TARGET_DIR="$FEATURE_DIR"
if [ -z "$COMPLETION_TARGET_DIR" ] && [ "$COMMAND_NAME" = "gbm.setup" ]; then
  COMPLETION_TARGET_DIR="$(find_gbm_root "$PWD" 2>/dev/null || echo "")"
fi
if [ "$STATUS" = "success" ] && [ "$COMMAND_NAME" = "gbm.request" ] && [ -n "$FEATURE_DIR" ] && [ -d "$FEATURE_DIR" ]; then
  PYTHON_CMD="$(resolve_gobuildme_python_cmd || true)"
  if [ -n "$PYTHON_CMD" ]; then
    set +e
    REQUEST_TARGETING_OUTPUT="$(resolve_request_targeting_for_feature_dir "$FEATURE_DIR" 2>&1)"
    REQUEST_TARGETING_EXIT=$?
    set -e
    if [ "$REQUEST_TARGETING_EXIT" -ne 0 ]; then
      log "ERROR" "Request targeting resolution failed: $REQUEST_TARGETING_OUTPUT"
      STATUS="failure"
      HOOK_FAILURE=true
      HOOK_FAILURE_REASON="Request targeting resolution failed"
      if [ -z "$ERROR" ]; then
        ERROR="request targeting resolution failed"
      fi
    else
      log "INFO" "Request targeting resolution completed: $REQUEST_TARGETING_OUTPUT"
    fi
  else
    log "WARN" "Request targeting resolution skipped: Python unavailable"
  fi
fi
if [ "$STATUS" = "success" ] && [ -n "$COMMAND_NAME" ] && [ -n "$COMPLETION_TARGET_DIR" ] && [ -d "$COMPLETION_TARGET_DIR" ]; then
  VALIDATE_COMPLETION_SCRIPT="$SCRIPT_DIR/../validate-command-completion.py"
  PYTHON_CMD="$(resolve_gobuildme_python_cmd || true)"

  if [ -n "$PYTHON_CMD" ] && [ -f "$VALIDATE_COMPLETION_SCRIPT" ]; then
    set +e
    COMPLETION_OUTPUT=$("$PYTHON_CMD" "$VALIDATE_COMPLETION_SCRIPT" --feature-dir "$COMPLETION_TARGET_DIR" --command "$COMMAND_NAME" --json 2>&1)
    COMPLETION_EXIT=$?
    set -e
    if [ "$COMPLETION_EXIT" -ne 0 ]; then
      log "ERROR" "Command completion validation failed: $COMPLETION_OUTPUT"
      STATUS="failure"
      HOOK_FAILURE=true
      HOOK_FAILURE_REASON="Command completion validation failed"
      if [ -z "$ERROR" ]; then
        ERROR="command completion validation failed"
      fi
    else
      log "INFO" "Command completion validation passed"
      if [ -n "$FEATURE_DIR" ] && [ -d "$FEATURE_DIR" ]; then
        capture_governance_snapshot_for_feature_dir "$FEATURE_DIR" "$COMMAND_NAME"
      fi
    fi
  else
    log "WARN" "Command completion validation skipped: validator script or Python missing"
  fi
else
  log "INFO" "Command completion validation skipped (status != success, missing completion target, or command absent)"
fi

# 0.5. LATE-PHASE RUN HISTORY
# ----------------------------------------------------------------------------
log "INFO" "=== Phase 0.25: Phase Snapshot Archive ==="
if [ "$STATUS" = "success" ] && [ -n "$COMMAND_NAME" ] && [ -n "$FEATURE_DIR" ] && [ -d "$FEATURE_DIR" ]; then
  ARCHIVE_PHASE_SNAPSHOT_SCRIPT="$SCRIPT_DIR/../archive-phase-snapshot.py"
  PYTHON_CMD="$(resolve_gobuildme_python_cmd || true)"

  if [ -n "$PYTHON_CMD" ] && [ -f "$ARCHIVE_PHASE_SNAPSHOT_SCRIPT" ]; then
    set +e
    SNAPSHOT_OUTPUT=$("$PYTHON_CMD" "$ARCHIVE_PHASE_SNAPSHOT_SCRIPT" --feature-dir "$FEATURE_DIR" --command "$COMMAND_NAME" --json 2>&1)
    SNAPSHOT_EXIT=$?
    set -e
    if [ "$SNAPSHOT_EXIT" -ne 0 ]; then
      log "ERROR" "Phase snapshot archival failed: $SNAPSHOT_OUTPUT"
      STATUS="failure"
      HOOK_FAILURE=true
      HOOK_FAILURE_REASON="Phase snapshot archival failed"
      if [ -z "$ERROR" ]; then
        ERROR="phase snapshot archival failed"
      fi
    else
      log "INFO" "Phase snapshot archival completed"
    fi
  else
    log "WARN" "Phase snapshot archival skipped: archive script or Python missing"
  fi
else
  log "INFO" "Phase snapshot archival skipped (status != success, missing feature dir, or command absent)"
fi

# 0.5. LATE-PHASE RUN HISTORY
# ----------------------------------------------------------------------------
log "INFO" "=== Phase 0.5: Late-Phase Run History ==="
if [ -n "$COMMAND_NAME" ] && [ -n "$FEATURE_DIR" ] && [ -d "$FEATURE_DIR" ] && should_archive_late_phase_run "$COMMAND_NAME" "$FEATURE_DIR"; then
  ARCHIVE_PHASE_HISTORY_SCRIPT="$SCRIPT_DIR/../archive-phase-history.py"
  PYTHON_CMD="$(resolve_gobuildme_python_cmd || true)"

  if [ -n "$PYTHON_CMD" ] && [ -f "$ARCHIVE_PHASE_HISTORY_SCRIPT" ]; then
    set +e
    ARCHIVE_OUTPUT=$("$PYTHON_CMD" "$ARCHIVE_PHASE_HISTORY_SCRIPT" --feature-dir "$FEATURE_DIR" --command "$COMMAND_NAME" --command-id "$COMMAND_ID" --json 2>&1)
    ARCHIVE_EXIT=$?
    set -e
    if [ "$ARCHIVE_EXIT" -ne 0 ]; then
      if [ "$STATUS" = "success" ]; then
        log "ERROR" "Late-phase run history archival failed: $ARCHIVE_OUTPUT"
        STATUS="failure"
        HOOK_FAILURE=true
        HOOK_FAILURE_REASON="Late-phase run history archival failed"
        if [ -z "$ERROR" ]; then
          ERROR="late-phase run history archival failed"
        fi
      else
        log "WARN" "Late-phase run history archival failed for blocked phase: $ARCHIVE_OUTPUT"
      fi
    else
      log "INFO" "Late-phase run history archival completed"
    fi
  else
    log "WARN" "Late-phase run history archival skipped: archive script or Python missing"
  fi
else
  log "INFO" "Late-phase run history archival skipped (checker not present, missing feature dir, or command unsupported)"
fi

# 0.75. READINESS SUMMARY + STAGE CHECKERS (non-blocking)
# ----------------------------------------------------------------------------
log "INFO" "=== Phase 0.75: Readiness Summary ==="
if [ -n "$COMMAND_NAME" ]; then
  READINESS_TARGET_DIR="$FEATURE_DIR"
  if [ -z "$READINESS_TARGET_DIR" ] && [ "$COMMAND_NAME" = "gbm.setup" ]; then
    READINESS_TARGET_DIR="${GBM_ROOT:-$PWD}"
  fi
  if [ -n "$READINESS_TARGET_DIR" ] && [ -d "$READINESS_TARGET_DIR" ]; then
    refresh_readiness_state_for_path "$COMMAND_NAME" "$STATUS" "$READINESS_TARGET_DIR"
    log "INFO" "Readiness summary refresh attempted for $COMMAND_NAME"
  else
    log "INFO" "Readiness summary skipped: missing target dir"
  fi
else
  log "INFO" "Readiness summary skipped: no command name"
fi

# 0.8. STALE TEMP CLEANUP (non-blocking)
# ----------------------------------------------------------------------------
log "INFO" "=== Phase 0.8: Stale Temp Cleanup ==="
STALE_TEMP_PRUNE_ROOT="$FEATURE_DIR"
if [ -z "$STALE_TEMP_PRUNE_ROOT" ]; then
  STALE_TEMP_PRUNE_ROOT="${GBM_ROOT:-$PWD}"
fi
prune_stale_scope_temp_files "$STALE_TEMP_PRUNE_ROOT" || true

# 1. TELEMETRY HOOK
# ----------------------------------------------------------------------------
log "INFO" "=== Phase 1: Telemetry ==="
if [ "${GBM_SKIP_TELEMETRY:-}" != "true" ]; then
  telemetry_script="$SCRIPT_DIR/get-telemetry-context.sh"
  log "INFO" "Looking for telemetry script at: $telemetry_script"
  if [ -f "$telemetry_script" ]; then
    log "INFO" "Telemetry script found, calling it..."
    if [ "${COMMAND_ID:-}" = "unknown" ]; then
      log "WARN" "Skipping telemetry completion with placeholder command_id=unknown"
      COMMAND_ID=""
    fi
    # Build telemetry args
    # Note: get-telemetry-context.sh expects specific option names:
    #   --command-name (not --command)
    #   --command-start-time (not --start-time)
    telemetry_args=(--track-complete)
    [ -n "$COMMAND_NAME" ] && telemetry_args+=(--command-name "$COMMAND_NAME")
    [ -n "$STATUS" ] && telemetry_args+=(--status "$STATUS")
    [ -n "$COMMAND_ID" ] && telemetry_args+=(--command-id "$COMMAND_ID")
    [ -n "$START_TIME" ] && telemetry_args+=(--command-start-time "$START_TIME")
    [ -n "$RESULTS" ] && telemetry_args+=(--results "$RESULTS")
    [ -n "$ERROR" ] && telemetry_args+=(--error "$ERROR")
    [ -n "$QUIET" ] && telemetry_args+=(--quiet)

    # Pass through to telemetry script
    "$telemetry_script" "${telemetry_args[@]}" >/dev/null 2>/dev/null || true
  fi
fi

# 2. AUTO-UPLOAD HOOK
# ----------------------------------------------------------------------------
log "INFO" "=== Phase 2: Auto-Upload ==="
log "INFO" "GBM_SKIP_AUTO_UPLOAD=${GBM_SKIP_AUTO_UPLOAD:-not set}, STATUS=$STATUS"

if [ "${GBM_SKIP_AUTO_UPLOAD:-}" != "true" ] && [ "$STATUS" = "success" ]; then
  log "INFO" "Auto-upload check passed (not skipped and status=success)"

  # Check if auto-upload is enabled
  config=$(get_auto_upload_config "${FEATURE_DIR:-$PWD}")
  auto_upload_enabled="${config%%|*}"
  upload_bucket="${config#*|}"
  log "INFO" "Config from config.yaml: auto_upload_enabled=$auto_upload_enabled, bucket=$upload_bucket"

  # Override with environment variable if set
  if [ -n "${GBM_AUTO_UPLOAD:-}" ]; then
    auto_upload_enabled=$(echo "$GBM_AUTO_UPLOAD" | tr '[:upper:]' '[:lower:]')
    log "INFO" "Overridden by GBM_AUTO_UPLOAD env var: $auto_upload_enabled"
  fi

  if [ "$auto_upload_enabled" = "true" ]; then
    log "INFO" "Auto-upload is enabled"
    if is_artifact_generating_command "$COMMAND_NAME"; then
      log "INFO" "Command '$COMMAND_NAME' is artifact-generating"
      if [ -n "$FEATURE_DIR" ] && [ -d "$FEATURE_DIR" ]; then
        log "INFO" "Feature dir exists: $FEATURE_DIR - triggering upload"
        trigger_auto_upload "$FEATURE_DIR" "$upload_bucket"
        log "INFO" "Upload triggered in background"
      else
        log "WARN" "Feature dir missing or not a directory: '$FEATURE_DIR'"
      fi
    else
      log "INFO" "Command '$COMMAND_NAME' is not artifact-generating, skipping upload"
    fi
  else
    log "INFO" "Auto-upload is disabled in config"
  fi
else
  log "INFO" "Auto-upload skipped (GBM_SKIP_AUTO_UPLOAD=${GBM_SKIP_AUTO_UPLOAD:-not set} or status=$STATUS)"
fi

# 3. MANIFEST REFRESH (non-recursive, non-blocking)
# ----------------------------------------------------------------------------
log "INFO" "=== Phase 3: Manifest Refresh ==="
if [ "${GBM_SKIP_MANIFEST_REFRESH:-}" != "true" ]; then
  case "$COMMAND_NAME" in
    gbm.request|gbm.specify|gbm.plan|gbm.tasks|gbm.analyze|gbm.implement|gbm.tests|gbm.verify|gbm.review|gbm.push|gbm.architecture|gbm.quickfix|gbm.persona*|gbm.qa.*|gbm.pm.*|gbm.lessons|gbm.lessons.*|gbm.lite.*|gbm.iterate|gbm.resume|gbm.constitution|gbm.document|gbm.docs|gbm.design|gbm.security-setup|gbm.ci-setup|gbm.ci-matrix)
      log "INFO" "Command '$COMMAND_NAME' triggers manifest refresh"
      # Direct Python call with explicit PYTHONPATH (works in dev mode)
      invoke_gobuildme_python -c "
from gobuildme_cli.harness.skills import refresh_all
from gobuildme_cli.core.roots import get_gobuildme_root
root = get_gobuildme_root()
if root: refresh_all(str(root))
" 2>/dev/null || true
      ;;
    *)
      log "INFO" "Command '$COMMAND_NAME' does not trigger manifest refresh"
      ;;
  esac
else
  log "INFO" "Manifest refresh skipped (GBM_SKIP_MANIFEST_REFRESH=true)"
fi

# 4. PROGRESS REF CHECKPOINT (mode-aware, non-blocking)
# ----------------------------------------------------------------------------
log "INFO" "=== Phase 4: Progress Checkpoint ==="
if [ "$STATUS" = "success" ] && [ -n "$FEATURE_DIR" ] && [ -d "$FEATURE_DIR" ] && [ "${GBM_SKIP_PROGRESS_CHECKPOINT:-}" != "true" ]; then
  FEATURE_SLUG="$(feature_slug_from_dir "$FEATURE_DIR" 2>/dev/null || echo "")"
  GBM_ROOT="$(find_gbm_root "$FEATURE_DIR" 2>/dev/null || echo "")"

  if [ -z "$FEATURE_SLUG" ]; then
    log "INFO" "Progress checkpoint skipped: could not derive feature slug from '$FEATURE_DIR'"
  elif [ -z "$GBM_ROOT" ]; then
    log "INFO" "Progress checkpoint skipped: could not locate GoBuildMe root"
  else
    PROGRESS_STORAGE="$(get_progress_storage_mode "$GBM_ROOT")"
    WORKFLOW_MODE="$(resolve_feature_workflow_mode "$FEATURE_DIR")"
    log "INFO" "Checkpoint policy: progress_storage=$PROGRESS_STORAGE workflow_mode=$WORKFLOW_MODE command=$COMMAND_NAME feature=$FEATURE_SLUG"

    if [ "$PROGRESS_STORAGE" = "ref" ] && should_checkpoint_for_mode "$WORKFLOW_MODE" "$COMMAND_NAME"; then
      HARNESS_WRAPPER="$SCRIPT_DIR/gbm-harness.sh"
      if [ -x "$HARNESS_WRAPPER" ]; then
        checkpoint_args=(progress checkpoint "$FEATURE_SLUG" --command-name "$COMMAND_NAME")
        [ -n "$COMMAND_ID" ] && checkpoint_args+=(--session-id "$COMMAND_ID")
        if "$HARNESS_WRAPPER" "${checkpoint_args[@]}" >/dev/null 2>&1; then
          log "INFO" "Progress checkpoint created for $FEATURE_SLUG"
        else
          log "WARN" "Progress checkpoint command failed for $FEATURE_SLUG (non-blocking)"
        fi
      else
        log "WARN" "Progress checkpoint skipped: harness wrapper not executable at $HARNESS_WRAPPER"
      fi
    else
      log "INFO" "Progress checkpoint not required by mode/storage policy"
    fi
  fi
else
  log "INFO" "Progress checkpoint skipped (status != success, missing feature dir, or GBM_SKIP_PROGRESS_CHECKPOINT=true)"
fi

# 5. ARCHITECTURE LIFECYCLE STAGE STATUS (non-blocking)
# ----------------------------------------------------------------------------
log "INFO" "=== Phase 5: Architecture Stage Status ==="
if [ "$STATUS" = "success" ] && [ -n "$FEATURE_DIR" ] && [ -d "$FEATURE_DIR" ] && [ "${GBM_SKIP_ARCH_STAGE_HOOK:-}" != "true" ]; then
  STAGE="$(architecture_stage_for_command "$COMMAND_NAME")"
  if [ -n "$STAGE" ]; then
    WORKFLOW_MODE_ARCH="$(resolve_feature_workflow_mode "$FEATURE_DIR")"
    VALIDATION_STATUS="skipped"
    FRESHNESS_STATUS="skipped"

    if [ -x "$SCRIPT_DIR/validate-architecture.sh" ]; then
      if "$SCRIPT_DIR/validate-architecture.sh" >/dev/null 2>&1; then
        VALIDATION_STATUS="pass"
      else
        VALIDATION_STATUS="fail"
      fi
    fi
    if [ -x "$SCRIPT_DIR/check-architecture-freshness.sh" ]; then
      if "$SCRIPT_DIR/check-architecture-freshness.sh" >/dev/null 2>&1; then
        FRESHNESS_STATUS="pass"
      else
        FRESHNESS_STATUS="fail"
      fi
    fi

    emit_architecture_gate_event "$WORKFLOW_MODE_ARCH" "$STAGE" "$VALIDATION_STATUS" "$FRESHNESS_STATUS" "${COMMAND_ID:-}"
    log "INFO" "Architecture gate event emitted (stage=$STAGE validation=$VALIDATION_STATUS freshness=$FRESHNESS_STATUS)"
  else
    log "INFO" "Architecture stage status not applicable for command '$COMMAND_NAME'"
  fi
else
  log "INFO" "Architecture stage status skipped (status != success, missing feature dir, or GBM_SKIP_ARCH_STAGE_HOOK=true)"
fi

# 6. SESSION STATE (non-blocking) — preserves workflow continuity across context compaction
# ----------------------------------------------------------------------------
log "INFO" "=== Phase 6: Session State ==="
if [ -n "$COMMAND_NAME" ] && [ "${GBM_SKIP_SESSION_STATE:-}" != "true" ]; then
  GBM_ROOT_SS="$(find_gbm_root "${FEATURE_DIR:-$PWD}" 2>/dev/null || echo "")"
  if [ -n "$GBM_ROOT_SS" ]; then
    SESSION_STATE_FILE="$GBM_ROOT_SS/.gobuildme/session-state.md"
    FEATURE_SLUG_SS=""
    WORKFLOW_MODE_SS="unknown"
    NEXT_COMMAND_SS=""
    PHASE_OUTCOME_SS=""
    RESUME_STATE_LOADED="false"
    WORKFLOW_SUMMARY_LOADED="false"
    CURRENT_STAGE_SS=""
    CONTINUATION_REASON_SS=""
    CONTINUATION_ITEMS_SS=""

    if [ -n "$FEATURE_DIR" ]; then
      refresh_readiness_state_for_path "$COMMAND_NAME" "$STATUS" "$FEATURE_DIR"
      refresh_resume_state_for_feature_dir "$FEATURE_DIR"
      PYTHON_CMD_SS="$(resolve_gobuildme_python_cmd || true)"
      FEATURE_SLUG_SS="$(feature_slug_from_dir "$FEATURE_DIR" 2>/dev/null || echo "")"
      WORKFLOW_MODE_SS="$(resolve_feature_workflow_mode "$FEATURE_DIR" 2>/dev/null || echo "unknown")"
      HARNESS_STATUS_WRAPPER_SS="$SCRIPT_DIR/gbm-harness.sh"
      WORKFLOW_READINESS_FILE_SS="$FEATURE_DIR/validation/workflow-readiness.json"
      RESUME_STATE_FILE_SS="$FEATURE_DIR/verification/resume-state.json"
      if [ -n "$PYTHON_CMD_SS" ] && [ -x "$HARNESS_STATUS_WRAPPER_SS" ]; then
        FINAL_STATUS_FILE_SS="$(mktemp "${TMPDIR:-/tmp}/gbm-final-status.XXXXXX")"
        if "$HARNESS_STATUS_WRAPPER_SS" final-status --feature-dir "$FEATURE_DIR" --json >"$FINAL_STATUS_FILE_SS" 2>/dev/null; then
          WORKFLOW_SUMMARY_LOADED="true"
          RESUME_STATE_LOADED="true"
          FEATURE_SLUG_SS="$("$PYTHON_CMD_SS" - "$FINAL_STATUS_FILE_SS" <<'PY' 2>/dev/null || echo ""
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
try:
    payload = json.loads(path.read_text(encoding="utf-8"))
except Exception:
    payload = {}
print(str(payload.get("feature") or "").strip())
PY
)"
          WORKFLOW_MODE_SS="$("$PYTHON_CMD_SS" - "$FINAL_STATUS_FILE_SS" <<'PY' 2>/dev/null || echo ""
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
try:
    payload = json.loads(path.read_text(encoding="utf-8"))
except Exception:
    payload = {}
print(str(payload.get("workflow_mode") or "").strip())
PY
)"
          NEXT_COMMAND_SS="$("$PYTHON_CMD_SS" - "$FINAL_STATUS_FILE_SS" <<'PY' 2>/dev/null || echo ""
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
try:
    payload = json.loads(path.read_text(encoding="utf-8"))
except Exception:
    payload = {}
print(str(payload.get("recommended_next_command") or "").strip())
PY
)"
          CONTINUATION_REASON_SS="$("$PYTHON_CMD_SS" - "$FINAL_STATUS_FILE_SS" <<'PY' 2>/dev/null || echo ""
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
try:
    payload = json.loads(path.read_text(encoding="utf-8"))
except Exception:
    payload = {}
reason = str(payload.get("continuation_reason") or "").strip()
if reason:
    print(reason)
    raise SystemExit(0)
reasons = payload.get("blocking_reasons") or []
if isinstance(reasons, list) and reasons:
    rendered = []
    for entry in reasons:
        if isinstance(entry, dict):
            message = str(entry.get("message") or "").strip()
        else:
            message = str(entry).strip()
        if message:
            rendered.append(message)
    if rendered:
        shown = rendered[:3]
        summary = "; ".join(shown)
        remaining = len(rendered) - len(shown)
        if remaining > 0:
            summary = f"{summary}; +{remaining} more"
        print(summary)
PY
)"
          CONTINUATION_ITEMS_SS="$("$PYTHON_CMD_SS" - "$FINAL_STATUS_FILE_SS" <<'PY' 2>/dev/null || echo ""
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
try:
    payload = json.loads(path.read_text(encoding="utf-8"))
except Exception:
    payload = {}
items = payload.get("continuation_items") or payload.get("warnings") or []
if not isinstance(items, list):
    items = []
rendered = []
for item in items:
    if isinstance(item, dict):
        value = str(item.get("message") or "").strip()
    else:
        value = str(item).strip()
    if value:
        rendered.append(value)
print("; ".join(rendered))
PY
)"
          PHASE_OUTCOME_SS="$("$PYTHON_CMD_SS" - "$FINAL_STATUS_FILE_SS" <<'PY' 2>/dev/null || echo ""
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
try:
    payload = json.loads(path.read_text(encoding="utf-8"))
except Exception:
    payload = {}
print(str(payload.get("workflow_status") or payload.get("phase_outcome") or "").strip())
PY
)"
          CURRENT_STAGE_SS="$("$PYTHON_CMD_SS" - "$FINAL_STATUS_FILE_SS" <<'PY' 2>/dev/null || echo ""
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
try:
    payload = json.loads(path.read_text(encoding="utf-8"))
except Exception:
    payload = {}
print(str(payload.get("current_stage") or "").strip())
PY
)"
        fi
        rm -f "$FINAL_STATUS_FILE_SS"
      fi
      if [ "$WORKFLOW_SUMMARY_LOADED" = "true" ]; then
        :
      elif [ -n "$PYTHON_CMD_SS" ] && [ -f "$WORKFLOW_READINESS_FILE_SS" ]; then
        WORKFLOW_SUMMARY_LOADED="true"
        RESUME_STATE_LOADED="true"
        NEXT_COMMAND_SS="$("$PYTHON_CMD_SS" - "$WORKFLOW_READINESS_FILE_SS" <<'PY' 2>/dev/null || echo ""
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
try:
    payload = json.loads(path.read_text(encoding="utf-8"))
except Exception:
    payload = {}
print(str(payload.get("recommended_next_command") or "").strip())
PY
)"
        CONTINUATION_REASON_SS="$("$PYTHON_CMD_SS" - "$WORKFLOW_READINESS_FILE_SS" <<'PY' 2>/dev/null || echo ""
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
try:
    payload = json.loads(path.read_text(encoding="utf-8"))
except Exception:
    payload = {}
reasons = payload.get("blocking_reasons") or []
if isinstance(reasons, list) and reasons:
    rendered = []
    for entry in reasons:
        if isinstance(entry, dict):
            message = str(entry.get("message") or "").strip()
        else:
            message = str(entry).strip()
        if message:
            rendered.append(message)
    if rendered:
        shown = rendered[:3]
        summary = "; ".join(shown)
        remaining = len(rendered) - len(shown)
        if remaining > 0:
            summary = f"{summary}; +{remaining} more"
        print(summary)
else:
    print("")
PY
)"
        CONTINUATION_ITEMS_SS="$("$PYTHON_CMD_SS" - "$WORKFLOW_READINESS_FILE_SS" <<'PY' 2>/dev/null || echo ""
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
try:
    payload = json.loads(path.read_text(encoding="utf-8"))
except Exception:
    payload = {}
items = payload.get("warnings") or []
if not isinstance(items, list):
    items = []
rendered = []
for item in items:
    if isinstance(item, dict):
        value = str(item.get("message") or "").strip()
    else:
        value = str(item).strip()
    if value:
        rendered.append(value)
print("; ".join(rendered))
PY
)"
        PHASE_OUTCOME_SS="$("$PYTHON_CMD_SS" - "$WORKFLOW_READINESS_FILE_SS" <<'PY' 2>/dev/null || echo ""
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
try:
    payload = json.loads(path.read_text(encoding="utf-8"))
except Exception:
    payload = {}
print(str(payload.get("workflow_status") or "").strip())
PY
)"
        CURRENT_STAGE_SS="$("$PYTHON_CMD_SS" - "$WORKFLOW_READINESS_FILE_SS" <<'PY' 2>/dev/null || echo ""
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
try:
    payload = json.loads(path.read_text(encoding="utf-8"))
except Exception:
    payload = {}
print(str(payload.get("current_stage") or "").strip())
PY
)"
      elif [ -n "$PYTHON_CMD_SS" ] && [ -f "$RESUME_STATE_FILE_SS" ]; then
        RESUME_STATE_LOADED="true"
        CURRENT_STAGE_SS=""
        NEXT_COMMAND_SS="$("$PYTHON_CMD_SS" - "$RESUME_STATE_FILE_SS" <<'PY' 2>/dev/null || echo ""
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
try:
    payload = json.loads(path.read_text(encoding="utf-8"))
except Exception:
    payload = {}
continuation = payload.get("continuation", {}) if isinstance(payload, dict) else {}
next_command = continuation.get("mandatory_next_command") or payload.get("recommended_next_command") or ""
print(next_command)
PY
)"
        CONTINUATION_REASON_SS="$("$PYTHON_CMD_SS" - "$RESUME_STATE_FILE_SS" <<'PY' 2>/dev/null || echo ""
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
        CONTINUATION_ITEMS_SS="$("$PYTHON_CMD_SS" - "$RESUME_STATE_FILE_SS" <<'PY' 2>/dev/null || echo ""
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
print("; ".join(str(item).strip() for item in items if str(item).strip()))
PY
)"
        PHASE_OUTCOME_SS="$("$PYTHON_CMD_SS" - "$RESUME_STATE_FILE_SS" <<'PY' 2>/dev/null || echo ""
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
try:
    payload = json.loads(path.read_text(encoding="utf-8"))
except Exception:
    payload = {}
print(str(payload.get("phase_outcome") or "").strip())
PY
)"
      fi
    fi
    if [ -z "$FEATURE_SLUG_SS" ]; then
      FEATURE_SLUG_SS="$(git -C "$GBM_ROOT_SS" rev-parse --abbrev-ref HEAD 2>/dev/null || echo "")"
    fi

    if [ "$RESUME_STATE_LOADED" != "true" ]; then
      # Fallback when resume-state.json is unavailable.
      case "$COMMAND_NAME" in
        gbm.request)      NEXT_COMMAND_SS="/gbm.specify" ;;
        gbm.specify)      NEXT_COMMAND_SS="/gbm.clarify or /gbm.plan" ;;
        gbm.clarify)      NEXT_COMMAND_SS="/gbm.plan" ;;
        gbm.plan)         NEXT_COMMAND_SS="/gbm.tasks" ;;
        gbm.tasks)        NEXT_COMMAND_SS="/gbm.analyze or /gbm.implement" ;;
        gbm.analyze)      NEXT_COMMAND_SS="/gbm.implement" ;;
        gbm.implement)    NEXT_COMMAND_SS="/gbm.verify" ;;
        gbm.tests|gbm.verify) NEXT_COMMAND_SS="/gbm.review" ;;
        gbm.review)       NEXT_COMMAND_SS="/gbm.push" ;;
        gbm.lite.request) NEXT_COMMAND_SS="/gbm.lite.plan" ;;
        gbm.lite.plan)    NEXT_COMMAND_SS="/gbm.lite.implement" ;;
        gbm.lite.implement) NEXT_COMMAND_SS="/gbm.lite.push" ;;
        gbm.quickfix)     NEXT_COMMAND_SS="" ;;
        gbm.architecture) NEXT_COMMAND_SS="/gbm.request (if new feature) or resume current command" ;;
        *)                NEXT_COMMAND_SS="(check tasks.md)" ;;
      esac
    fi

    TIMESTAMP_SS="$(date -u '+%Y-%m-%d %H:%M:%S UTC' 2>/dev/null || date '+%Y-%m-%d %H:%M:%S')"
    FEATURE_DIR_REL="${FEATURE_DIR#$GBM_ROOT_SS/}"
    DISPLAY_STATUS_SS="$STATUS"
    if [ -n "$PHASE_OUTCOME_SS" ]; then
      DISPLAY_STATUS_SS="$PHASE_OUTCOME_SS"
    fi

    {
      echo "<!-- GoBuildMe Session State — auto-generated by post-command-hook; do not edit manually -->"
      echo "<!-- Injected after context compaction to preserve workflow continuity -->"
      echo ""
      echo "## GoBuildMe Workflow State"
      echo ""
      echo "**Last command**: \`$COMMAND_NAME\` (${DISPLAY_STATUS_SS})"
      [ -n "$FEATURE_SLUG_SS" ] && echo "**Feature**: \`$FEATURE_SLUG_SS\`"
      [ -n "$FEATURE_DIR_REL" ] && echo "**Feature directory**: \`$FEATURE_DIR_REL\`"
      echo "**Workflow mode**: $WORKFLOW_MODE_SS"
      [ -n "${CURRENT_STAGE_SS:-}" ] && echo "**Current stage**: \`$CURRENT_STAGE_SS\`"
      echo "**Updated**: $TIMESTAMP_SS"
      echo ""
      echo "### Next expected command"
      if [ -n "$NEXT_COMMAND_SS" ]; then
        echo "$NEXT_COMMAND_SS"
      else
        echo "None — deterministic continuation is currently clear."
      fi
      if [ -n "$CONTINUATION_REASON_SS" ] || [ -n "$CONTINUATION_ITEMS_SS" ]; then
        echo ""
        echo "### Continuation summary"
        [ -n "$CONTINUATION_REASON_SS" ] && echo "- Reason: $CONTINUATION_REASON_SS"
        [ -n "$CONTINUATION_ITEMS_SS" ] && echo "- Remaining: $CONTINUATION_ITEMS_SS"
      fi
      echo ""
      echo "### Freshness contract"
      echo "- Constitution: reload only if \`.gobuildme/policies/constitution.md\` was modified since last load"
      echo "- Architecture: reload only if \`.gobuildme/docs/technical/architecture/\` was modified since last load"
      echo "- Feature artifacts: \`request.md\`, \`spec.md\`, \`plan.md\`, \`tasks.md\` — reload only when advancing to a new command step"
      echo "- DO NOT do a full 'Clean Context + Reload' between commands — preserve working context"
    } > "$SESSION_STATE_FILE" 2>/dev/null || true
    log "INFO" "Session state written to $SESSION_STATE_FILE"
  else
    log "INFO" "Session state skipped: could not locate GoBuildMe root"
  fi
else
  log "INFO" "Session state skipped (no command name or GBM_SKIP_SESSION_STATE=true)"
fi

ACTIVE_STATE_ROOT="${GBM_ROOT_SS:-}"
if [ -z "$ACTIVE_STATE_ROOT" ]; then
  ACTIVE_STATE_ROOT="$(find_gbm_root "${FEATURE_DIR:-$PWD}" 2>/dev/null || echo "")"
fi
if [ -n "$ACTIVE_STATE_ROOT" ] && [ -n "$COMMAND_NAME" ]; then
  ACTIVE_STATE_RESULT="$(update_active_command_state_for_project_root "$ACTIVE_STATE_ROOT" "$COMMAND_NAME" "$STATUS" "${FEATURE_DIR:-}" 2>/dev/null || echo "")"
  case "$ACTIVE_STATE_RESULT" in
    armed:*)
      NEXT_ACTIVE_COMMAND="${ACTIVE_STATE_RESULT#armed:}"
      log "INFO" "Active command state advanced to $NEXT_ACTIVE_COMMAND"
      set_active_command_env_exports "$ACTIVE_STATE_ROOT"
      ;;
    *)
      clear_active_command_env_exports
      log "INFO" "Active command state cleared for $COMMAND_NAME"
      ;;
  esac
else
  clear_active_command_env_exports
fi

log "INFO" "post-command-hook.sh completed successfully"
if [ "$HOOK_FAILURE" = true ]; then
  log "ERROR" "$HOOK_FAILURE_REASON"
  exit 1
fi
exit 0
