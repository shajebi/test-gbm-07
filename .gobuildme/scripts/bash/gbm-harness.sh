#!/usr/bin/env bash
# Purpose : Wrapper for gobuildme harness commands with resilient runtime resolution.
# Why     : Templates/CI call a stable shell entrypoint even when venv is not activated.
# How     : Resolves execution in this order:
#           1) <git-root>/.venv/bin/gobuildme
#           2) gobuildme from PATH
#           3) uv run gobuildme
#           4) local source checkout via python -m gobuildme_cli (dev only)

set -euo pipefail

RED='\033[0;31m'
NC='\033[0m'
RUNNER_PYTHONPATH=""

usage() {
  cat <<'EOF'
GoBuildMe Harness Wrapper

Usage:
  gbm-harness.sh progress seed <feature> <persona> [participants...]
  gbm-harness.sh progress update <feature>
  gbm-harness.sh progress show <feature>
  gbm-harness.sh progress checkpoint <feature> [--command-name ...]
  gbm-harness.sh progress restore <feature> [--target ...]
  gbm-harness.sh progress history <feature> [--limit N]
  gbm-harness.sh progress prune <feature> [--keep N|--delete]
  gbm-harness.sh progress sync <feature> [--direction push|fetch]
  gbm-harness.sh task-scope-generate <feature> <task-id> [--run-id rNN]
  gbm-harness.sh worktree-create <feature> <task-id> [--run-id rNN] [--base-ref <ref>]
  gbm-harness.sh worktree-remove <feature> <task-id> --run-id rNN [--delete-branch|--keep-branch] [--force]
  gbm-harness.sh dispatch-task <feature> <task-id> [--run-id rNN] [--persona <id>] [--participant <id> ...]
  gbm-harness.sh workspace-progress-status <epic> [--json]
  gbm-harness.sh integrate-results <feature> [--json]
  gbm-harness.sh design-quality <feature> [--mode auto|full|lite|quickfix] [--enforcement auto|enforce|advisory] [--json]
  gbm-harness.sh finalize-delivery <feature> [--check-only|--auto-commit]
  gbm-harness.sh clean-delivery-history [--check-only|--non-interactive]
  gbm-harness.sh claude-hook [--input-file -|<path>]
EOF
}

resolve_runner() {
  local git_root
  git_root=$(git rev-parse --show-toplevel 2>/dev/null || pwd)
  local repo_src="$git_root/src"
  local venv_cli="$git_root/.venv/bin/gobuildme"

  if [[ -x "$venv_cli" ]]; then
    RUNNER=("$venv_cli")
    return
  fi
  if command -v gobuildme >/dev/null 2>&1; then
    RUNNER=("gobuildme")
    return
  fi
  if command -v uv >/dev/null 2>&1; then
    RUNNER=("uv" "run" "gobuildme")
    return
  fi
  if command -v python3 >/dev/null 2>&1 && [[ -d "$git_root/src" ]]; then
    RUNNER=("python3" "-m" "gobuildme_cli")
    RUNNER_PYTHONPATH="$repo_src"
    return
  fi
  if command -v python >/dev/null 2>&1 && [[ -d "$git_root/src" ]]; then
    RUNNER=("python" "-m" "gobuildme_cli")
    RUNNER_PYTHONPATH="$repo_src"
    return
  fi

  echo -e "${RED}Error: Could not locate gobuildme runtime.${NC}" >&2
  echo "Tried: project .venv, PATH gobuildme, uv run gobuildme, local source python -m gobuildme_cli" >&2
  exit 1
}

translate_progress_command() {
  local sub="$1"
  case "$sub" in
    seed) echo "progress-seed" ;;
    update) echo "progress-update" ;;
    show) echo "progress-show" ;;
    checkpoint) echo "progress-checkpoint" ;;
    restore) echo "progress-restore" ;;
    history) echo "progress-history" ;;
    prune) echo "progress-prune" ;;
    sync) echo "progress-sync" ;;
    *)
      echo -e "${RED}Error: Unknown progress subcommand '$sub'.${NC}" >&2
      usage
      exit 1
      ;;
  esac
}

main() {
  if [[ $# -eq 0 ]]; then
    usage
    exit 1
  fi

  case "$1" in
    -h|--help|help)
      usage
      exit 0
      ;;
  esac

  resolve_runner

  if [[ "$1" == "progress" ]]; then
    if [[ $# -lt 2 ]]; then
      echo -e "${RED}Error: progress requires a subcommand.${NC}" >&2
      usage
      exit 1
    fi
    mapped="$(translate_progress_command "$2")"
    shift 2
    if [[ -n "$RUNNER_PYTHONPATH" ]]; then
      if [[ -n "${PYTHONPATH:-}" ]]; then
        exec env PYTHONPATH="$RUNNER_PYTHONPATH:$PYTHONPATH" "${RUNNER[@]}" harness "$mapped" "$@"
      fi
      exec env PYTHONPATH="$RUNNER_PYTHONPATH" "${RUNNER[@]}" harness "$mapped" "$@"
    fi
    exec "${RUNNER[@]}" harness "$mapped" "$@"
  fi

  # Direct harness command passthrough (e.g., clean-delivery-history).
  if [[ -n "$RUNNER_PYTHONPATH" ]]; then
    if [[ -n "${PYTHONPATH:-}" ]]; then
      exec env PYTHONPATH="$RUNNER_PYTHONPATH:$PYTHONPATH" "${RUNNER[@]}" harness "$@"
    fi
    exec env PYTHONPATH="$RUNNER_PYTHONPATH" "${RUNNER[@]}" harness "$@"
  fi
  exec "${RUNNER[@]}" harness "$@"
}

main "$@"
