#!/usr/bin/env bash
# Purpose : Validate prerequisites and load context for /gbm.iterate (scope change).
# Why     : Supports modifying feature scope mid-implementation while preserving work.
# How     : Validates request.md exists, checks branch, loads artifact state, outputs JSON.
#
# Usage:
#   iterate-context.sh          # Returns JSON with feature context for iteration

set -euo pipefail

SCRIPT_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

# Helper: pipe lines to python3 for JSON-safe array encoding
json_array() {
  python3 -c 'import json,sys; print(json.dumps([l.rstrip("\n") for l in sys.stdin if l.strip()], ensure_ascii=True))'
}

# Helper: JSON-escape a string value
json_escape() {
  python3 -c 'import json,sys; print(json.dumps(sys.argv[1]))' "$1"
}

# Get GBM root and workspace root
GBM_ROOT=$(get_gobuildme_root)
WORKSPACE_ROOT=$(get_workspace_root)
BRANCH=$(get_current_branch)
MODE=$(get_mode)

# Check for protected branch — block for iterate (it modifies files)
case "$BRANCH" in
  main|master|develop|dev|staging|production|prod)
    printf '{"error":"Cannot iterate on protected branch %s. Switch to a feature branch first."}\n' "$BRANCH"
    exit 0
    ;;
esac

# Resolve feature directory
FEATURE_DIR=$(get_feature_dir "$BRANCH")

# Validate request.md exists (minimum prerequisite)
if [ ! -d "$FEATURE_DIR" ] || [ ! -f "$FEATURE_DIR/request.md" ]; then
  printf '{"error":"No feature found for branch %s. Run /gbm.request first."}\n' "$BRANCH"
  exit 0
fi

# Check workflow mode
WORKFLOW_MODE="full"
if [ -x "$SCRIPT_DIR/get-feature-mode.sh" ]; then
  DETECTED_MODE=$("$SCRIPT_DIR/get-feature-mode.sh" --feature-dir "$FEATURE_DIR" 2>/dev/null || echo "")
  case "$DETECTED_MODE" in
    lite|full|quickfix) WORKFLOW_MODE="$DETECTED_MODE" ;;
  esac
fi

# Artifact existence checks
TASKS="$FEATURE_DIR/tasks.md"
VERIFICATION_MATRIX="$FEATURE_DIR/verification/verification-matrix.json"
SCOPE_JSON="$FEATURE_DIR/scope.json"

HAS_REQUEST="true"
HAS_SPEC="false";     [ -f "$FEATURE_DIR/spec.md" ]    && HAS_SPEC="true"
HAS_PLAN="false";     [ -f "$FEATURE_DIR/plan.md" ]    && HAS_PLAN="true"
HAS_TASKS="false";    [ -f "$TASKS" ]                   && HAS_TASKS="true"
HAS_SCOPE="false";    [ -f "$SCOPE_JSON" ]              && HAS_SCOPE="true"
HAS_VERIFICATION="false"; [ -f "$VERIFICATION_MATRIX" ] && HAS_VERIFICATION="true"

# Task counting (bash 3.2 safe, excludes [~] removed tasks)
TOTAL=0
COMPLETED=0
REMAINING=0
PERCENTAGE=0

if [ -f "$TASKS" ]; then
  TOTAL=$(grep -cE "^[[:space:]]*- \[[ xX]\]" "$TASKS" 2>/dev/null || true)
  TOTAL=${TOTAL:-0}
  COMPLETED=$(grep -cE "^[[:space:]]*- \[[xX]\]" "$TASKS" 2>/dev/null || true)
  COMPLETED=${COMPLETED:-0}
  REMAINING=$((TOTAL - COMPLETED))
  if [ "$TOTAL" -gt 0 ]; then
    PERCENTAGE=$((COMPLETED * 100 / TOTAL))
  fi
fi

# Build AVAILABLE_DOCS list
docs=()
[ -f "$FEATURE_DIR/research.md" ]                         && docs+=("research.md")
[ -f "$FEATURE_DIR/data-model.md" ]                       && docs+=("data-model.md")
if [ -d "$FEATURE_DIR/contracts" ] && [ -n "$(ls -A "$FEATURE_DIR/contracts" 2>/dev/null)" ]; then
  docs+=("contracts/")
fi
[ -f "$FEATURE_DIR/quickstart.md" ]                       && docs+=("quickstart.md")
[ -f "$TASKS" ]                                            && docs+=("tasks.md")

# Build JSON array for AVAILABLE_DOCS (use json_array helper for safe escaping)
if [ ${#docs[@]} -eq 0 ]; then
  DOCS_JSON="[]"
else
  DOCS_JSON=$(printf '%s\n' "${docs[@]}" | json_array)
fi

# Read persona (primary: feature_persona; fallback: driver for legacy)
PERSONA=""
PERSONA_FILE="$FEATURE_DIR/persona.yaml"
if [ -f "$PERSONA_FILE" ]; then
  PERSONA=$(yaml_get "$PERSONA_FILE" "feature_persona" 2>/dev/null || echo "")
  if [ -z "$PERSONA" ]; then
    PERSONA=$(yaml_get "$PERSONA_FILE" "driver" 2>/dev/null || echo "")
  fi
fi
if [ -z "$PERSONA" ]; then
  # Persona precedence: repo-level first, workspace fallback
  PERSONA=$(read_default_persona_value "$GBM_ROOT" 2>/dev/null || echo "")
  if [ -z "$PERSONA" ] && [ -n "$WORKSPACE_ROOT" ]; then
    PERSONA=$(read_default_persona_value "$WORKSPACE_ROOT" 2>/dev/null || echo "")
  fi
fi

# Constitution path
CONSTITUTION_PATH=$(get_constitution_path)

# Architecture directories
ARCH_DIRS_JSON=$( (get_architecture_dirs || true) | json_array)

# Epic/slice detection
EPIC_CONTEXT=""
WARNING=""
REGISTRY=""
if echo "$BRANCH" | grep -q -- '--'; then
  EPIC_PART=$(echo "$BRANCH" | sed 's/--.*//')
  SLICE_PART=$(echo "$BRANCH" | sed 's/.*--//')
  REGISTRY=""
  if [ -n "${WORKSPACE_ROOT:-}" ] && [ -f "$WORKSPACE_ROOT/.gobuildme/specs/epics/$EPIC_PART/slice-registry.yaml" ]; then
    REGISTRY="$WORKSPACE_ROOT/.gobuildme/specs/epics/$EPIC_PART/slice-registry.yaml"
  elif [ -f "$GBM_ROOT/.gobuildme/specs/epics/$EPIC_PART/slice-registry.yaml" ]; then
    REGISTRY="$GBM_ROOT/.gobuildme/specs/epics/$EPIC_PART/slice-registry.yaml"
  fi
  if [ -n "$REGISTRY" ]; then
    EPIC_CONTEXT="epic:$EPIC_PART,slice:$SLICE_PART,registry:$REGISTRY"
  else
    EPIC_CONTEXT="epic:$EPIC_PART,slice:$SLICE_PART"
    EXPECTED_REG_ROOT="${WORKSPACE_ROOT:-$GBM_ROOT}"
    EXPECTED_REG="$EXPECTED_REG_ROOT/.gobuildme/specs/epics/$EPIC_PART/slice-registry.yaml"
    WARNING="Orphan slice: no slice-registry.yaml found. Expected at $EXPECTED_REG. Run /gbm.request from epic root to create the registry."
  fi
fi

# Workspace repos resolution (Fix 20: context management)
WORKSPACE_REPOS_JSON="[]"
if [ "$MODE" = "workspace" ] || [ "$MODE" = "monorepo" ]; then
  # For epic--slice branches: resolve involved repos from slice registry
  if [ -n "$REGISTRY" ] && [ -f "$REGISTRY" ]; then
    WORKSPACE_REPOS_JSON=$(grep -E 'repos:|relative_path:' "$REGISTRY" 2>/dev/null | \
      grep 'relative_path:' | sed 's/.*relative_path:[[:space:]]*//' | \
      sed "s/['\"]//g" | json_array 2>/dev/null || echo "[]")
  fi
  # Fallback: current repo only
  if [ "$WORKSPACE_REPOS_JSON" = "[]" ]; then
    CURRENT_REPO_REL=""
    if [ -n "$WORKSPACE_ROOT" ] && [ "$GBM_ROOT" != "$WORKSPACE_ROOT" ]; then
      CURRENT_REPO_REL=$(python3 -c "import os; print(os.path.relpath('$GBM_ROOT', '$WORKSPACE_ROOT'))" 2>/dev/null || true)
    fi
    if [ -n "$CURRENT_REPO_REL" ]; then
      WORKSPACE_REPOS_JSON=$(printf '%s\n' "$CURRENT_REPO_REL" | json_array)
    fi
  fi
fi

# Skills manifest path and freshness check
MANIFEST_PATH="${GBM_ROOT}/.gobuildme/skills-registry.json"

if [ -f "$MANIFEST_PATH" ]; then
    if MANIFEST_FRESH=$(invoke_gobuildme_python -c "
from gobuildme_cli.harness.skills import check_freshness
from gobuildme_cli.core.roots import get_gobuildme_root
r = get_gobuildme_root()
print('true' if r and all(check_freshness(str(r)).values()) else 'false')
" 2>/dev/null); then
      :
    else
      MANIFEST_FRESH="false"
    fi
else
    MANIFEST_FRESH="false"
fi

# Spec semantics config (always enabled)
SPEC_SEMANTICS_ENABLED="true"
SPEC_SEMANTICS_DELTA_DIR_NAME="delta-specs"
SPEC_SEMANTICS_CANONICAL_DIR="specs/system"
HAS_DELTA_SPECS="false"

# Helper: validate a path-type spec_semantics value (rejects `..` traversal, no leading slash,
# alphanumeric/hyphens/underscores/dots/forward-slashes only). Returns default on failure.
_valid_ss_path() {
  local val="$1" default="$2"
  if [ -z "$val" ]; then echo "$default"; return; fi
  if echo "$val" | grep -qE '(^\s*$|\.\.(/|$)|^[/\\])'; then echo "$default"; return; fi
  if ! echo "$val" | grep -qE '^[a-zA-Z0-9._/-]+$'; then echo "$default"; return; fi
  echo "$val"
}

MANIFEST_JSON="$GBM_ROOT/.gobuildme/manifest.json"
if [ -f "$MANIFEST_JSON" ]; then
  # Spec semantics is always enabled — ignore manifest enabled value
  SPEC_SEMANTICS_ENABLED="true"
  SPEC_SEMANTICS_DELTA_DIR_NAME=$(python3 -c "
import json,sys
try:
  ss=json.load(open(sys.argv[1])).get('spec_semantics',{})
  v=ss.get('delta_dir_name','delta-specs')
  print(v if isinstance(v,str) and v else 'delta-specs')
except Exception: print('delta-specs')
" "$MANIFEST_JSON" 2>/dev/null || echo "delta-specs")
  SPEC_SEMANTICS_CANONICAL_DIR=$(python3 -c "
import json,sys
try:
  ss=json.load(open(sys.argv[1])).get('spec_semantics',{})
  v=ss.get('canonical_dir','specs/system')
  print(v if isinstance(v,str) and v else 'specs/system')
except Exception: print('specs/system')
" "$MANIFEST_JSON" 2>/dev/null || echo "specs/system")
fi

# Validate path values: reject path traversal, leading slash, unsafe characters
SPEC_SEMANTICS_DELTA_DIR_NAME=$(_valid_ss_path "$SPEC_SEMANTICS_DELTA_DIR_NAME" "delta-specs")
SPEC_SEMANTICS_CANONICAL_DIR=$(_valid_ss_path "$SPEC_SEMANTICS_CANONICAL_DIR" "specs/system")

DELTA_SPECS_DIR="$FEATURE_DIR/$SPEC_SEMANTICS_DELTA_DIR_NAME"
if [ "$SPEC_SEMANTICS_ENABLED" = "true" ] && [ -d "$DELTA_SPECS_DIR" ]; then
  if find "$DELTA_SPECS_DIR" -maxdepth 2 -name "spec.md" 2>/dev/null | grep -q .; then
    HAS_DELTA_SPECS="true"
  fi
fi

# Resolve context budget (dependency repos + trimming)
CONTEXT_BUDGET=$(resolve_context_budget "$WORKSPACE_REPOS_JSON" "$WORKSPACE_ROOT")
CONTEXT_SCOPE_REPOS=$(echo "$CONTEXT_BUDGET" | python3 -c "import json,sys; d=json.load(sys.stdin); print(json.dumps(d['repos']))" 2>/dev/null || echo "$WORKSPACE_REPOS_JSON")
CONTEXT_DEP_REPOS=$(echo "$CONTEXT_BUDGET" | python3 -c "import json,sys; d=json.load(sys.stdin); print(json.dumps(d['dependency_repos']))" 2>/dev/null || echo "[]")
CONTEXT_TOTAL_REPOS=$(echo "$CONTEXT_BUDGET" | python3 -c "import json,sys; d=json.load(sys.stdin); print(d['total_repos'])" 2>/dev/null || echo "0")
CONTEXT_TRUNCATED=$(echo "$CONTEXT_BUDGET" | python3 -c "import json,sys; d=json.load(sys.stdin); print('true' if d['truncated'] else 'false')" 2>/dev/null || echo "false")
CONTEXT_DROPPED_REPOS=$(echo "$CONTEXT_BUDGET" | python3 -c "import json,sys; d=json.load(sys.stdin); print(json.dumps(d['dropped_repos']))" 2>/dev/null || echo "[]")

# Build JSON output
ESCAPED_FEATURE_DIR=$(json_escape "$FEATURE_DIR")
ESCAPED_BRANCH=$(json_escape "$BRANCH")
ESCAPED_GBM_ROOT=$(json_escape "$GBM_ROOT")
ESCAPED_WORKSPACE_ROOT=$(json_escape "$WORKSPACE_ROOT")
ESCAPED_PERSONA=$(json_escape "$PERSONA")
ESCAPED_CONSTITUTION=$(json_escape "$CONSTITUTION_PATH")
ESCAPED_EPIC=$(json_escape "$EPIC_CONTEXT")
ESCAPED_MANIFEST_PATH=$(json_escape "$MANIFEST_PATH")
ESCAPED_SS_DELTA_DIR=$(json_escape "$SPEC_SEMANTICS_DELTA_DIR_NAME")
ESCAPED_SS_CANONICAL=$(json_escape "$SPEC_SEMANTICS_CANONICAL_DIR")

printf '{
  "feature_dir":%s,
  "branch":%s,
  "gbm_root":%s,
  "workspace_root":%s,
  "mode":"%s",
  "workflow_mode":"%s",
  "artifacts":{"request":%s,"spec":%s,"plan":%s,"tasks":%s,"scope_json":%s,"verification_matrix":%s},
  "task_progress":{"total":%d,"completed":%d,"remaining":%d,"percentage":%d},
  "available_docs":%s,
  "constitution_path":%s,
  "architecture_dirs":%s,
  "persona":%s,
  "epic_context":%s,
  "spec_semantics":{"enabled":%s,"delta_dir_name":%s,"canonical_dir":%s,"has_delta_specs":%s},
  "workspace_repos":%s,
  "context_scope":{"repos":%s,"dependency_repos":%s,"total_repos":%d},
  "truncated":%s,
  "dropped_repos":%s,
  "SKILLS_MANIFEST_PATH":%s,
  "MANIFEST_FRESH":"%s"%s
}\n' \
  "$ESCAPED_FEATURE_DIR" \
  "$ESCAPED_BRANCH" \
  "$ESCAPED_GBM_ROOT" \
  "$ESCAPED_WORKSPACE_ROOT" \
  "$MODE" \
  "$WORKFLOW_MODE" \
  "$HAS_REQUEST" "$HAS_SPEC" "$HAS_PLAN" "$HAS_TASKS" "$HAS_SCOPE" "$HAS_VERIFICATION" \
  "$TOTAL" "$COMPLETED" "$REMAINING" "$PERCENTAGE" \
  "$DOCS_JSON" \
  "$ESCAPED_CONSTITUTION" \
  "$ARCH_DIRS_JSON" \
  "$ESCAPED_PERSONA" \
  "$ESCAPED_EPIC" \
  "$SPEC_SEMANTICS_ENABLED" "$ESCAPED_SS_DELTA_DIR" "$ESCAPED_SS_CANONICAL" "$HAS_DELTA_SPECS" \
  "$WORKSPACE_REPOS_JSON" \
  "$CONTEXT_SCOPE_REPOS" "$CONTEXT_DEP_REPOS" "$CONTEXT_TOTAL_REPOS" \
  "$CONTEXT_TRUNCATED" \
  "$CONTEXT_DROPPED_REPOS" \
  "$ESCAPED_MANIFEST_PATH" \
  "$MANIFEST_FRESH" \
  "$([ -n "$WARNING" ] && printf ',"warning":%s' "$(json_escape "$WARNING")")"
