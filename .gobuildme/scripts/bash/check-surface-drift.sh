#!/usr/bin/env bash
# Purpose : Audit command/skill surfaces for drift against the installed template set.
# Why     : Prevents push with stale, missing, or orphaned command files that break
#           the agent's workflow surface after a partial upgrade or manual deletion.
# How     : Compares expected gbm.* files (derived from .gobuildme/templates/commands/)
#           against actual files in the agent's command directory.  Also checks
#           manifest version against installed GBM version to surface staleness.
# Exit    : 0 = no blocking drift; 1 = blocking drift detected.
#
# Usage:
#   check-surface-drift.sh [--project-root <path>] [--json] [--warn-only]
#
# Flags:
#   --project-root <path>  Root of the target project (default: CWD)
#   --json                 Emit machine-readable JSON summary to stdout
#   --warn-only            Treat all findings as warnings (non-blocking); useful in CI

# Bash 3.2 compatible (macOS default shell)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
if [ -f "$SCRIPT_DIR/common.sh" ]; then
  # shellcheck source=/dev/null
  source "$SCRIPT_DIR/common.sh"
fi

PROJECT_ROOT=""
JSON_OUTPUT=0
WARN_ONLY=0
FAIL=0
MISSING_COUNT=0
ORPHAN_COUNT=0
STALE_COUNT=0

MISSING_LIST=""
ORPHAN_LIST=""
STALE_LIST=""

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
    --warn-only)
      WARN_ONLY=1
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
TEMPLATES_DIR="$PROJECT_ROOT/.gobuildme/templates/commands"
GBM_ROOT="$PROJECT_ROOT/.gobuildme"

# ── Helpers ───────────────────────────────────────────────────────────────────
emit_pass() {
  [ "$JSON_OUTPUT" -eq 0 ] && echo "  ✅ $1"
  return 0
}

emit_warn() {
  [ "$JSON_OUTPUT" -eq 0 ] && echo "  ⚠️  $1" >&2
  return 0
}

emit_error() {
  [ "$JSON_OUTPUT" -eq 0 ] && echo "  ❌ $1" >&2
  if [ "$WARN_ONLY" -eq 0 ]; then
    FAIL=1
  fi
  return 0
}

# ── Step 1: Validate prerequisites ───────────────────────────────────────────
if [ ! -f "$MANIFEST" ]; then
  if [ "$JSON_OUTPUT" -eq 1 ]; then
    printf '{"status":"FAIL","missing":[],"orphans":[],"stale":[],"errors":["manifest.json not found — run gobuildme init first"]}\n'
  else
    echo "❌ manifest.json not found at $MANIFEST — run 'gobuildme init' first" >&2
  fi
  exit 1
fi

if [ ! -d "$TEMPLATES_DIR" ]; then
  if [ "$JSON_OUTPUT" -eq 1 ]; then
    printf '{"status":"FAIL","missing":[],"orphans":[],"stale":[],"errors":["templates/commands/ directory not found — installation may be incomplete"]}\n'
  else
    echo "❌ Templates directory not found: $TEMPLATES_DIR — installation may be incomplete" >&2
  fi
  exit 1
fi

# ── Step 2: Read agent and determine command directory ────────────────────────
AGENT=""
if [ -f "$CONFIG" ] && declare -F _read_config_yaml_section_value >/dev/null 2>&1; then
  AGENT="$(_read_config_yaml_section_value "$CONFIG" "agent" "id" 2>/dev/null | head -1 || echo "")"
fi
if [ -z "$AGENT" ]; then
  AGENT=$(grep '"agent"' "$MANIFEST" | head -1 | sed 's/.*"agent"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/')
fi
MANIFEST_VERSION=$(grep '"version"' "$MANIFEST" | head -1 | sed 's/.*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/')

if [ -z "$AGENT" ]; then
  emit_error "Could not read agent from config.yaml or legacy manifest.json"
  exit 1
fi

# Capability registry: agent -> command_dir:format
CAPABILITY_TABLE="
auggie:.augment/commands/:md
claude:.claude/commands/:md
codex:.codex/prompts/:md
copilot:.github/prompts/:md
cursor:.cursor/commands/:md
cursor-agent:.cursor/commands/:md
gemini:.gemini/commands/:toml
kilocode:.kilocode/workflows/:md
opencode:.opencode/command/:md
q:.amazonq/prompts/:md
qwen:.qwen/commands/:toml
roo:.roo/commands/:md
windsurf:.windsurf/workflows/:md
"

COMMAND_DIR_REL=$(echo "$CAPABILITY_TABLE" | grep "^${AGENT}:" | cut -d: -f2)
FORMAT=$(echo "$CAPABILITY_TABLE" | grep "^${AGENT}:" | cut -d: -f3)

if [ -z "$COMMAND_DIR_REL" ]; then
  emit_warn "Agent '$AGENT' not in capability registry — skipping drift check"
  if [ "$JSON_OUTPUT" -eq 1 ]; then
    printf '{"status":"PASS","missing":[],"orphans":[],"stale":[],"errors":[],"warnings":["agent not in registry, drift check skipped"]}\n'
  fi
  exit 0
fi

COMMAND_DIR="$PROJECT_ROOT/$COMMAND_DIR_REL"

if [ ! -d "$COMMAND_DIR" ]; then
  emit_error "Command directory missing: $COMMAND_DIR_REL — run 'gobuildme upgrade' to restore command surfaces"
  if [ "$JSON_OUTPUT" -eq 1 ]; then
    printf '{"status":"FAIL","missing":["(entire command directory)"],"orphans":[],"stale":[],"errors":["command directory %s not found"]}\n' "$COMMAND_DIR_REL"
  fi
  exit 1
fi

# ── Step 3: Build expected file set from templates ────────────────────────────
# Each template foo.md -> expected command gbm.foo.md (or .toml)
for tmpl in "$TEMPLATES_DIR"/*.md; do
  [ -f "$tmpl" ] || continue
  base=$(basename "$tmpl" .md)
  if [ "$base" = "gbm" ]; then
    expected_file="gbm.$FORMAT"
  elif [ "$FORMAT" = "toml" ]; then
    expected_file="gbm.${base}.toml"
  else
    expected_file="gbm.${base}.md"
  fi
  actual_path="$COMMAND_DIR/$expected_file"

  if [ ! -f "$actual_path" ]; then
    MISSING_LIST="${MISSING_LIST}${expected_file};"
    MISSING_COUNT=$((MISSING_COUNT + 1))
    emit_error "Missing command file: $COMMAND_DIR_REL$expected_file"
  fi
done

# ── Step 4: Detect orphan files (in command dir but not derived from any template) ──
for actual_file in "$COMMAND_DIR"/gbm.*; do
  [ -f "$actual_file" ] || continue
  fname=$(basename "$actual_file")

  # Strip gbm. prefix and extension to get template base name
  if [ "$fname" = "gbm.md" ] || [ "$fname" = "gbm.toml" ]; then
    base="gbm"
  elif [ "$FORMAT" = "toml" ]; then
    base=$(echo "$fname" | sed 's/^gbm\.//' | sed 's/\.toml$//')
  else
    base=$(echo "$fname" | sed 's/^gbm\.//' | sed 's/\.md$//')
  fi

  # Check if corresponding template exists
  if [ ! -f "$TEMPLATES_DIR/${base}.md" ]; then
    ORPHAN_LIST="${ORPHAN_LIST}${fname};"
    ORPHAN_COUNT=$((ORPHAN_COUNT + 1))
    emit_warn "Orphan command file (no template source): $COMMAND_DIR_REL$fname — may be from an older install; safe to remove"
  fi
done

# ── Step 5: Check version staleness ──────────────────────────────────────────
INSTALLED_VERSION="$MANIFEST_VERSION"
CURRENT_VERSION=""

# Try to get current GBM CLI version
if command -v gobuildme >/dev/null 2>&1; then
  CURRENT_VERSION=$(gobuildme --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1 || true)
fi

if [ -n "$INSTALLED_VERSION" ] && [ -n "$CURRENT_VERSION" ]; then
  if [ "$INSTALLED_VERSION" != "$CURRENT_VERSION" ]; then
    STALE_LIST="manifest=$INSTALLED_VERSION,cli=$CURRENT_VERSION"
    STALE_COUNT=1
    emit_warn "Version mismatch: project installed GBM $INSTALLED_VERSION but CLI is $CURRENT_VERSION — run 'gobuildme upgrade' to sync command surfaces"
  fi
fi

# ── Step 6: Summary ───────────────────────────────────────────────────────────
if [ "$JSON_OUTPUT" -eq 1 ]; then
  # Build JSON arrays
  missing_json="[]"
  orphan_json="[]"
  stale_json="[]"
  status="PASS"

  if [ -n "$MISSING_LIST" ]; then
    items=$(echo "$MISSING_LIST" | tr ';' '\n' | grep -v '^$' | sed 's/.*/"&"/' | tr '\n' ',' | sed 's/,$//')
    missing_json="[$items]"
  fi
  if [ -n "$ORPHAN_LIST" ]; then
    items=$(echo "$ORPHAN_LIST" | tr ';' '\n' | grep -v '^$' | sed 's/.*/"&"/' | tr '\n' ',' | sed 's/,$//')
    orphan_json="[$items]"
  fi
  if [ -n "$STALE_LIST" ]; then
    items=$(echo "$STALE_LIST" | sed 's/.*/"&"/')
    stale_json="[$items]"
  fi

  if [ "$FAIL" -ne 0 ]; then
    status="FAIL"
  elif [ "$ORPHAN_COUNT" -gt 0 ] || [ "$STALE_COUNT" -gt 0 ]; then
    status="WARN"
  fi

  printf '{"status":"%s","agent":"%s","command_dir":"%s","missing":%s,"orphans":%s,"stale":%s,"missing_count":%d,"orphan_count":%d}\n' \
    "$status" "$AGENT" "$COMMAND_DIR_REL" "$missing_json" "$orphan_json" "$stale_json" "$MISSING_COUNT" "$ORPHAN_COUNT"
else
  echo ""
  echo "Surface Drift Summary:"
  echo "  Agent     : $AGENT"
  echo "  Cmd dir   : $COMMAND_DIR_REL"
  echo "  Missing   : $MISSING_COUNT file(s)"
  echo "  Orphans   : $ORPHAN_COUNT file(s)  (non-blocking, advisory)"
  echo "  Stale ver : $STALE_COUNT warning(s)"
  echo ""

  if [ "$FAIL" -ne 0 ]; then
    echo "❌ Surface drift detected — run 'gobuildme upgrade' to restore missing command files"
    echo "   Or: 'gobuildme init --force' to regenerate all command surfaces for agent '$AGENT'"
  elif [ "$ORPHAN_COUNT" -gt 0 ] || [ "$STALE_COUNT" -gt 0 ]; then
    echo "⚠️  Surface drift check passed with warnings (non-blocking)"
  else
    echo "✅ No surface drift detected — command surfaces match template set (agent=$AGENT)"
  fi
fi

exit $FAIL
