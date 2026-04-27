#!/usr/bin/env bash
# Purpose : Validate that generated command surfaces match the configured agent's capability class.
# Why     : Prevents broken installs where an agent's command directory is missing, empty,
#           or incompatible with the declared delivery mode.
# How     : Reads config.yaml for agent + delivery_mode, looks up capability class,
#           then checks that expected artifacts exist (or fail fast for unsupported combos).
# Exit    : 0 = all checks passed; 1 = one or more checks failed.
#
# Usage:
#   check-tool-capabilities.sh [--project-root <path>] [--json]
#
# Flags:
#   --project-root <path>  Root of the target project (default: CWD)
#   --json                 Emit machine-readable JSON summary to stdout

# Bash 3.2 compatible (macOS default shell)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
if [ -f "$SCRIPT_DIR/common.sh" ]; then
  # shellcheck source=/dev/null
  source "$SCRIPT_DIR/common.sh"
fi
PROJECT_ROOT=""
JSON_OUTPUT=0

# ── Argument parsing ──────────────────────────────────────────────────────────
while [ $# -gt 0 ]; do
  case "$1" in
    --project-root)
      PROJECT_ROOT="$2"
      shift 2
      ;;
    --json)
      JSON_OUTPUT=1
      shift
      ;;
    *)
      echo "Unknown flag: $1" >&2
      exit 1
      ;;
  esac
done

if [ -z "$PROJECT_ROOT" ]; then
  PROJECT_ROOT="$(pwd)"
fi

CONFIG="$PROJECT_ROOT/.gobuildme/config.yaml"
MANIFEST="$PROJECT_ROOT/.gobuildme/manifest.json"
FAIL=0
WARNINGS=""
ERRORS=""
AGENT=""
DELIVERY_MODE=""
CAPABILITY=""

# ── Helpers ───────────────────────────────────────────────────────────────────
log_error() {
  ERRORS="${ERRORS}  ❌ $1\n"
  FAIL=1
}

log_warn() {
  WARNINGS="${WARNINGS}  ⚠️  $1\n"
}

log_pass() {
  if [ "$JSON_OUTPUT" -eq 0 ]; then
    echo "  ✅ $1"
  fi
}

# ── Capability lookup (Bash 3.2: no associative arrays) ───────────────────────
# Format: "<agent>:<capability>:<command_dir>:<format>"
CAPABILITY_TABLE="
auggie:adapter:.augment/commands/:md
claude:adapter:.claude/commands/:md
codex:adapter:.codex/prompts/:md
copilot:adapter:.github/prompts/:md
cursor:adapter:.cursor/commands/:md
cursor-agent:adapter:.cursor/commands/:md
gemini:adapter:.gemini/commands/:toml
kilocode:adapter:.kilocode/workflows/:md
opencode:adapter:.opencode/command/:md
q:adapter:.amazonq/prompts/:md
qwen:adapter:.qwen/commands/:toml
roo:adapter:.roo/commands/:md
windsurf:adapter:.windsurf/workflows/:md
"

get_capability() {
  local agent_key="$1"
  echo "$CAPABILITY_TABLE" | grep "^${agent_key}:" | cut -d: -f2
}

get_command_dir() {
  local agent_key="$1"
  echo "$CAPABILITY_TABLE" | grep "^${agent_key}:" | cut -d: -f3
}

get_format() {
  local agent_key="$1"
  echo "$CAPABILITY_TABLE" | grep "^${agent_key}:" | cut -d: -f4
}

# ── Step 1: Read config ───────────────────────────────────────────────────────
if [ ! -f "$CONFIG" ] && [ ! -f "$MANIFEST" ]; then
  log_error "config.yaml/manifest.json not found under $PROJECT_ROOT/.gobuildme — run 'gobuildme init' first"
  if [ "$JSON_OUTPUT" -eq 1 ]; then
    printf '{"status":"FAIL","agent":"","capability":"","errors":["config.yaml/manifest.json not found"],"warnings":[]}\n'
  else
    printf "%b" "$ERRORS"
    echo "❌ Capability check FAILED"
  fi
  exit 1
fi

# Extract agent from config.yaml, falling back to legacy manifest (portable, no jq required)
if [ -f "$CONFIG" ] && declare -F _read_config_yaml_section_value >/dev/null 2>&1; then
  AGENT="$(_read_config_yaml_section_value "$CONFIG" "agent" "id" 2>/dev/null | head -1 || echo "")"
  DELIVERY_MODE="$(_read_config_yaml_section_value "$CONFIG" "agent" "delivery_mode" 2>/dev/null | head -1 || echo "")"
fi
if [ -z "$AGENT" ] && [ -f "$MANIFEST" ]; then
  AGENT=$( (grep '"agent"' "$MANIFEST" || true) | head -1 | sed 's/.*"agent"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/' )
fi
if [ -z "$DELIVERY_MODE" ] && [ -f "$MANIFEST" ]; then
  DELIVERY_MODE=$( (grep '"delivery_mode"' "$MANIFEST" || true) | head -1 | sed 's/.*"delivery_mode"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/' )
fi

# Default delivery mode if not set
if [ -z "$DELIVERY_MODE" ]; then
  DELIVERY_MODE="commands"
fi

if [ -z "$AGENT" ]; then
  log_error "Could not read agent from config.yaml or legacy manifest.json"
  if [ "$JSON_OUTPUT" -eq 1 ]; then
    printf '{"status":"FAIL","agent":"","capability":"","errors":["agent not found in config"],"warnings":[]}\n'
  else
    printf "%b" "$ERRORS"
    echo "❌ Capability check FAILED"
  fi
  exit 1
fi

# ── Step 2: Lookup capability class ──────────────────────────────────────────
CAPABILITY=$(get_capability "$AGENT")
COMMAND_DIR=$(get_command_dir "$AGENT")
FORMAT=$(get_format "$AGENT")

if [ -z "$CAPABILITY" ]; then
  # Unknown agent — treat as 'none' (safe default)
  CAPABILITY="none"
  log_warn "Agent '$AGENT' is not in the capability registry. Treating as 'none'."
  log_warn "Update templates/reference/tool-capabilities.md and this script when adding new agents."
fi

# ── Step 3: Validate delivery mode vs capability class ────────────────────────
if [ "$CAPABILITY" = "none" ] && [ "$DELIVERY_MODE" = "commands" ]; then
  log_error "Agent '$AGENT' has capability 'none' — no command surface exists. Cannot use delivery_mode=commands."
  log_error "Init-supported agents: claude, codex, copilot, cursor, auggie (legacy adapters may still validate in existing repos)."
fi

# ── Step 4: Check artifact existence ─────────────────────────────────────────
if [ "$CAPABILITY" = "adapter" ]; then
  TARGET_DIR="$PROJECT_ROOT/$COMMAND_DIR"
  if [ ! -d "$TARGET_DIR" ]; then
    log_error "Command directory missing: $COMMAND_DIR — run 'gobuildme init' to generate command surfaces for '$AGENT'"
  else
    # Count expected command files
    if [ "$FORMAT" = "toml" ]; then
      CMD_COUNT=$(find "$TARGET_DIR" -name "gbm.*.toml" 2>/dev/null | wc -l | tr -d ' ')
    else
      CMD_COUNT=$(find "$TARGET_DIR" -name "gbm.*.md" 2>/dev/null | wc -l | tr -d ' ')
    fi

    if [ "$CMD_COUNT" -eq 0 ]; then
      log_error "Command directory $COMMAND_DIR exists but contains no gbm.* command files — run 'gobuildme init' to regenerate"
    else
      log_pass "Agent '$AGENT' (adapter): $CMD_COUNT command file(s) found in $COMMAND_DIR"
    fi
  fi

elif [ "$CAPABILITY" = "none" ]; then
  # Already handled in step 3 if delivery=commands; nothing more to check
  if [ "$DELIVERY_MODE" != "commands" ]; then
    log_warn "Agent '$AGENT' has capability 'none' — no command surface will be generated or maintained."
  fi
fi

# ── Step 5: Emit results ──────────────────────────────────────────────────────
if [ "$JSON_OUTPUT" -eq 1 ]; then
  # Build JSON arrays from newline-delimited strings
  err_json="[]"
  warn_json="[]"

  if [ -n "$ERRORS" ]; then
    # Simple single-error encoding (avoid jq dependency)
    err_line=$(printf "%b" "$ERRORS" | grep -v '^$' | head -5 | sed 's/["\]/\\&/g; s/.*/"&"/' | tr '\n' ',' | sed 's/,$//')
    err_json="[$err_line]"
  fi

  if [ -n "$WARNINGS" ]; then
    warn_line=$(printf "%b" "$WARNINGS" | grep -v '^$' | head -5 | sed 's/["\]/\\&/g; s/.*/"&"/' | tr '\n' ',' | sed 's/,$//')
    warn_json="[$warn_line]"
  fi

  STATUS="PASS"
  if [ "$FAIL" -ne 0 ]; then
    STATUS="FAIL"
  fi

  printf '{"status":"%s","agent":"%s","capability":"%s","delivery_mode":"%s","errors":%s,"warnings":%s}\n' \
    "$STATUS" "$AGENT" "$CAPABILITY" "$DELIVERY_MODE" "$err_json" "$warn_json"
else
  if [ -n "$WARNINGS" ]; then
    printf "%b" "$WARNINGS"
  fi
  if [ -n "$ERRORS" ]; then
    printf "%b" "$ERRORS"
  fi

  if [ "$FAIL" -eq 0 ]; then
    echo "✅ Tool capability check passed (agent=$AGENT, capability=$CAPABILITY, delivery=$DELIVERY_MODE)"
  else
    echo "❌ Tool capability check FAILED (agent=$AGENT, capability=$CAPABILITY, delivery=$DELIVERY_MODE)"
  fi
fi

exit $FAIL
