#!/usr/bin/env bash
# Purpose : Drive the `/request` command by preparing branch context and files.
# Why     : Keeps Spec-Driven requests consistent—establishing feature folders,
#           templated request docs, and machine-friendly output consumed by
#           downstream commands.
# How     : Parses overrides, normalizes the request narrative, ensures the
#           feature workspace exists, and emits structured metadata JSON/text.
set -euo pipefail

JSON_MODE=false
ARGS=()
CLI_TEMPLATE=""
CLI_BRANCH_PREFIX=""
CLI_NO_BRANCH=false

# Parse CLI arguments to decide between JSON output and positional text payload.
while [[ $# -gt 0 ]]; do
  case "$1" in
    --json)
      JSON_MODE=true
      shift
      ;;
    --template)
      CLI_TEMPLATE="$2"
      shift 2
      ;;
    --branch-prefix)
      CLI_BRANCH_PREFIX="$2"
      shift 2
      ;;
    --no-branch)
      CLI_NO_BRANCH=true
      shift
      ;;
    --skip-setup-check)
      # Consumed here so it is not appended to ARGS (and does not pollute the
      # request description). The SKIP_SETUP_CHECK variable is set below when
      # we inspect the collected ARGS, but we need this case to prevent the
      # flag from leaking into the positional arguments array.
      SKIP_SETUP_CHECK_FLAG=true
      shift
      ;;
    --help|-h)
      echo "Usage: $0 [--json] [--template <template.md>] [--branch-prefix <prefix>] [--no-branch] [--skip-setup-check] <request_description>"
      exit 0
      ;;
    *)
      ARGS+=("$1")
      shift
      ;;
  esac
done

# CLI arguments override environment variables (used by lite/quickfix workflows)
# Note: Template path resolution is deferred until after GBM_ROOT is determined
# to correctly handle relative paths in monorepo setups (see below)
if [[ -n "$CLI_BRANCH_PREFIX" ]]; then
  export GBM_BRANCH_PREFIX="$CLI_BRANCH_PREFIX"
fi

# Honor --no-branch flag or GBM_SKIP_BRANCH env var (used by quickfix Option C)
if [[ "$CLI_NO_BRANCH" == "true" ]] || [[ "${GBM_SKIP_BRANCH:-}" == "true" ]]; then
  export GBM_SKIP_BRANCH="true"
fi

RAW_REQUEST="${ARGS[*]:-}"
if [[ -z "$RAW_REQUEST" ]]; then
  echo "Usage: $0 [--json] <request_description>" >&2
  exit 1
fi

# Support inline slug/branch overrides while preserving the human narrative.
CUSTOM_SLUG=""
TRIMMED_LINES=()
while IFS= read -r line; do
  if [[ $line =~ ^[[:space:]]*(slug|branch)[[:space:]]*[:=][[:space:]]*(.+)$ ]]; then
    directive_value="${BASH_REMATCH[2]}"
    directive_value="$(printf '%s' "$directive_value" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"
    directive_slug=""
    directive_remainder=""
    if [[ $directive_value =~ ^\"([^\"]+)\"(.*)$ ]]; then
      directive_slug="${BASH_REMATCH[1]}"
      directive_remainder="${BASH_REMATCH[2]}"
    elif [[ $directive_value =~ ^\'([^\']+)\'(.*)$ ]]; then
      directive_slug="${BASH_REMATCH[1]}"
      directive_remainder="${BASH_REMATCH[2]}"
    elif [[ $directive_value =~ ^([^[:space:]]+)(.*)$ ]]; then
      directive_slug="${BASH_REMATCH[1]}"
      directive_remainder="${BASH_REMATCH[2]}"
    fi

    directive_slug="$(printf '%s' "$directive_slug" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"
    directive_remainder="$(printf '%s' "$directive_remainder" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"
    if [[ -n "$directive_slug" ]]; then
      CUSTOM_SLUG="${directive_slug%\"}"
      CUSTOM_SLUG="${CUSTOM_SLUG#\"}"
      CUSTOM_SLUG="${CUSTOM_SLUG%\'}"
      CUSTOM_SLUG="${CUSTOM_SLUG#\'}"
      if [[ -n "$directive_remainder" ]]; then
        TRIMMED_LINES+=("$directive_remainder")
      fi
      continue
    fi
    CUSTOM_SLUG="$directive_value"
    CUSTOM_SLUG="${CUSTOM_SLUG%\"}"
    CUSTOM_SLUG="${CUSTOM_SLUG#\"}"
    CUSTOM_SLUG="${CUSTOM_SLUG%\'}"
    CUSTOM_SLUG="${CUSTOM_SLUG#\'}"
    continue
  fi
  TRIMMED_LINES+=("$line")
done <<< "${RAW_REQUEST//$'\r'/}"  # normalize CRLF if present

REQUEST_DESCRIPTION=""
if [[ ${#TRIMMED_LINES[@]} -gt 0 ]]; then
  REQUEST_DESCRIPTION=$(printf '%s\n' "${TRIMMED_LINES[@]}" | tr '\n' ' ' | sed 's/[[:space:]]\+/ /g' | sed 's/^ //; s/ $//')
fi

if [[ -z "$REQUEST_DESCRIPTION" ]]; then
  REQUEST_DESCRIPTION="$RAW_REQUEST"
fi

CUSTOM_SLUG=$(echo "$CUSTOM_SLUG" | sed 's/^ *//; s/ *$//')

# Normalize / to -- for epic/slice format (backward compatibility)
if [[ "$CUSTOM_SLUG" == *"/"* ]]; then
  ORIGINAL_SLUG="$CUSTOM_SLUG"
  CUSTOM_SLUG=$(echo "$CUSTOM_SLUG" | sed 's|/|--|g')
  echo "📝 Slug normalized: $ORIGINAL_SLUG → $CUSTOM_SLUG" >&2
fi

SCRIPT_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

# =============================================================================
# MONOREPO/WORKSPACE ROOT RESOLUTION
# =============================================================================
# Use new workspace-aware root resolution functions:
# - get_gobuildme_root(): Find nearest .gobuildme/ for feature artifacts
# - get_git_root(): Find git repo for branch operations
# - get_workspace_root(): Find workspace/monorepo root for constitution
# =============================================================================

# Surface multi-root ambiguity early (advisory, non-blocking)
warn_root_ambiguity

# Resolve GoBuildMe root for feature artifact creation
GBM_ROOT=$(get_gobuildme_root)
if [[ -z "$GBM_ROOT" ]]; then
  MODE=$(get_mode)
  if [[ "$MODE" == "workspace" ]]; then
    echo "ERROR: This repository has not been initialized with GoBuildMe." >&2
    echo "       Run 'gobuildme init .' in this repo first." >&2
    echo "       (Workspace root detected, but current repo lacks .gobuildme/)" >&2
  else
    echo "ERROR: GoBuildMe not initialized." >&2
    echo "       Run 'gobuildme init .' first." >&2
  fi
  exit 1
fi

# =============================================================================
# V1: SETUP COMPLETION MARKER CHECK
# =============================================================================
# Enforce that local bootstrap is complete before entering the full request flow.
# Behavior controlled by GBM_SKIP_SETUP_CHECK env var or --skip-setup-check arg.
# =============================================================================
SETUP_MARKER="$GBM_ROOT/.gobuildme/config/setup.done"
# Respect env var, or the flag parsed from the arg loop above, or default to false.
SKIP_SETUP_CHECK="${GBM_SKIP_SETUP_CHECK:-${SKIP_SETUP_CHECK_FLAG:-false}}"

BOOTSTRAP_STATUS="complete"
if [[ "$SKIP_SETUP_CHECK" != "true" ]]; then
  BOOTSTRAP_STATUS="$(bootstrap_status "$GBM_ROOT")"
fi

if [[ "$SKIP_SETUP_CHECK" != "true" ]] && [[ "$BOOTSTRAP_STATUS" != "complete" ]]; then
  # Read enforcement mode from config.yaml if available, with legacy manifest fallback.
  MANIFEST_FILE="$GBM_ROOT/.gobuildme/manifest.json"
  SETUP_GATE_MODE="$(read_setup_gate_mode "$MANIFEST_FILE")"

  if [[ "$SETUP_GATE_MODE" == "block" ]]; then
    echo "❌ Bootstrap Required" >&2
    echo "" >&2
    echo "   Local project bootstrap is incomplete for this repo." >&2
    echo "   Bootstrap is required before creating requests (default: block; override via workflow_enforcement.setup_gate_mode=warn|off in config.yaml)." >&2
    echo "" >&2
    echo "   Run: gobuildme init --here" >&2
    echo "   Or:  /gbm.setup   (compatibility repair)" >&2
    echo "   Then retry: /gbm.request" >&2
    echo "" >&2
    echo "   To skip this check: export GBM_SKIP_SETUP_CHECK=true" >&2
    exit 1
  else
    echo "⚠️  Bootstrap Recommended" >&2
    echo "" >&2
    echo "   Local bootstrap is incomplete. For best results, refresh the repo bootstrap first." >&2
    echo "   Run: gobuildme init --here  (preferred) or /gbm.setup for compatibility repair." >&2
    echo "   Continuing without bootstrap repair... (run /gbm.help getting-started for guidance)" >&2
    echo "" >&2
  fi
fi

# Workspace/monorepo readiness preflight (advisory only for /request).
# Detect workflow mode from branch prefix or environment for diagnostic logging
REQUEST_WORKFLOW_MODE="full"
if [[ "${GBM_BRANCH_PREFIX:-}" == "quickfix"* ]]; then
  REQUEST_WORKFLOW_MODE="quickfix"
elif [[ "${GBM_WORKFLOW_MODE:-}" == "lite" ]]; then
  REQUEST_WORKFLOW_MODE="lite"
elif [[ "${GBM_WORKFLOW_MODE:-}" == "quickfix" ]]; then
  REQUEST_WORKFLOW_MODE="quickfix"
fi
if [[ -x "$SCRIPT_DIR/check-workspace-readiness.sh" ]]; then
  if ! "$SCRIPT_DIR/check-workspace-readiness.sh" --warn-only --mode "$REQUEST_WORKFLOW_MODE"; then
    echo "⚠️  Workspace readiness preflight failed unexpectedly; continuing (advisory for /gbm.request)." >&2
  fi
fi

# Resolve CLI_TEMPLATE relative to GBM_ROOT for monorepo compatibility
# (Must be done before cd to GIT_ROOT changes working directory)
if [[ -n "$CLI_TEMPLATE" ]]; then
  if [[ "$CLI_TEMPLATE" == .gobuildme/* ]]; then
    # Relative path starting with .gobuildme/ - resolve relative to GBM_ROOT
    export GBM_REQUEST_TEMPLATE="$GBM_ROOT/$CLI_TEMPLATE"
  elif [[ "$CLI_TEMPLATE" == /* ]]; then
    # Absolute path - use as-is
    export GBM_REQUEST_TEMPLATE="$CLI_TEMPLATE"
  else
    # Other relative path - resolve relative to GBM_ROOT
    export GBM_REQUEST_TEMPLATE="$GBM_ROOT/$CLI_TEMPLATE"
  fi
fi

# Resolve git root for branch operations (may be different from GBM_ROOT in monorepo)
GIT_ROOT=$(get_git_root)
if [[ -n "$GIT_ROOT" ]]; then
  cd "$GIT_ROOT"
fi

# Resolve workspace root for constitution/persona paths
WORKSPACE_ROOT=$(get_workspace_root)

# Legacy alias for backward compatibility
REPO_ROOT="${GIT_ROOT:-$GBM_ROOT}"

# Determine current branch and whether we need to create/switch to a new feature branch.
BRANCH=$(get_current_branch)
CURRENT_GIT_BRANCH="$BRANCH"
NEEDS_NEW_BRANCH=false
BRANCH_CREATION_ENABLED=false
PROTECTED_BRANCH=false
FEATURE_NAME="$BRANCH"
PROTECTED_BRANCH_PATTERN='^(main|master|develop|dev|staging|production|prod)$'

if [[ "$CURRENT_GIT_BRANCH" =~ $PROTECTED_BRANCH_PATTERN ]]; then
  PROTECTED_BRANCH=true
fi

# Only explicit branch-prefix callers (for example quickfix) create branches during
# request capture. Do not let ambient shell state (GBM_BRANCH_PREFIX exported from a
# prior command/session) mutate normal /gbm.request behavior.
if [[ -n "$CLI_BRANCH_PREFIX" ]] && [[ "${GBM_SKIP_BRANCH:-}" != "true" ]]; then
  BRANCH_CREATION_ENABLED=true
fi

if [[ -n "$CUSTOM_SLUG" ]]; then
  FEATURE_NAME=$(normalize_slug "$CUSTOM_SLUG")
fi

if [[ "$BRANCH_CREATION_ENABLED" == "true" ]]; then
  if [[ ! "$CURRENT_GIT_BRANCH" =~ ^${GBM_BRANCH_PREFIX} ]]; then
    NEEDS_NEW_BRANCH=true
  fi

  if [[ -n "$FEATURE_NAME" ]]; then
    EFFECTIVE_BRANCH_NAME="$FEATURE_NAME"
    if [[ -n "${GBM_BRANCH_PREFIX:-}" ]] && [[ "$EFFECTIVE_BRANCH_NAME" != "${GBM_BRANCH_PREFIX}"* ]]; then
      EFFECTIVE_BRANCH_NAME="${GBM_BRANCH_PREFIX}${FEATURE_NAME}"
    fi
    EFFECTIVE_BRANCH_NAME_LOWER=$(echo "$EFFECTIVE_BRANCH_NAME" | tr '[:upper:]' '[:lower:]')
    BRANCH_LOWER=$(echo "$CURRENT_GIT_BRANCH" | tr '[:upper:]' '[:lower:]')
    if [[ "$BRANCH_LOWER" != "$EFFECTIVE_BRANCH_NAME_LOWER" ]]; then
      NEEDS_NEW_BRANCH=true
    fi
  fi

  if [[ "$NEEDS_NEW_BRANCH" == "false" ]] && [[ -z "$CUSTOM_SLUG" ]]; then
    CURRENT_FEATURE_DIR=$(get_feature_dir "$CURRENT_GIT_BRANCH")
    if [[ -f "$CURRENT_FEATURE_DIR/request.md" ]]; then
      echo "⚠️  Existing request.md found for branch '$CURRENT_GIT_BRANCH' - creating a new feature branch to avoid mixing requests." >&2
      echo "ℹ️  If you intended to reuse this branch, re-run with: slug: $CURRENT_GIT_BRANCH" >&2
      NEEDS_NEW_BRANCH=true
    fi
  fi
fi

if [[ "${GBM_SKIP_BRANCH:-}" == "true" ]]; then
  echo "ℹ️  Skipping branch creation (--no-branch flag set), keeping git branch '$CURRENT_GIT_BRANCH'." >&2
  NEEDS_NEW_BRANCH=false
fi

if [[ "$NEEDS_NEW_BRANCH" == "true" ]]; then
  echo "ℹ️  Creating feature branch from '$CURRENT_GIT_BRANCH'..." >&2

  # Apply branch prefix if set (used by quickfix workflow for "quickfix-" prefix)
  EFFECTIVE_SLUG="$FEATURE_NAME"
  if [[ -n "${GBM_BRANCH_PREFIX:-}" ]]; then
    if [[ -n "$FEATURE_NAME" ]] && [[ "$FEATURE_NAME" != "${GBM_BRANCH_PREFIX}"* ]]; then
      EFFECTIVE_SLUG="${GBM_BRANCH_PREFIX}${FEATURE_NAME}"
    fi
    # If no custom slug, prefix will be applied to generated slug by create-new-feature.sh
    # We pass it via environment so create-new-feature.sh can use it
    export GBM_BRANCH_PREFIX
  fi

  if [[ -n "$EFFECTIVE_SLUG" ]]; then
    out_json=$("$SCRIPT_DIR/create-new-feature.sh" --json --slug "$EFFECTIVE_SLUG" "$REQUEST_DESCRIPTION") || {
      echo "Error: create-new-feature.sh failed." >&2
      exit 1
    }
  else
    out_json=$("$SCRIPT_DIR/create-new-feature.sh" --json "$REQUEST_DESCRIPTION") || {
      echo "Error: create-new-feature.sh failed." >&2
      exit 1
    }
  fi
  NEW_BRANCH=$(printf '%s' "$out_json" | sed -n 's/.*"BRANCH_NAME":"\([^"]*\)".*/\1/p')
  DEFERRED=$(printf '%s' "$out_json" | sed -n 's/.*"DEFER_FEATURE_DIR_CREATION":"\([^"]*\)".*/\1/p')

  if [[ -z "$NEW_BRANCH" ]]; then
    echo "Error: Failed to parse new branch name from create-new-feature output." >&2
    exit 1
  fi

  # Skip verify/checkout when branch creation was deferred (cross-repo epic at workspace root)
  if [[ "$DEFERRED" == "true" ]]; then
    echo "ℹ️  Branch creation deferred — cross-repo epic detected at workspace root." >&2
  elif git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    if ! git rev-parse --verify "$NEW_BRANCH" >/dev/null 2>&1; then
      echo "Error: New branch '$NEW_BRANCH' not found after creation." >&2
      exit 1
    fi

    if ! git checkout "$NEW_BRANCH" >/dev/null 2>&1; then
      echo "Error: Failed to switch to new branch '$NEW_BRANCH'." >&2
      exit 1
    fi
    echo "✅ Switched to feature branch: $NEW_BRANCH" >&2
  else
    echo "ℹ️  Non-git mode: using feature name '$NEW_BRANCH'" >&2
  fi

  BRANCH="$NEW_BRANCH"
fi

if [[ "$NEEDS_NEW_BRANCH" != "true" ]]; then
  if [[ -n "$CUSTOM_SLUG" ]]; then
    BRANCH="$FEATURE_NAME"
  elif [[ -z "$CURRENT_GIT_BRANCH" ]]; then
    BRANCH=$(derive_feature_slug_from_request "$REQUEST_DESCRIPTION" "feature")
  elif [[ "$PROTECTED_BRANCH" == "true" ]]; then
    BRANCH=$(derive_feature_slug_from_request "$REQUEST_DESCRIPTION" "feature")
  else
    CURRENT_FEATURE_DIR=$(get_feature_dir "$CURRENT_GIT_BRANCH")
    if [[ -f "$CURRENT_FEATURE_DIR/request.md" ]]; then
      BRANCH=$(derive_feature_slug_from_request "$REQUEST_DESCRIPTION" "${CURRENT_GIT_BRANCH}-request")
    else
      BRANCH="$CURRENT_GIT_BRANCH"
    fi
  fi

  if [[ "$CURRENT_GIT_BRANCH" != "$BRANCH" ]]; then
    echo "ℹ️  Request phase keeps git branch '$CURRENT_GIT_BRANCH'; using feature slug '$BRANCH'." >&2
  fi
fi

# Use new 1-arg signature for workspace-aware feature directory resolution
FEATURE_DIR=$(get_feature_dir "$BRANCH")
REQUEST_FILE="$FEATURE_DIR/request.md"
# Note: this script only returns the spec.md path. /gbm.request may seed the
# prospective spec artifact later in the command flow.
SPEC_FILE="$FEATURE_DIR/spec.md"

# Guard: Defer artifact creation for cross-repo epics at workspace root
DEFER_FEATURE_DIR_CREATION=false
CURRENT_MODE=$(get_mode)
if [[ "$CURRENT_MODE" == "workspace" && "$BRANCH" == *"--"* && "$GBM_ROOT" == "$WORKSPACE_ROOT" ]]; then
  epic="${BRANCH%%--*}"
  epic=$(normalize_slug "$epic")
  registry="$WORKSPACE_ROOT/.gobuildme/specs/epics/$epic/slice-registry.yaml"
  if [[ -f "$registry" ]]; then
    reg_mode=$(yaml_get "$registry" "mode")
    if [[ "$reg_mode" == "cross_repo" || -z "$reg_mode" ]]; then
      DEFER_FEATURE_DIR_CREATION=true
    fi
  else
    # No registry yet at workspace root + epic slice -> assume cross_repo until created in repo
    DEFER_FEATURE_DIR_CREATION=true
  fi
fi

if [[ "$DEFER_FEATURE_DIR_CREATION" == "true" ]]; then
  echo "⚠️  Cross-repo epic detected at workspace root; skipping feature dir creation." >&2
  echo "    If the target repo is missing, acquire it first with: gobuildme workspace clone <repo-ref>... --init-new" >&2
  echo "    From a standalone repo or unresolved bootstrap root, use: gobuildme workspace clone <repo-ref>... --bootstrap-here --init-new" >&2
  echo "    Then run /gbm.request from the target repo to create artifacts." >&2
else
  mkdir -p "$FEATURE_DIR"
  # Seed the request document from templates when needed.
  if [[ ! -f "$REQUEST_FILE" ]]; then
    # Check for template override via environment variable (used by lite/quickfix workflows)
    if [[ -n "${GBM_REQUEST_TEMPLATE:-}" ]] && [[ -f "$GBM_REQUEST_TEMPLATE" ]]; then
      TPL="$GBM_REQUEST_TEMPLATE"
    else
      # Use GBM_ROOT for templates (workspace-aware)
      TPL="$GBM_ROOT/.gobuildme/templates/request-template.md"
      [[ -f "$TPL" ]] || TPL="$GBM_ROOT/templates/request-template.md"
    fi
    if [[ -f "$TPL" ]]; then cp "$TPL" "$REQUEST_FILE"; else echo -e "# Request\n\n> Describe the user request, context, and open questions." > "$REQUEST_FILE"; fi
  fi
fi

# Resolve workspace-aware paths for templates to use
CONSTITUTION_PATH=$(get_constitution_path)
ARCHITECTURE_DIRS=$(get_architecture_dirs | tr '\n' ':' | sed 's/:$//')
DEPLOYMENT_MODE=$(get_mode)

PYTHON_CMD="$(resolve_gobuildme_python_cmd || true)"
if [[ "$DEFER_FEATURE_DIR_CREATION" != "true" ]] && [[ -n "$PYTHON_CMD" ]]; then
  invoke_gobuildme_python - "$FEATURE_DIR" "$GBM_ROOT" "$BRANCH" "$DEPLOYMENT_MODE" <<'PY' >/dev/null 2>&1 || true
from pathlib import Path
import sys

from gobuildme_cli.core.targeting import ensure_default_targeting

feature_dir = Path(sys.argv[1])
project_root = Path(sys.argv[2])
feature_slug = sys.argv[3]
deployment_mode = sys.argv[4]

ensure_default_targeting(
    feature_dir=feature_dir,
    project_root=project_root,
    feature_slug=feature_slug,
    deployment_mode=deployment_mode,
)
PY
fi

if $JSON_MODE; then
  # Downstream commands prefer JSON so they can fetch absolute paths quickly.
  # Include workspace-aware paths for templates
  printf '{"BRANCH_NAME":"%s","CURRENT_GIT_BRANCH":"%s","REQUEST_FILE":"%s","SPEC_FILE":"%s","FEATURE_DIR":"%s","GBM_ROOT":"%s","WORKSPACE_ROOT":"%s","CONSTITUTION_PATH":"%s","ARCHITECTURE_DIRS":"%s","MODE":"%s","DEFER_FEATURE_DIR_CREATION":"%s"}\n' \
    "$BRANCH" "$CURRENT_GIT_BRANCH" "$REQUEST_FILE" "$SPEC_FILE" "$FEATURE_DIR" "$GBM_ROOT" "$WORKSPACE_ROOT" "$CONSTITUTION_PATH" "$ARCHITECTURE_DIRS" "$DEPLOYMENT_MODE" "$DEFER_FEATURE_DIR_CREATION"
else
  # Human-friendly output keeps shell users aware of generated resources.
  echo "BRANCH_NAME: $BRANCH"
  echo "CURRENT_GIT_BRANCH: $CURRENT_GIT_BRANCH"
  echo "REQUEST_FILE: $REQUEST_FILE"
  echo "SPEC_FILE: $SPEC_FILE"
  echo "FEATURE_DIR: $FEATURE_DIR"
  echo "GBM_ROOT: $GBM_ROOT"
  echo "WORKSPACE_ROOT: $WORKSPACE_ROOT"
  echo "CONSTITUTION_PATH: $CONSTITUTION_PATH"
  echo "ARCHITECTURE_DIRS: $ARCHITECTURE_DIRS"
  echo "MODE: $DEPLOYMENT_MODE"
  echo "DEFER_FEATURE_DIR_CREATION: $DEFER_FEATURE_DIR_CREATION"
fi

# Record metadata for this artifact (optional, non-blocking)
# Note: User Goals extraction will happen after AI agent writes request content
if command -v python3 >/dev/null 2>&1; then
  METADATA_SCRIPT="$SCRIPT_DIR/../record-metadata.py"
  if [[ -f "$METADATA_SCRIPT" ]]; then
    python3 "$METADATA_SCRIPT" \
      --feature-name "$BRANCH" \
      --command "request" \
      --artifact-path "$REQUEST_FILE" \
      --repo-root "$GBM_ROOT" \
      >/dev/null 2>&1 || true
  fi
fi
