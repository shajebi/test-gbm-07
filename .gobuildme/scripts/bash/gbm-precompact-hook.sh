#!/usr/bin/env bash
# Purpose : PreCompact hook — inject GoBuildMe session state into Claude Code context after compaction.
# Why     : Context compaction resets the window. Injecting session-state.md restores workflow position
#           so the agent knows where it is in the SDD pipeline without a full reload.
# How     : Reads .gobuildme/session-state.md from the nearest GBM root and prints to stdout.
#           Claude Code includes stdout in the compacted context.
#
# Usage (registered in .claude/settings.json):
#   { "type": "command", "command": "bash .gobuildme/scripts/bash/gbm-precompact-hook.sh" }
#
# Environment Variables:
#   GOBUILDME_TARGET_ROOT   Override nearest .gobuildme/ location

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Find nearest GoBuildMe root (walk up from CWD)
find_gbm_root() {
  local dir="${GOBUILDME_TARGET_ROOT:-}"
  if [ -n "$dir" ] && [ -d "$dir/.gobuildme" ]; then
    echo "$dir"
    return 0
  fi
  dir="$PWD"
  while [ -n "$dir" ] && [ "$dir" != "/" ]; do
    if [ -d "$dir/.gobuildme" ]; then
      echo "$dir"
      return 0
    fi
    dir="$(dirname "$dir")"
  done
  [ -d "/.gobuildme" ] && echo "/" && return 0
  echo ""
  return 1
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

refresh_session_state_from_runtime() {
  local gbm_root="$1"
  local python_cmd=""

  [ -n "$gbm_root" ] || return 0
  [ -d "$gbm_root/.gobuildme" ] || return 0

  python_cmd="$(resolve_gobuildme_python_cmd || true)"
  [ -n "$python_cmd" ] || return 0

  invoke_gobuildme_python - "$gbm_root" "$PWD" >/dev/null 2>&1 <<'PY' || true
import os
import sys
from datetime import datetime, timezone
from pathlib import Path

from gobuildme_cli.harness.action_policy import _detect_feature_context, refresh_resume_state_for_feature
from gobuildme_cli.harness.autonomy_controller import derive_autonomy_decision, render_session_state_markdown

gbm_root = Path(sys.argv[1]).resolve()
cwd = Path(sys.argv[2]).resolve()
session_state_file = gbm_root / ".gobuildme" / "session-state.md"
context = _detect_feature_context(gbm_root, cwd)
if not context.has_feature or context.feature_dir is None:
    raise SystemExit(0)

state = refresh_resume_state_for_feature(context.feature_dir, context.feature_slug, context.workflow_mode)
try:
    feature_dir_rel = str(context.feature_dir.relative_to(gbm_root))
except ValueError:
    feature_dir_rel = str(context.feature_dir)
decision = derive_autonomy_decision(
    feature=context.feature_slug,
    project_root=gbm_root,
    feature_dir=context.feature_dir,
    scope_key=context.feature_slug,
    execution_mode=context.execution_mode,
    state=state,
    for_compaction=True,
)
session_state_file.write_text(
    render_session_state_markdown(
        feature=context.feature_slug,
        feature_dir_relative=feature_dir_rel,
        workflow_mode=context.workflow_mode,
        execution_mode=context.execution_mode,
        last_command=state.last_completed_command.lstrip("/") if state.last_completed_command else "unknown",
        current_stage=state.current_stage,
        phase_outcome=state.phase_outcome or "current",
        decision=decision,
        state=state,
        generated_by="precompact hook",
    ),
    encoding="utf-8",
)
PY
}

active_gbm_session_exists() {
  local gbm_root="$1"
  local python_cmd=""
  local result=""

  [ -n "$gbm_root" ] || return 1
  [ -d "$gbm_root/.gobuildme" ] || return 1

  python_cmd="$(resolve_gobuildme_python_cmd || true)"
  [ -n "$python_cmd" ] || return 1

  result="$(invoke_gobuildme_python - "$gbm_root" <<'PY' 2>/dev/null || true
import sys
from pathlib import Path

from gobuildme_cli.harness.autonomy_controller import load_active_command_state

project_root = Path(sys.argv[1]).resolve()
state = load_active_command_state(project_root)
if state is not None and str(state.command_name or "").strip().startswith("gbm."):
    print("active")
PY
)"
  [ "$result" = "active" ]
}

GBM_ROOT="$(find_gbm_root 2>/dev/null || echo "")"
if [ -z "$GBM_ROOT" ]; then
  # No GoBuildMe project found; output nothing (silent pass)
  exit 0
fi

if ! active_gbm_session_exists "$GBM_ROOT"; then
  exit 0
fi

SESSION_STATE="$GBM_ROOT/.gobuildme/session-state.md"
refresh_session_state_from_runtime "$GBM_ROOT"
if [ ! -f "$SESSION_STATE" ]; then
  # No session state yet (first command not run); output nothing
  exit 0
fi

# Print the session state to stdout — Claude Code will inject this text
# into the context summary after compaction
cat "$SESSION_STATE"
