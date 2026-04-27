#!/usr/bin/env bash
# Purpose : Cross-repo readiness preflight gate for workspace/monorepo projects.
# Why     : Before specify/plan on cross-repo epics, ensures all repos are
#           mapped, architecture docs are in place, and slice registries are
#           internally consistent.  Prevents mid-flight surprises when a slice
#           spans multiple repos or when architecture docs are missing in a
#           repo that will be touched.
# How     : Reads project mode, discovers repo paths, validates architecture
#           presence per repo, and checks slice-registry.yaml integrity for
#           any active epic in the workspace root.
# Exit    : 0 = ready; 1 = not ready (blocking issues found).
#
# Usage:
#   check-workspace-readiness.sh [--epic <slug>] [--json] [--warn-only] [--mode <mode>]
#
# Flags:
#   --epic <slug>   Limit slice registry check to a specific epic
#   --json          Emit machine-readable JSON summary to stdout
#   --warn-only     Treat all findings as warnings (non-blocking)
#   --mode <mode>   Workflow mode: full|lite|quickfix (auto-detect if omitted)

# Bash 3.2 compatible (macOS default shell)
set -euo pipefail

SCRIPT_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "$SCRIPT_DIR/common.sh"

EPIC_SLUG=""
JSON_OUTPUT=0
WARN_ONLY=0
FAIL=0
WORKFLOW_MODE=""

ISSUE_LIST=""
ISSUE_COUNT=0
WARN_LIST=""
WARN_COUNT=0

# ── Argument parsing ──────────────────────────────────────────────────────────
while [ $# -gt 0 ]; do
  case "$1" in
    --epic)
      EPIC_SLUG="$2"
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
    --mode)
      WORKFLOW_MODE="$2"
      shift 2
      ;;
    *)
      echo "Unknown flag: $1" >&2
      exit 1
      ;;
  esac
done

# Auto-detect workflow mode if not provided
if [ -z "$WORKFLOW_MODE" ]; then
  FEATURE_MODE_SCRIPT="$SCRIPT_DIR/get-feature-mode.sh"
  if [ -x "$FEATURE_MODE_SCRIPT" ]; then
    WORKFLOW_MODE=$("$FEATURE_MODE_SCRIPT" 2>/dev/null || echo "full")
  else
    WORKFLOW_MODE="full"
  fi
fi

# Quickfix mode: all workspace readiness checks are advisory-only (WARN_ONLY=1)
# Lite mode: CRITICAL checks (emit_issue) still block; MEDIUM/LOW (emit_warn) are advisory
# Full mode: all checks enforced (default)
if [ "$WORKFLOW_MODE" = "quickfix" ]; then
  WARN_ONLY=1
fi
# Lite mode: do NOT set WARN_ONLY — emit_issue (CRITICAL) still blocks.
# MEDIUM/LOW checks already use emit_warn which is advisory by default.

# ── Helpers ───────────────────────────────────────────────────────────────────
emit_pass() {
  [ "$JSON_OUTPUT" -eq 0 ] && echo "  ✅ $1"
}

emit_warn() {
  [ "$JSON_OUTPUT" -eq 0 ] && echo "  ⚠️  $1" >&2
  WARN_LIST="${WARN_LIST}${1};"
  WARN_COUNT=$((WARN_COUNT + 1))
}

emit_issue() {
  [ "$JSON_OUTPUT" -eq 0 ] && echo "  ❌ $1" >&2
  ISSUE_LIST="${ISSUE_LIST}${1};"
  ISSUE_COUNT=$((ISSUE_COUNT + 1))
  if [ "$WARN_ONLY" -eq 0 ]; then
    FAIL=1
  fi
}

# ── Step 1: Detect mode ───────────────────────────────────────────────────────
GBM_ROOT=""
GBM_ROOT=$(get_gobuildme_root 2>/dev/null || echo "")

if [ -z "$GBM_ROOT" ]; then
  if [ "$JSON_OUTPUT" -eq 1 ]; then
    printf '{"status":"FAIL","mode":"unknown","issues":["GoBuildMe root not found — run gobuildme init first"],"warnings":[]}\n'
  else
    echo "❌ GoBuildMe root not found — run 'gobuildme init' first" >&2
  fi
  exit 1
fi

MANIFEST="$GBM_ROOT/.gobuildme/manifest.json"
if [ ! -f "$MANIFEST" ]; then
  if [ "$JSON_OUTPUT" -eq 1 ]; then
    printf '{"status":"FAIL","mode":"unknown","issues":["manifest.json not found at %s"],"warnings":[]}\n' "$MANIFEST"
  else
    echo "❌ manifest.json not found at $MANIFEST — run 'gobuildme init' first" >&2
  fi
  exit 1
fi

WORKSPACE_MODE=$(get_mode)

if [ "$WORKSPACE_MODE" != "workspace" ] && [ "$WORKSPACE_MODE" != "monorepo" ]; then
  if [ "$JSON_OUTPUT" -eq 1 ]; then
    printf '{"status":"PASS","mode":"%s","issues":[],"warnings":["workspace readiness check not applicable in %s mode"]}\n' \
      "${WORKSPACE_MODE:-single}" "${WORKSPACE_MODE:-single}"
  else
    echo "ℹ️  Workspace readiness check skipped — mode is '${WORKSPACE_MODE:-single}' (only applies to workspace/monorepo)"
  fi
  exit 0
fi

[ "$JSON_OUTPUT" -eq 0 ] && echo "Checking workspace readiness (mode=$WORKSPACE_MODE) ..."

# ── Step 2: Verify repo mapping ────────────────────────────────────────────────
# For workspace mode: each sub-repo should have a .gobuildme directory.
# For monorepo mode: each module directory should be documented in workspace.yaml
# or a similar mapping file.

WORKSPACE_ROOT=$(get_workspace_root)
WORKSPACE_CONFIG=""
for candidate in \
    "$WORKSPACE_ROOT/.gobuildme/workspace.yaml" \
    "$WORKSPACE_ROOT/.gobuildme/workspace-manifest.json" \
    "$WORKSPACE_ROOT/workspace.yaml"; do
  if [ -f "$candidate" ]; then
    WORKSPACE_CONFIG="$candidate"
    break
  fi
done

if [ -n "$WORKSPACE_CONFIG" ]; then
  emit_pass "Workspace config found: $WORKSPACE_CONFIG"
else
  if [ "$WORKSPACE_MODE" = "workspace" ]; then
    emit_warn "No workspace.yaml found — repo mapping is implicit. Consider creating .gobuildme/workspace.yaml to declare repos explicitly."
  else
    emit_warn "No workspace.yaml found — module mapping is implicit for monorepo."
  fi
fi

# ── Step 3: Check per-repo architecture docs ──────────────────────────────────
# Scan direct subdirectories (workspace mode) or module dirs (monorepo) for
# .gobuildme/ presence, then verify architecture docs within each.

# Recursive repo scanning (up to depth 3, matching Python WorkspaceScanner._walk())
# Union strategy: manifest repos + live scan of dirs with .gobuildme/
ARCH_CHECK_DIRS=""

# Live recursive scan: find directories containing .gobuildme/ up to depth 3
# Skip hidden dirs, symlinks, and .gobuildme/ itself (matching Python scanner semantics)
_scan_repos() {
  local root="$1"
  local max_depth=3
  local depth=0

  _scan_recursive() {
    local dir="$1"
    local current_depth="$2"

    if [ "$current_depth" -gt "$max_depth" ]; then
      return
    fi

    for entry in "$dir"/*/; do
      [ -d "$entry" ] || continue
      # Skip symlinks
      [ -L "${entry%/}" ] && continue
      local name
      name=$(basename "$entry")
      # Skip hidden dirs
      case "$name" in
        .*) continue ;;
      esac
      # Check if this dir has .gobuildme/
      if [ -d "${entry}.gobuildme" ]; then
        # Don't add workspace root again (added separately)
        local resolved
        resolved=$(cd "$entry" && pwd)
        local ws_resolved
        ws_resolved=$(cd "$root" && pwd)
        if [ "$resolved" != "$ws_resolved" ]; then
          ARCH_CHECK_DIRS="$ARCH_CHECK_DIRS $entry"
        fi
      fi
      # Recurse deeper
      _scan_recursive "$entry" $((current_depth + 1))
    done
  }

  _scan_recursive "$root" 1
}

_scan_repos "$WORKSPACE_ROOT"

# Also check the workspace root itself
ARCH_CHECK_DIRS="$WORKSPACE_ROOT $ARCH_CHECK_DIRS"

REPOS_WITHOUT_ARCH=0
REPOS_CHECKED=0
for repo_dir in $ARCH_CHECK_DIRS; do
  [ -d "$repo_dir" ] || continue
  REPOS_CHECKED=$((REPOS_CHECKED + 1))
  repo_name=$(basename "$repo_dir")

  # Look for architecture docs in expected locations
  ARCH_FOUND=0
  for arch_path in \
      "$repo_dir/.gobuildme/docs/technical/architecture" \
      "$repo_dir/.gobuildme/docs/architecture"; do
    if [ -d "$arch_path" ] && [ -n "$(ls "$arch_path"/*.md 2>/dev/null || true)" ]; then
      ARCH_FOUND=1
      break
    fi
  done

  if [ "$ARCH_FOUND" -eq 1 ]; then
    emit_pass "Architecture docs found: $repo_name"
    # Advisory: check for grounding context or system analysis
    GROUNDING_FOUND=0
    for arch_path in \
        "$repo_dir/.gobuildme/docs/technical/architecture" \
        "$repo_dir/.gobuildme/docs/architecture"; do
      if [ -f "$arch_path/grounding-context.md" ] || [ -f "$arch_path/system-analysis.md" ]; then
        GROUNDING_FOUND=1
        break
      fi
    done
    if [ "$GROUNDING_FOUND" -eq 0 ]; then
      emit_warn "Architecture docs present in $repo_name but no grounding-context.md or system-analysis.md found — run /gbm.architecture for full baseline"
    fi
  else
    REPOS_WITHOUT_ARCH=$((REPOS_WITHOUT_ARCH + 1))
    emit_warn "No architecture docs in $repo_name — run /gbm.architecture to document before starting cross-repo work"
  fi
done

if [ "$REPOS_CHECKED" -eq 0 ]; then
  emit_warn "No managed repos found under $WORKSPACE_ROOT — workspace may not be initialized"
fi

# ── Step 3b: Architecture freshness advisory ──────────────────────────────────
FRESHNESS_SCRIPT="$SCRIPT_DIR/check-architecture-freshness.sh"
if [ -x "$FRESHNESS_SCRIPT" ]; then
  for repo_dir in $ARCH_CHECK_DIRS; do
    [ -d "$repo_dir" ] || continue
    repo_name=$(basename "$repo_dir")
    # Only check repos that have architecture docs
    has_arch=0
    for arch_path in \
        "$repo_dir/.gobuildme/docs/technical/architecture" \
        "$repo_dir/.gobuildme/docs/architecture"; do
      if [ -d "$arch_path" ] && [ -n "$(ls "$arch_path"/*.md 2>/dev/null || true)" ]; then
        has_arch=1
        break
      fi
    done
    if [ "$has_arch" -eq 1 ]; then
      freshness_exit=0
      (cd "$repo_dir" && "$FRESHNESS_SCRIPT" --json 2>/dev/null) >/dev/null 2>&1 || freshness_exit=$?
      if [ "$freshness_exit" -eq 1 ]; then
        emit_warn "Architecture docs in $repo_name may be stale — consider running /gbm.architecture to refresh"
      elif [ "$freshness_exit" -eq 0 ]; then
        # CURRENT or UNKNOWN — check for UNKNOWN via output
        freshness_out=""
        freshness_out=$(cd "$repo_dir" && "$FRESHNESS_SCRIPT" --json 2>/dev/null) || true
        if echo "$freshness_out" | grep -q '"status":"UNKNOWN"' 2>/dev/null; then
          emit_warn "Architecture freshness unknown for $repo_name — could not determine staleness"
        fi
      fi
    fi
  done
fi

# ── Step 4: Slice registry integrity ─────────────────────────────────────────
# For each active epic (or a specific one if --epic was given), verify:
# - slice-registry.yaml exists
# - all declared slices have a feature directory
# - no slice is simultaneously in_progress in multiple repos

EPICS_DIR="$WORKSPACE_ROOT/.gobuildme/specs/epics"
REGISTRY_ISSUES=0

check_registry() {
  local epic="$1"
  local registry="$EPICS_DIR/$epic/slice-registry.yaml"

  if [ ! -f "$registry" ]; then
    emit_issue "Slice registry missing for epic '$epic': expected $registry"
    return
  fi

  # Check that each declared slice has a directory
  # slice-registry.yaml format: canonical field is 'slice_name:', fallback to legacy 'name:'
  while IFS= read -r line; do
    # Try slice_name: first (canonical), then name: (legacy fallback)
    slice_name=""
    if echo "$line" | grep -q 'slice_name:'; then
      slice_name=$(echo "$line" | sed "s/.*slice_name:[[:space:]]*['\"]\\?\\([^'\"[:space:]]*\\)['\"]\\?.*/\\1/" 2>/dev/null || true)
    elif echo "$line" | grep -q 'name:'; then
      slice_name=$(echo "$line" | sed "s/.*name:[[:space:]]*['\"]\\?\\([^'\"[:space:]]*\\)['\"]\\?.*/\\1/" 2>/dev/null || true)
      if [ -n "$slice_name" ] && [ "$slice_name" != "name:" ]; then
        emit_warn "Slice registry for epic '$epic' uses deprecated 'name:' field — migrate to 'slice_name:'"
      fi
    fi
    [ -z "$slice_name" ] && continue
    [ "$slice_name" = "name:" ] && continue
    [ "$slice_name" = "slice_name:" ] && continue

    # Look for slice directory across all recursively-discovered repos
    SLICE_FOUND=0
    for search_root in $ARCH_CHECK_DIRS; do
      [ -d "$search_root" ] || continue
      if [ -d "$search_root/.gobuildme/specs/epics/$epic/$slice_name" ]; then
        SLICE_FOUND=1
        break
      fi
    done
    if [ "$SLICE_FOUND" -eq 0 ]; then
      # Advisory only — slice may not have started yet
      emit_warn "Slice '$slice_name' in epic '$epic' declared but no directory found — slice may not have started yet"
    fi
  done < <(grep -E '^[[:space:]]+(slice_name|name):' "$registry" 2>/dev/null || true)

  # Count in_progress slices — only one should be active at a time
  IN_PROGRESS_COUNT=0
  IN_PROGRESS_COUNT=$(grep -c 'status:[[:space:]]*in_progress' "$registry" 2>/dev/null || echo "0")
  if [ "$IN_PROGRESS_COUNT" -gt 1 ]; then
    emit_issue "Epic '$epic': $IN_PROGRESS_COUNT slices marked 'in_progress' simultaneously — only one slice should be active at a time"
    REGISTRY_ISSUES=$((REGISTRY_ISSUES + 1))
  else
    emit_pass "Slice registry valid: $epic ($IN_PROGRESS_COUNT slice(s) in progress)"
  fi
}

if [ -d "$EPICS_DIR" ]; then
  if [ -n "$EPIC_SLUG" ]; then
    check_registry "$EPIC_SLUG"
  else
    for epic_dir in "$EPICS_DIR"/*/; do
      [ -d "$epic_dir" ] || continue
      epic=$(basename "$epic_dir")
      check_registry "$epic"
    done
  fi
else
  [ "$JSON_OUTPUT" -eq 0 ] && echo "  (no epics directory found — slice registry check skipped)"
fi

# ── Step 5: Workspace root hygiene ───────────────────────────────────────────
# If workspace root is a git repo, check .gitignore uses allowlist pattern
if git -C "$WORKSPACE_ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  WS_GITIGNORE="$WORKSPACE_ROOT/.gitignore"
  if [ -f "$WS_GITIGNORE" ]; then
    # Check first non-comment, non-blank line is "*"
    first_rule=$(grep -v '^#' "$WS_GITIGNORE" | grep -v '^$' | head -1 || true)
    if [ "$first_rule" = "*" ]; then
      emit_pass "Workspace root .gitignore uses allowlist pattern"
    else
      emit_warn "Workspace root .gitignore exists but does not use allowlist pattern — consider running 'gobuildme workspace meta-check --fix'"
    fi
  else
    emit_warn "Workspace root .gitignore missing — consider running 'gobuildme workspace meta-check --fix'"
  fi

  # Constitution hash mismatch detection
  # Check both new and legacy constitution paths at workspace root
  if [ -f "$WORKSPACE_ROOT/.gobuildme/policies/constitution.md" ]; then
    WS_CONSTITUTION="$WORKSPACE_ROOT/.gobuildme/policies/constitution.md"
  else
    WS_CONSTITUTION="$WORKSPACE_ROOT/.gobuildme/memory/constitution.md"
  fi
  if [ -f "$WS_CONSTITUTION" ]; then
    WS_CONST_HASH=$(shasum -a 256 "$WS_CONSTITUTION" 2>/dev/null | cut -d' ' -f1 || true)
    for repo_dir in $ARCH_CHECK_DIRS; do
      [ "$repo_dir" = "$WORKSPACE_ROOT" ] && continue
      [ -d "$repo_dir" ] || continue
      # Check both new and legacy paths per repo
      if [ -f "$repo_dir/.gobuildme/policies/constitution.md" ]; then
        REPO_CONSTITUTION="$repo_dir/.gobuildme/policies/constitution.md"
      else
        REPO_CONSTITUTION="$repo_dir/.gobuildme/memory/constitution.md"
      fi
      if [ -f "$REPO_CONSTITUTION" ]; then
        REPO_CONST_HASH=$(shasum -a 256 "$REPO_CONSTITUTION" 2>/dev/null | cut -d' ' -f1 || true)
        if [ -n "$REPO_CONST_HASH" ] && [ -n "$WS_CONST_HASH" ] && [ "$REPO_CONST_HASH" != "$WS_CONST_HASH" ]; then
          repo_name=$(basename "$repo_dir")
          # Repo-local constitutions are expected to differ from workspace baseline
          # (they include project-layer content). This is informational, not a warning.
          # Repo-local constitutions are expected to differ (they include project-layer content)
          echo "  INFO: Per-repo constitution at $repo_name differs from workspace baseline (expected — includes project-specific policies)."
        fi
      fi
    done
  fi
fi

# ── Step 6: Summary ───────────────────────────────────────────────────────────
STATUS="PASS"
if [ "$FAIL" -ne 0 ]; then
  STATUS="FAIL"
elif [ "$WARN_COUNT" -gt 0 ]; then
  STATUS="WARN"
fi

if [ "$JSON_OUTPUT" -eq 1 ]; then
  # Build JSON arrays from semicolon-delimited lists
  issues_json="[]"
  warnings_json="[]"

  if [ -n "$ISSUE_LIST" ]; then
    items=$(echo "$ISSUE_LIST" | tr ';' '\n' | grep -v '^$' | sed 's/.*/\"&\"/' | tr '\n' ',' | sed 's/,$//')
    issues_json="[$items]"
  fi
  if [ -n "$WARN_LIST" ]; then
    items=$(echo "$WARN_LIST" | tr ';' '\n' | grep -v '^$' | sed 's/.*/\"&\"/' | tr '\n' ',' | sed 's/,$//')
    warnings_json="[$items]"
  fi

  printf '{"status":"%s","mode":"%s","workflow_mode":"%s","repos_checked":%d,"issue_count":%d,"warn_count":%d,"issues":%s,"warnings":%s}\n' \
    "$STATUS" "$WORKSPACE_MODE" "$WORKFLOW_MODE" "$REPOS_CHECKED" "$ISSUE_COUNT" "$WARN_COUNT" \
    "$issues_json" "$warnings_json"
else
  echo ""
  echo "Workspace Readiness Summary:"
  echo "  Mode          : $WORKSPACE_MODE"
  echo "  Repos checked : $REPOS_CHECKED"
  echo "  Issues        : $ISSUE_COUNT (blocking)"
  echo "  Warnings      : $WARN_COUNT (advisory)"
  echo ""

  if [ "$FAIL" -ne 0 ]; then
    echo "❌ Workspace not ready — fix issues above before running cross-repo specify/plan"
    echo "   Hint: Ensure all repos have architecture docs (/gbm.architecture) and slice registries are consistent"
  elif [ "$WARN_COUNT" -gt 0 ]; then
    echo "⚠️  Workspace ready with advisories — address warnings for best results"
  else
    echo "✅ Workspace ready — repo mapping explicit, architecture docs present, slice registries clean"
  fi
fi

exit $FAIL
