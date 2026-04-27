#!/usr/bin/env bash
# Purpose : Prime the `/plan` phase with the correct directory and template.
# Why     : Guarantees planners operate in the feature context determined by
#           earlier steps, keeping architecture artifacts organized.
# How     : Loads shared helpers, verifies branch naming, seeds plan templates,
#           and returns canonical paths via JSON or human-readable output.

set -e

# Parse command line arguments
JSON_MODE=false
ARGS=()

for arg in "$@"; do
    case "$arg" in
        --json) 
            JSON_MODE=true 
            ;;
        --help|-h) 
            echo "Usage: $0 [--json]"
            echo "  --json    Output results in JSON format"
            echo "  --help    Show this help message"
            exit 0 
            ;;
        *) 
            ARGS+=("$arg") 
            ;;
    esac
done

# Get script directory and load common functions
SCRIPT_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

# Surface multi-root ambiguity early (advisory, non-blocking)
warn_root_ambiguity

# =============================================================================
# SETUP COMPLETION MARKER CHECK
# =============================================================================
GBM_ROOT_FOR_SETUP=$(get_gobuildme_root 2>/dev/null || echo "")
if [[ -n "$GBM_ROOT_FOR_SETUP" ]]; then
  SETUP_MARKER_PLAN="$GBM_ROOT_FOR_SETUP/.gobuildme/config/setup.done"
  SKIP_SETUP_CHECK="${GBM_SKIP_SETUP_CHECK:-false}"
  BOOTSTRAP_STATUS_PLAN="complete"
  if [[ "$SKIP_SETUP_CHECK" != "true" ]]; then
    BOOTSTRAP_STATUS_PLAN="$(bootstrap_status "$GBM_ROOT_FOR_SETUP")"
  fi
  if [[ "$SKIP_SETUP_CHECK" != "true" ]] && [[ "$BOOTSTRAP_STATUS_PLAN" != "complete" ]]; then
    MANIFEST_FILE_PLAN="$GBM_ROOT_FOR_SETUP/.gobuildme/manifest.json"
    SETUP_GATE_MODE_PLAN="$(read_setup_gate_mode "$MANIFEST_FILE_PLAN")"
    if [[ "$SETUP_GATE_MODE_PLAN" == "block" ]]; then
      echo "❌ Bootstrap Required" >&2
      echo "" >&2
      echo "   Local project bootstrap is incomplete for this repo." >&2
      echo "   Bootstrap is required before running /gbm.plan." >&2
      echo "" >&2
      echo "   Run: gobuildme init --here" >&2
      echo "   Or:  /gbm.setup   (compatibility repair)" >&2
      echo "   Then retry: /gbm.plan" >&2
      echo "" >&2
      echo "   To skip this check: export GBM_SKIP_SETUP_CHECK=true" >&2
      exit 1
    elif [[ "$SETUP_GATE_MODE_PLAN" != "off" ]]; then
      echo "⚠️  Bootstrap Recommended" >&2
      echo "   Local bootstrap is incomplete. Run gobuildme init --here first for best results." >&2
    fi
  fi
fi

# Get all paths and variables from common functions
eval $(get_feature_paths)

# Resolve workflow mode (full/lite/quickfix) from feature context.
# MODE from get_feature_paths is deployment mode (single/monorepo/workspace).
WORKFLOW_MODE_RESOLVED="full"
MODE_SCRIPT="$SCRIPT_DIR/get-feature-mode.sh"
if [[ -n "${FEATURE_DIR:-}" ]] && [[ -x "$MODE_SCRIPT" ]]; then
  DETECTED_WORKFLOW_MODE="$("$MODE_SCRIPT" --feature-dir "$FEATURE_DIR" 2>/dev/null || echo "")"
  case "$DETECTED_WORKFLOW_MODE" in
    full|lite|quickfix) WORKFLOW_MODE_RESOLVED="$DETECTED_WORKFLOW_MODE" ;;
  esac
fi

# Workspace/monorepo readiness preflight (blocking for /plan).
if [[ -x "$SCRIPT_DIR/check-workspace-readiness.sh" ]]; then
  if ! "$SCRIPT_DIR/check-workspace-readiness.sh" --mode "$WORKFLOW_MODE_RESOLVED"; then
    echo "❌ Workspace readiness check failed. Resolve workspace/epic consistency before running /gbm.plan." >&2
    exit 1
  fi
fi

# Enforce pre-plan spec-quality gate when /gbm.validate has produced a verdict.
SPEC_QUALITY_FILE="$FEATURE_DIR/validation/spec-quality.json"
if [[ -f "$SPEC_QUALITY_FILE" ]]; then
  PY_CMD=""
  if command -v python3 >/dev/null 2>&1; then
    PY_CMD="python3"
  elif command -v python >/dev/null 2>&1; then
    PY_CMD="python"
  fi

  SPEC_QUALITY_STATUS=""
  SPEC_QUALITY_BLOCKING_COUNT=""
  if [[ -n "$PY_CMD" ]]; then
    SPEC_QUALITY_STATUS=$("$PY_CMD" - "$SPEC_QUALITY_FILE" <<'PYEOF' 2>/dev/null || true
import json
import sys

path = sys.argv[1]
try:
    data = json.load(open(path, "r", encoding="utf-8"))
except Exception:
    print("")
    raise SystemExit(0)

status = str(data.get("status", "")).strip().lower()
print(status)
PYEOF
)
    SPEC_QUALITY_BLOCKING_COUNT=$("$PY_CMD" - "$SPEC_QUALITY_FILE" <<'PYEOF' 2>/dev/null || true
import json
import sys

path = sys.argv[1]
try:
    data = json.load(open(path, "r", encoding="utf-8"))
except Exception:
    print("0")
    raise SystemExit(0)

blocking = data.get("blocking_items", [])
if isinstance(blocking, list):
    print(str(len(blocking)))
else:
    print("0")
PYEOF
)
  else
    SPEC_QUALITY_STATUS=$(grep -Eo '"status"[[:space:]]*:[[:space:]]*"[A-Za-z_]+"' "$SPEC_QUALITY_FILE" 2>/dev/null | head -1 | sed -E 's/.*"([A-Za-z_]+)".*/\1/' | tr '[:upper:]' '[:lower:]')
    SPEC_QUALITY_BLOCKING_COUNT=$(grep -c '"severity"[[:space:]]*:[[:space:]]*"ERROR"' "$SPEC_QUALITY_FILE" 2>/dev/null || echo "0")
  fi

  if [[ "$SPEC_QUALITY_STATUS" == "block" ]]; then
    echo "❌ Spec Quality Gate Blocked" >&2
    echo "" >&2
    echo "   /gbm.validate reported BLOCK for this feature." >&2
    echo "   /gbm.plan is blocked until validation issues are resolved." >&2
    if [[ -n "$SPEC_QUALITY_BLOCKING_COUNT" ]]; then
      echo "   Blocking items: $SPEC_QUALITY_BLOCKING_COUNT" >&2
    fi
    echo "" >&2
    echo "   Resolve issues in $FEATURE_DIR/validation/spec-quality.json" >&2
    echo "   Then re-run: /gbm.validate" >&2
    echo "   Then retry: /gbm.plan" >&2
    exit 1
  fi
fi

# Enforce design-quality gate when harness report exists.
DESIGN_QUALITY_FILE="$FEATURE_DIR/validation/design-quality.json"
if [[ -f "$DESIGN_QUALITY_FILE" ]]; then
  PY_CMD=""
  if command -v python3 >/dev/null 2>&1; then
    PY_CMD="python3"
  elif command -v python >/dev/null 2>&1; then
    PY_CMD="python"
  fi

  DESIGN_QUALITY_STATUS=""
  if [[ -n "$PY_CMD" ]]; then
    DESIGN_QUALITY_STATUS=$("$PY_CMD" - "$DESIGN_QUALITY_FILE" <<'PYEOF' 2>/dev/null || true
import json
import sys

path = sys.argv[1]
try:
    data = json.load(open(path, "r", encoding="utf-8"))
except Exception:
    print("")
    raise SystemExit(0)

status = str(data.get("status", "")).strip().lower()
print(status)
PYEOF
)
  else
    DESIGN_QUALITY_STATUS=$(grep -Eo '"status"[[:space:]]*:[[:space:]]*"[A-Za-z_]+"' "$DESIGN_QUALITY_FILE" 2>/dev/null | head -1 | sed -E 's/.*"([A-Za-z_]+)".*/\1/' | tr '[:upper:]' '[:lower:]')
  fi

  WORKFLOW_MODE_LOWER=$(echo "${WORKFLOW_MODE_RESOLVED:-full}" | tr '[:upper:]' '[:lower:]')
  if [[ "$DESIGN_QUALITY_STATUS" == "design_needs_revision" ]]; then
    if [[ "$WORKFLOW_MODE_LOWER" == "full" ]]; then
      echo "❌ Design Quality Gate Blocked" >&2
      echo "" >&2
      echo "   harness design-quality reported DESIGN_NEEDS_REVISION." >&2
      echo "   /gbm.plan is blocked in full mode until design issues are resolved." >&2
      echo "" >&2
      echo "   Resolve issues in $FEATURE_DIR/validation/design-quality.json" >&2
      echo "   Then re-run: gobuildme harness design-quality $CURRENT_BRANCH --mode full --enforcement enforce --json" >&2
      echo "   Then retry: /gbm.plan" >&2
      exit 1
    elif [[ "$WORKFLOW_MODE_LOWER" == "lite" ]]; then
      echo "❌ Design Quality Gate Blocked" >&2
      echo "" >&2
      echo "   harness design-quality reported DESIGN_NEEDS_REVISION." >&2
      echo "   Strict-lite planning does not allow design-quality failures to pass as warnings." >&2
      echo "" >&2
      echo "   Resolve issues in $FEATURE_DIR/validation/design-quality.json" >&2
      echo "   Then re-run: gobuildme harness design-quality $CURRENT_BRANCH --mode lite --enforcement block --json" >&2
      echo "   Then retry the lite planning flow." >&2
      exit 1
    fi
  fi
fi

# Check branch context. /gbm.plan allows protected branches for planning work,
# but still warns so downstream implementation stages can require a feature branch.
check_feature_branch "$CURRENT_BRANCH" "$HAS_GIT" "true" || exit 1

# /gbm.plan requires an enriched full spec, not the request-phase prospective stub
# and not a lite/quickfix-derived enriched spec.
SPEC_FILE="$FEATURE_DIR/spec.md"
if [[ ! -f "$SPEC_FILE" ]]; then
  echo "❌ spec.md not found." >&2
  echo "" >&2
  echo "   /gbm.plan requires a full specification." >&2
  echo "   Run: /gbm.specify" >&2
  exit 1
fi

# Ensure canonical target/context artifacts exist before planning proceeds.
PYTHON_CMD="$(resolve_gobuildme_python_cmd || true)"
if [[ -n "$PYTHON_CMD" ]]; then
  invoke_gobuildme_python - "$FEATURE_DIR" "$GBM_ROOT" "$CURRENT_BRANCH" "$MODE" <<'PY' >/dev/null 2>&1 || true
from pathlib import Path
import sys

from gobuildme_cli.core.targeting import ensure_default_targeting

ensure_default_targeting(
    feature_dir=Path(sys.argv[1]),
    project_root=Path(sys.argv[2]),
    feature_slug=sys.argv[3],
    deployment_mode=sys.argv[4],
)
PY
fi

SPEC_ARTIFACT_TYPE=$(grep -E '^[[:space:]]*artifact_type:[[:space:]]*("specify"|'"'"'specify'"'"'|specify|"spec"|'"'"'spec'"'"'|spec)[[:space:]]*$' "$SPEC_FILE" 2>/dev/null | head -1 | sed -E 's/.*:[[:space:]]*["'"'"'"'"'"']?([^"'"'"'"'"'"'[:space:]]+)["'"'"'"'"'"']?[[:space:]]*$/\1/' | tr '[:upper:]' '[:lower:]')
SPEC_WORKFLOW_MODE=$(grep -E '^[[:space:]]*workflow_mode:[[:space:]]*("full"|'"'"'full'"'"'|full|"lite"|'"'"'lite'"'"'|lite|"quickfix"|'"'"'quickfix'"'"'|quickfix)[[:space:]]*$' "$SPEC_FILE" 2>/dev/null | head -1 | sed -E 's/.*:[[:space:]]*["'"'"'"'"'"']?([^"'"'"'"'"'"'[:space:]]+)["'"'"'"'"'"']?[[:space:]]*$/\1/' | tr '[:upper:]' '[:lower:]')

if [[ "$SPEC_ARTIFACT_TYPE" == "spec" ]]; then
  echo "❌ spec.md is still a minimal prospective artifact (artifact_type: spec)." >&2
  echo "" >&2
  echo "   Run /gbm.specify to expand it to a full specification before planning." >&2
  exit 1
fi

if [[ "$SPEC_ARTIFACT_TYPE" == "specify" ]] && [[ "$SPEC_WORKFLOW_MODE" == "lite" || "$SPEC_WORKFLOW_MODE" == "quickfix" ]]; then
  echo "❌ spec.md was created in lite/quickfix mode and lacks full specification structure." >&2
  echo "" >&2
  echo "   Run /gbm.specify to expand it to a full specification before planning." >&2
  exit 1
fi

# Verify that /gbm.specify left machine-readable skill receipts before /gbm.plan
# can proceed in full mode.
VERIFY_SKILL_SCRIPT="$SCRIPT_DIR/verify-skill-receipts.sh"
if [[ "$WORKFLOW_MODE_RESOLVED" == "full" ]] && [[ -x "$VERIFY_SKILL_SCRIPT" ]]; then
  if ! "$VERIFY_SKILL_SCRIPT" \
      --feature-dir "$FEATURE_DIR" \
      --command "gbm.specify" \
      --required-skill "gbm-pattern-discovery" \
      --required-skill "gbm-spec-quality" \
      --allow-not-needed-required "gbm-pattern-discovery" \
      --recommended-skill "gbm-assumption-extractor" \
      --recommended-skill "memex" \
      --recommended-skill "gbm-research-codebase" \
      --recommended-skill "gbm-research" \
      --json >/dev/null 2>&1; then
    echo "❌ Specify skill receipt verification failed." >&2
    echo "" >&2
    echo "   /gbm.plan requires a complete /gbm.specify skill receipt in full mode." >&2
    echo "   Missing or invalid receipts were detected in $FEATURE_DIR/validation/specify-skills.json" >&2
    echo "" >&2
    echo "   Re-run: /gbm.specify" >&2
    echo "   Then retry: /gbm.plan" >&2
    exit 1
  fi
fi

# Copy plan template if it exists (use GBM_ROOT for workspace-aware templates)
TEMPLATE="$GBM_ROOT/.gobuildme/templates/plan-template.md"
if [[ -f "$TEMPLATE" ]]; then
    cp "$TEMPLATE" "$IMPL_PLAN"
    echo "Copied plan template to $IMPL_PLAN"
else
    echo "Warning: Plan template not found at $TEMPLATE"
    # Create a basic plan file if template doesn't exist
    touch "$IMPL_PLAN"
fi

# Get agent-specific skills directory
SKILLS_DIR=$(get_skills_dir 2>/dev/null || echo ".claude/skills")

# Workspace repos resolution (Fix 20 + R4: seed from slice registry for epic branches)
WORKSPACE_REPOS=""
if [ "$MODE" = "workspace" ] || [ "$MODE" = "monorepo" ]; then
  CURRENT_REPO_REL=""
  if [ -n "$WORKSPACE_ROOT" ] && [ "$GBM_ROOT" != "$WORKSPACE_ROOT" ]; then
    CURRENT_REPO_REL=$(python3 -c "import os; print(os.path.relpath('$GBM_ROOT', '$WORKSPACE_ROOT'))" 2>/dev/null || true)
  fi
  # Seed from slice registry if on an epic branch (contains --)
  if echo "$CURRENT_BRANCH" | grep -q -- '--'; then
    EPIC_NAME="${CURRENT_BRANCH%%--*}"
    SLICE_REGISTRY="${WORKSPACE_ROOT:+$WORKSPACE_ROOT/.gobuildme/specs/epics/$EPIC_NAME/slice-registry.yaml}"
    if [ -n "$SLICE_REGISTRY" ] && [ -f "$SLICE_REGISTRY" ]; then
      # Extract repos from slice registry via repo_path: fields (cross-repo slices)
      REGISTRY_REPOS=$(grep -E 'repo_path:' "$SLICE_REGISTRY" 2>/dev/null | sed "s/.*repo_path:[[:space:]]*//" | sed "s/['\"]//g" | grep -v '^null$' | grep -v '^$' | tr '\n' ',' | sed 's/,$//')
      if [ -n "$REGISTRY_REPOS" ]; then
        # Combine current repo with registry repos (deduplicated later by budget resolver)
        WORKSPACE_REPOS="${CURRENT_REPO_REL:+$CURRENT_REPO_REL,}$REGISTRY_REPOS"
      else
        WORKSPACE_REPOS="${CURRENT_REPO_REL:-}"
      fi
    else
      WORKSPACE_REPOS="${CURRENT_REPO_REL:-}"
    fi
  else
    WORKSPACE_REPOS="${CURRENT_REPO_REL:-}"
  fi
fi

# Build context_scope.repos — avoid emitting [""] for empty workspace
if [ -n "$WORKSPACE_REPOS" ]; then
  CONTEXT_REPOS_JSON="[\"$WORKSPACE_REPOS\"]"
else
  CONTEXT_REPOS_JSON="[]"
fi

# Resolve context budget (dependency repos + trimming)
CONTEXT_BUDGET=$(resolve_context_budget "$CONTEXT_REPOS_JSON" "$WORKSPACE_ROOT")
CB_REPOS=$(echo "$CONTEXT_BUDGET" | python3 -c "import json,sys; d=json.load(sys.stdin); print(json.dumps(d['repos']))" 2>/dev/null || echo "$CONTEXT_REPOS_JSON")
CB_DEP_REPOS=$(echo "$CONTEXT_BUDGET" | python3 -c "import json,sys; d=json.load(sys.stdin); print(json.dumps(d['dependency_repos']))" 2>/dev/null || echo "[]")
CB_TOTAL=$(echo "$CONTEXT_BUDGET" | python3 -c "import json,sys; d=json.load(sys.stdin); print(d['total_repos'])" 2>/dev/null || echo "0")
CB_TRUNCATED=$(echo "$CONTEXT_BUDGET" | python3 -c "import json,sys; d=json.load(sys.stdin); print('true' if d['truncated'] else 'false')" 2>/dev/null || echo "false")
CB_DROPPED=$(echo "$CONTEXT_BUDGET" | python3 -c "import json,sys; d=json.load(sys.stdin); print(json.dumps(d['dropped_repos']))" 2>/dev/null || echo "[]")

# Output results (include workspace-aware paths for templates)
if $JSON_MODE; then
    printf '{"FEATURE_SPEC":"%s","IMPL_PLAN":"%s","FEATURE_DIR":"%s","BRANCH":"%s","HAS_GIT":"%s","GBM_ROOT":"%s","WORKSPACE_ROOT":"%s","CONSTITUTION_PATH":"%s","ARCHITECTURE_DIRS":"%s","MODE":"%s","SKILLS_DIR":"%s","workspace_repos":"%s","context_scope":{"repos":%s,"dependency_repos":%s,"total_repos":%d},"truncated":%s,"dropped_repos":%s}\n' \
        "$FEATURE_SPEC" "$IMPL_PLAN" "$FEATURE_DIR" "$CURRENT_BRANCH" "$HAS_GIT" "$GBM_ROOT" "$WORKSPACE_ROOT" "$CONSTITUTION_PATH" "$ARCHITECTURE_DIRS" "$MODE" "$SKILLS_DIR" "$WORKSPACE_REPOS" "$CB_REPOS" "$CB_DEP_REPOS" "$CB_TOTAL" "$CB_TRUNCATED" "$CB_DROPPED"
else
    echo "FEATURE_SPEC: $FEATURE_SPEC"
    echo "IMPL_PLAN: $IMPL_PLAN"
    echo "FEATURE_DIR: $FEATURE_DIR"
    echo "BRANCH: $CURRENT_BRANCH"
    echo "HAS_GIT: $HAS_GIT"
    echo "GBM_ROOT: $GBM_ROOT"
    echo "WORKSPACE_ROOT: $WORKSPACE_ROOT"
    echo "CONSTITUTION_PATH: $CONSTITUTION_PATH"
    echo "ARCHITECTURE_DIRS: $ARCHITECTURE_DIRS"
    echo "MODE: $MODE"
fi

# Record metadata for spec.md (if it exists)
# This happens after AI agent has written to spec.md from /specify command
if command -v python3 >/dev/null 2>&1; then
  METADATA_SCRIPT="$SCRIPT_DIR/../record-metadata.py"
  if [[ -f "$METADATA_SCRIPT" ]] && [[ -f "$FEATURE_SPEC" ]]; then
    python3 "$METADATA_SCRIPT" \
      --feature-name "$CURRENT_BRANCH" \
      --command "specify" \
      --artifact-path "$FEATURE_SPEC" \
      --repo-root "$GBM_ROOT" \
      >/dev/null 2>&1 || true
  fi
fi
