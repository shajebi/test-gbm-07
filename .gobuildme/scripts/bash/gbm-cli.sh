#!/usr/bin/env bash
# Purpose : Wrapper for general gobuildme commands with resilient runtime resolution.
# Why     : Phase-critical commands should run through a repo-owned launcher instead of ambient PATH state.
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
GoBuildMe CLI Wrapper

Usage:
  gbm-cli.sh <gobuildme-args...>

Examples:
  gbm-cli.sh verify run --feature-dir "$FEATURE_DIR" --json
  gbm-cli.sh review run --feature-dir "$FEATURE_DIR" --json
  gbm-cli.sh push run --feature-dir "$FEATURE_DIR" --json
  gbm-cli.sh harness final-status --feature-dir "$FEATURE_DIR" --json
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
  if [[ -n "$RUNNER_PYTHONPATH" ]]; then
    if [[ -n "${PYTHONPATH:-}" ]]; then
      exec env PYTHONPATH="$RUNNER_PYTHONPATH:$PYTHONPATH" "${RUNNER[@]}" "$@"
    fi
    exec env PYTHONPATH="$RUNNER_PYTHONPATH" "${RUNNER[@]}" "$@"
  fi
  exec "${RUNNER[@]}" "$@"
}

main "$@"
