#!/usr/bin/env bash
# Purpose : Execute test suites across supported language stacks.
# Why     : Provides a single consistent entry point for `/tests` and CI gates,
#           reporting machine-readable metadata while tolerating missing tools.
# How     : Detects active ecosystems, delegates to best-known runners, and
#           aggregates structured results optionally returned as JSON.
set -euo pipefail

script_dir="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -f "$script_dir/common.sh" ]]; then
  # shellcheck disable=SC1091
  source "$script_dir/common.sh"
fi

# run-tests.sh --json [--threshold <pct>]

# Flags configure output mode; threshold is reserved for future gating.
JSON=false
THRESHOLD=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --json) JSON=true; shift ;;
    --threshold) THRESHOLD="$2"; shift 2 ;;
    --help|-h) echo "Usage: $0 [--json] [--threshold <percent>]"; exit 0 ;;
    *) shift ;;
  esac
done

# Tests must run from repo root to respect config discovery.
repo_root=$(git rev-parse --show-toplevel 2>/dev/null || pwd)
cd "$repo_root"

detected=()
results=()
OVERALL_RC=0

# Run a command if the tool exists, capturing exit status for reporting.
run_cmd() {
  local name="$1"; shift
  local cmd=("$@")
  local ok=127
  if command -v ${cmd[0]} >/dev/null 2>&1 || [[ ${cmd[0]} == npm || ${cmd[0]} == yarn || ${cmd[0]} == pnpm || ${cmd[0]} == bun ]]; then
    if $JSON; then
      local stdout_log stderr_log
      stdout_log=$(mktemp)
      stderr_log=$(mktemp)
      set +e
      "${cmd[@]}" >"$stdout_log" 2>"$stderr_log"
      ok=$?
      set -e
      rm -f "$stdout_log" "$stderr_log"
    else
      set +e
      "${cmd[@]}"
      ok=$?
      set -e
    fi
  fi
  results+=("{\"name\":\"$name\",\"command\":\"$(printf '%q ' "${cmd[@]}")\",\"exit_code\":$ok}")
  if [[ $ok -ne 0 && $ok -ne 127 && $OVERALL_RC -eq 0 ]]; then
    OVERALL_RC=$ok
  fi
}

run_test_cmd() {
  local name="$1"; shift
  run_cmd "$name" "$@"
}

run_configured_suite() {
  local kind="${1:-full}"
  shift || true
  type run_test_runner_contract >/dev/null 2>&1 || return 3

  local payload=""
  set +e
  payload="$(run_test_runner_contract "$kind" "$@" 2>/dev/null)"
  local exit_code=$?
  set -e
  if [[ "$exit_code" -eq 3 || "$exit_code" -eq 4 ]]; then
    return "$exit_code"
  fi
  [[ -n "$payload" ]] || return "$exit_code"

  local python_json_cmd
  python_json_cmd="$(resolve_python_cmd || true)"
  [[ -n "$python_json_cmd" ]] || python_json_cmd="python3"

  local runner_name command_display
  runner_name=$("$python_json_cmd" -c 'import json,sys; data=json.loads(sys.stdin.read()); print(data.get("runner","configured"))' <<<"$payload" 2>/dev/null || echo "configured")
  command_display=$("$python_json_cmd" -c 'import json,shlex,sys; data=json.loads(sys.stdin.read()); print(" ".join(shlex.quote(part) for part in data.get("command",[])))' <<<"$payload" 2>/dev/null || echo "")
  detected+=("configured-$runner_name")
  results+=("{\"name\":\"configured-$runner_name\",\"command\":\"$command_display\",\"exit_code\":$exit_code}")
  if [[ $exit_code -ne 0 && $exit_code -ne 3 && $exit_code -ne 4 && $OVERALL_RC -eq 0 ]]; then
    OVERALL_RC=$exit_code
  fi
  return "$exit_code"
}

resolve_python_cmd() {
  if [[ -x ".venv/bin/python" ]]; then
    printf '%s\n' ".venv/bin/python"
  elif command -v python3 >/dev/null 2>&1; then
    command -v python3
  elif command -v python >/dev/null 2>&1; then
    command -v python
  else
    return 1
  fi
}

# Detect runners based on manifest files.
has_py=false
if [[ -f pyproject.toml || -f pytest.ini || -f setup.py || -f tox.ini || -f conftest.py || -f requirements.txt || -f requirements-dev.txt ]]; then
  has_py=true
elif [[ -d tests ]] && find tests -type f \( -name '*.py' -o -name 'conftest.py' \) 2>/dev/null | grep -q .; then
  has_py=true
fi
has_node=false; [[ -f package.json ]] && has_node=true
has_go=false; [[ -f go.mod ]] && has_go=true
has_rust=false; [[ -f Cargo.toml ]] && has_rust=true
has_maven=false; [[ -f pom.xml ]] && has_maven=true
has_gradle=false; [[ -f build.gradle || -f build.gradle.kts || -f gradlew ]] && has_gradle=true
has_php=false; [[ -f composer.json ]] && has_php=true

if run_configured_suite full; then
  detected_json=$(printf '%s\n' "${detected[@]}" | sed '/^$/d' | awk '{print "\""$0"\""}' | paste -sd, - | sed 's/^/[/' | sed 's/$/]/')
  results_json=$(printf '%s\n' "${results[@]}" | paste -sd, - | sed 's/^/[/' | sed 's/$/]/')
  [[ -z "$detected_json" ]] && detected_json="[]"
  [[ -z "$results_json" ]] && results_json="[]"
  out=$(printf '{\n  "detected": %s,\n  "results": %s\n}\n' "$detected_json" "$results_json")
  if $JSON; then
    printf '%s\n' "$out"
  else
    echo "$out" | sed 's/,/\n  /g'
  fi
  exit "$OVERALL_RC"
else
  contract_exit=$?
  if [[ "$contract_exit" -ne 3 && "$contract_exit" -ne 4 ]]; then
    detected_json=$(printf '%s\n' "${detected[@]}" | sed '/^$/d' | awk '{print "\""$0"\""}' | paste -sd, - | sed 's/^/[/' | sed 's/$/]/')
    results_json=$(printf '%s\n' "${results[@]}" | paste -sd, - | sed 's/^/[/' | sed 's/$/]/')
    [[ -z "$detected_json" ]] && detected_json="[]"
    [[ -z "$results_json" ]] && results_json="[]"
    out=$(printf '{\n  "detected": %s,\n  "results": %s\n}\n' "$detected_json" "$results_json")
    if $JSON; then
      printf '%s\n' "$out"
    else
      echo "$out" | sed 's/,/\n  /g'
    fi
    exit "$OVERALL_RC"
  fi
fi

$has_py && detected+=("python-pytest")
$has_node && detected+=("node")
$has_go && detected+=("go")
$has_rust && detected+=("rust")
$has_maven && detected+=("maven")
$has_gradle && detected+=("gradle")
$has_php && detected+=("php")

# Run tests per env (best-effort, with coverage if common tools exist).
if $has_py; then
  PYTHON_CMD="$(resolve_python_cmd || true)"
  # Prefer the resolved interpreter so venv-only pytest works without a PATH binary.
  if [[ -n "$PYTHON_CMD" ]] && "$PYTHON_CMD" -m pytest --version >/dev/null 2>&1; then
    if "$PYTHON_CMD" -c 'import pytest_cov' 2>/dev/null; then
      run_test_cmd pytest "$PYTHON_CMD" -m pytest --maxfail=1 --disable-warnings --cov --cov-report=term-missing
    else
      run_test_cmd pytest "$PYTHON_CMD" -m pytest --maxfail=1 --disable-warnings -q
    fi
  else
    results+=("{\"name\":\"pytest\",\"command\":\"python -m pytest\",\"exit_code\":127}")
  fi
fi

if $has_node; then
  if command -v pnpm >/dev/null 2>&1; then run_test_cmd node-pnpm pnpm test --silent; fi
  if command -v yarn >/dev/null 2>&1; then run_test_cmd node-yarn yarn test --silent; fi
  if command -v npm >/dev/null 2>&1; then run_test_cmd node-npm npm test --silent; fi
  # Fallback: common test frameworks
  if command -v npx >/dev/null 2>&1; then
    if [ -f node_modules/.bin/jest ] || npx --yes jest --help >/dev/null 2>&1; then run_test_cmd node-jest npx --yes jest --coverage; fi
    if [ -f node_modules/.bin/vitest ] || npx --yes vitest --help >/dev/null 2>&1; then run_test_cmd node-vitest npx --yes vitest run; fi
    if [ -f node_modules/.bin/mocha ] || npx --yes mocha --help >/dev/null 2>&1; then run_test_cmd node-mocha npx --yes mocha; fi
  fi
fi

if $has_go; then
  run_test_cmd go go test ./...
fi

if $has_rust; then
  run_test_cmd rust cargo test --all --quiet
fi

if $has_maven; then
  run_test_cmd maven mvn -q -DskipITs=false test
fi

if $has_gradle; then
  if [[ -x ./gradlew ]]; then run_test_cmd gradle ./gradlew test --console=plain; else run_test_cmd gradle gradle test --console=plain; fi
fi

if $has_php; then
  # Common: phpunit or pest via composer scripts
  if command -v composer >/dev/null 2>&1; then
    if composer run -l 2>/dev/null | rg -q ' test'; then run_test_cmd php-composer composer test; fi
  fi
  if command -v phpunit >/dev/null 2>&1; then run_test_cmd phpunit phpunit; fi
  if command -v pest >/dev/null 2>&1; then run_test_cmd pest pest; fi
fi

# Output aggregated metadata for humans or automation.
detected_json=$(printf '%s\n' "${detected[@]}" | sed '/^$/d' | awk '{print "\""$0"\""}' | paste -sd, - | sed 's/^/[/' | sed 's/$/]/')
results_json=$(printf '%s\n' "${results[@]}" | paste -sd, - | sed 's/^/[/' | sed 's/$/]/')
[[ -z "$detected_json" ]] && detected_json="[]"
[[ -z "$results_json" ]] && results_json="[]"
out=$(printf '{\n  "detected": %s,\n  "results": %s\n}\n' "$detected_json" "$results_json")

if $JSON; then
  printf '%s\n' "$out"
else
  echo "$out" | sed 's/,/\n  /g'
fi

exit "$OVERALL_RC"
