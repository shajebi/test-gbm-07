#!/usr/bin/env bash
# Purpose : Confirm prerequisites for later SDD stages and expose feature paths.
# Why     : Prevents commands like `/implement` or `/review` from running before
#           required artifacts exist.
# How     : Leverages shared helpers to locate feature docs, validates required
#           files, and reports results in text or JSON.

# Consolidated prerequisite checking script
#
# This script provides unified prerequisite checking for Spec-Driven Development workflow.

set -e

# Parse command line arguments
JSON_MODE=false
REQUIRE_TASKS=false
INCLUDE_TASKS=false
PATHS_ONLY=false
SKIP_BRANCH_CHECK=false
REQUIRE_DESIGN_QUALITY=false
REQUIRE_PLAN_QUALITY=false
REQUIRE_RUNTIME_READY=false

for arg in "$@"; do
    case "$arg" in
        --json)
            JSON_MODE=true
            ;;
        --require-tasks)
            REQUIRE_TASKS=true
            ;;
        --include-tasks)
            INCLUDE_TASKS=true
            ;;
        --paths-only)
            PATHS_ONLY=true
            ;;
        --skip-branch-check)
            SKIP_BRANCH_CHECK=true
            ;;
        --require-design-quality)
            REQUIRE_DESIGN_QUALITY=true
            ;;
        --require-plan-quality)
            REQUIRE_PLAN_QUALITY=true
            ;;
        --require-runtime-ready)
            REQUIRE_RUNTIME_READY=true
            ;;
        --help|-h)
            cat << 'EOF'
Usage: check-prerequisites.sh [OPTIONS]

Consolidated prerequisite checking for Spec-Driven Development workflow.

OPTIONS:
  --json              Output in JSON format
  --require-tasks     Require tasks.md to exist (for implementation phase)
  --include-tasks     Include tasks.md in AVAILABLE_DOCS list
  --paths-only        Only output path variables (no prerequisite validation)
  --skip-branch-check Skip feature branch validation (for project-level operations)
  --require-design-quality
                     Require design-quality approval before continuing (full mode blocks)
  --require-plan-quality
                     Require plan-checker.json (passed/failed) and the no-code rule for plan.md
  --require-runtime-ready
                     Require observed implementation runtime preflight before continuing
  --help, -h          Show this help message

EXAMPLES:
  # Check task prerequisites (plan.md required)
  ./check-prerequisites.sh --json

  # Check implementation prerequisites (plan.md + tasks.md required)
  ./check-prerequisites.sh --json --require-tasks --include-tasks

  # Check implementation prerequisites plus runtime readiness
  ./check-prerequisites.sh --json --require-tasks --include-tasks --require-runtime-ready

  # Get feature paths only (no validation)
  ./check-prerequisites.sh --paths-only

EOF
            exit 0
            ;;
        *)
            echo "ERROR: Unknown option '$arg'. Use --help for usage information." >&2
            exit 1
            ;;
    esac
done

# Source common functions
SCRIPT_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

# Get feature paths and validate branch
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

# Only check feature branch if not explicitly skipped
if ! $SKIP_BRANCH_CHECK; then
    check_feature_branch "$CURRENT_BRANCH" "$HAS_GIT" || exit 1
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

# If paths-only mode, output paths and exit (support JSON + paths-only combined)
if $PATHS_ONLY; then
    if $JSON_MODE; then
        # Full JSON paths payload (no validation performed) - includes workspace-aware paths
        printf '{"REPO_ROOT":"%s","BRANCH":"%s","FEATURE_DIR":"%s","FEATURE_SPEC":"%s","IMPL_PLAN":"%s","TASKS":"%s","GBM_ROOT":"%s","WORKSPACE_ROOT":"%s","CONSTITUTION_PATH":"%s","ARCHITECTURE_DIRS":"%s","MODE":"%s","SKILLS_MANIFEST_PATH":"%s","MANIFEST_FRESH":"%s","SKILLS_DIR":"%s","workspace_repos":"%s","context_scope":{"repos":%s,"dependency_repos":%s,"total_repos":%d},"truncated":%s,"dropped_repos":%s}\n' \
            "$REPO_ROOT" "$CURRENT_BRANCH" "$FEATURE_DIR" "$FEATURE_SPEC" "$IMPL_PLAN" "$TASKS" "$GBM_ROOT" "$WORKSPACE_ROOT" "$CONSTITUTION_PATH" "$ARCHITECTURE_DIRS" "$MODE" "$MANIFEST_PATH" "$MANIFEST_FRESH" "$SKILLS_DIR" "$WORKSPACE_REPOS" "$CB_REPOS" "$CB_DEP_REPOS" "$CB_TOTAL" "$CB_TRUNCATED" "$CB_DROPPED"
    else
        echo "REPO_ROOT: $REPO_ROOT"
        echo "BRANCH: $CURRENT_BRANCH"
        echo "FEATURE_DIR: $FEATURE_DIR"
        echo "FEATURE_SPEC: $FEATURE_SPEC"
        echo "IMPL_PLAN: $IMPL_PLAN"
        echo "TASKS: $TASKS"
        echo "GBM_ROOT: $GBM_ROOT"
        echo "WORKSPACE_ROOT: $WORKSPACE_ROOT"
        echo "CONSTITUTION_PATH: $CONSTITUTION_PATH"
        echo "ARCHITECTURE_DIRS: $ARCHITECTURE_DIRS"
        echo "MODE: $MODE"
    fi
    exit 0
fi

# Validate required directories and files
if [[ ! -d "$FEATURE_DIR" ]]; then
    echo "ERROR: Feature directory not found: $FEATURE_DIR" >&2
    echo "Run /specify first to create the feature structure." >&2
    exit 1
fi

if [[ ! -f "$IMPL_PLAN" ]]; then
    echo "ERROR: plan.md not found in $FEATURE_DIR" >&2
    echo "Run /plan first to create the implementation plan." >&2
    exit 1
fi

# Optional design-quality gate (used by /gbm.tasks to enforce pre-plan design checks).
if $REQUIRE_DESIGN_QUALITY; then
    DESIGN_QUALITY_FILE="$FEATURE_DIR/validation/design-quality.json"
    if [[ ! -f "$DESIGN_QUALITY_FILE" ]]; then
        echo "ERROR: design-quality report not found: $DESIGN_QUALITY_FILE" >&2
        echo "Run: gobuildme harness design-quality \"$CURRENT_BRANCH\" --mode full --enforcement enforce --json" >&2
        exit 1
    fi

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
print(str(data.get("status", "")).strip().lower())
PYEOF
)
    else
        DESIGN_QUALITY_STATUS=$(grep -Eo '"status"[[:space:]]*:[[:space:]]*"[A-Za-z_]+"' "$DESIGN_QUALITY_FILE" 2>/dev/null | head -1 | sed -E 's/.*"([A-Za-z_]+)".*/\1/' | tr '[:upper:]' '[:lower:]')
    fi

    WORKFLOW_MODE_LOWER=$(echo "${WORKFLOW_MODE_RESOLVED:-full}" | tr '[:upper:]' '[:lower:]')
    if [[ "$DESIGN_QUALITY_STATUS" == "design_needs_revision" ]]; then
        if [[ "$WORKFLOW_MODE_LOWER" == "full" || "$WORKFLOW_MODE_LOWER" == "lite" ]]; then
            echo "ERROR: Design quality gate blocked for ${WORKFLOW_MODE_LOWER} mode (DESIGN_NEEDS_REVISION)." >&2
            echo "Resolve: $DESIGN_QUALITY_FILE" >&2
            echo "Re-run: gobuildme harness design-quality \"$CURRENT_BRANCH\" --mode ${WORKFLOW_MODE_LOWER} --enforcement enforce --json" >&2
            exit 1
        fi
    fi
fi

# Optional plan-quality gate: checker status + no-code rule (used by /gbm.tasks).
if $REQUIRE_PLAN_QUALITY && [[ -f "$IMPL_PLAN" ]]; then
    PLAN_QUALITY_GATE=$(read_workflow_enforcement_value "plan_quality_gate" "warn")
    if [[ "$PLAN_QUALITY_GATE" == "off" ]]; then
        : # gate disabled — skip all plan quality checks
    else
    WORKFLOW_MODE_PQ=$(echo "${WORKFLOW_MODE_RESOLVED:-full}" | tr '[:upper:]' '[:lower:]')

    PLAN_CHECKER_FILE="$FEATURE_DIR/validation/plan-checker.json"
    HAVE_PLAN_CHECKER=true
    if [[ ! -f "$PLAN_CHECKER_FILE" ]]; then
        HAVE_PLAN_CHECKER=false
        if [[ "$WORKFLOW_MODE_PQ" == "full" ]]; then
            echo "ERROR: plan-checker report not found: $PLAN_CHECKER_FILE" >&2
            echo "Run: /gbm.plan (complete gbm-plan-review checker loop) and retry /gbm.tasks" >&2
            exit 1
        elif [[ "$WORKFLOW_MODE_PQ" == "lite" ]]; then
            echo "ERROR: plan-checker report not found: $PLAN_CHECKER_FILE" >&2
            echo "Run: /gbm.lite.plan (complete strict-lite plan checker loop) and retry the next lite step" >&2
            exit 1
        else
            echo "WARNING: plan-checker report not found: $PLAN_CHECKER_FILE (non-blocking in ${WORKFLOW_MODE_PQ} mode)." >&2
            echo "Run: /gbm.plan to generate plan-checker status for stronger gate confidence." >&2
        fi
    fi

    VERIFY_SKILL_SCRIPT="$SCRIPT_DIR/verify-skill-receipts.sh"
    if [[ -x "$VERIFY_SKILL_SCRIPT" ]]; then
        if ! "$VERIFY_SKILL_SCRIPT" \
            --feature-dir "$FEATURE_DIR" \
            --command "gbm.plan" \
            --required-skill "gbm-design-quality" \
            --required-skill "gbm-plan-review" \
            --recommended-skill "memex" \
            --recommended-skill "gbm-research-codebase" \
            --recommended-skill "gbm-research" \
            --json >/dev/null 2>&1; then
            if [[ "$WORKFLOW_MODE_PQ" == "full" ]]; then
                echo "ERROR: plan skill receipt verification failed for full mode." >&2
                echo "Resolve: $FEATURE_DIR/validation/plan-skills.json" >&2
                echo "Re-run: /gbm.plan" >&2
                exit 1
            elif [[ "$WORKFLOW_MODE_PQ" == "lite" ]]; then
                echo "ERROR: plan skill receipt verification failed for strict-lite mode." >&2
                echo "Resolve: $FEATURE_DIR/validation/plan-skills.json" >&2
                echo "Re-run: /gbm.lite.plan" >&2
                exit 1
            else
                echo "WARNING: plan skill receipt verification failed (non-blocking in ${WORKFLOW_MODE_PQ} mode)." >&2
                echo "See: $FEATURE_DIR/validation/plan-skills.json" >&2
            fi
        fi
    fi

    PLAN_CHECKER_STATUS=""
    if $HAVE_PLAN_CHECKER; then
        PY_CMD=""
        if command -v python3 >/dev/null 2>&1; then
            PY_CMD="python3"
        elif command -v python >/dev/null 2>&1; then
            PY_CMD="python"
        fi

        if [[ -n "$PY_CMD" ]]; then
            PLAN_CHECKER_STATUS=$("$PY_CMD" - "$PLAN_CHECKER_FILE" <<'PYEOF' 2>/dev/null || true
import json
import sys
path = sys.argv[1]
try:
    data = json.load(open(path, "r", encoding="utf-8"))
except Exception:
    print("")
    raise SystemExit(0)
print(str(data.get("status", "")).strip().lower())
PYEOF
)
        else
            PLAN_CHECKER_STATUS=$(grep -Eo '"status"[[:space:]]*:[[:space:]]*"[A-Za-z_]+"' "$PLAN_CHECKER_FILE" 2>/dev/null | head -1 | sed -E 's/.*"([A-Za-z_]+)".*/\1/' | tr '[:upper:]' '[:lower:]')
        fi

        if [[ "$PLAN_CHECKER_STATUS" == "failed" ]]; then
            if [[ "$WORKFLOW_MODE_PQ" == "full" ]]; then
                echo "ERROR: Plan checker gate blocked for full mode (status=failed)." >&2
                echo "Resolve: $PLAN_CHECKER_FILE" >&2
                echo "Re-run: /gbm.plan" >&2
                exit 1
            elif [[ "$WORKFLOW_MODE_PQ" == "lite" ]]; then
                echo "ERROR: Plan checker gate blocked for strict-lite mode (status=failed)." >&2
                echo "Resolve: $PLAN_CHECKER_FILE" >&2
                echo "Re-run: /gbm.lite.plan" >&2
                exit 1
            fi
        elif [[ "$PLAN_CHECKER_STATUS" != "passed" ]]; then
            if [[ "$WORKFLOW_MODE_PQ" == "full" ]]; then
                echo "ERROR: Plan checker status is invalid ('$PLAN_CHECKER_STATUS'). Expected passed|failed." >&2
                echo "Resolve: $PLAN_CHECKER_FILE" >&2
                exit 1
            elif [[ "$WORKFLOW_MODE_PQ" == "lite" ]]; then
                echo "ERROR: Plan checker status is invalid ('$PLAN_CHECKER_STATUS'). Expected passed|failed." >&2
                echo "Resolve: $PLAN_CHECKER_FILE" >&2
                echo "Re-run: /gbm.lite.plan" >&2
                exit 1
            else
                echo "WARNING: Plan checker status is invalid ('$PLAN_CHECKER_STATUS'). Expected passed|failed." >&2
                echo "See: $PLAN_CHECKER_FILE" >&2
            fi
        fi
    fi

    # No-code rule: flag any fenced code block body > 8 lines (signature/schema threshold)
    _CODE_BLOCK_VIOLATION=0
    _IN_BLOCK=false
    _BLOCK_LINES=0
    while IFS= read -r _line; do
        if [[ "$_line" =~ ^\`\`\` ]]; then
            if $_IN_BLOCK; then
                _IN_BLOCK=false
                if [[ "$_BLOCK_LINES" -gt 8 ]]; then
                    _CODE_BLOCK_VIOLATION=1
                fi
                _BLOCK_LINES=0
            else
                _IN_BLOCK=true
                _BLOCK_LINES=0
            fi
        elif $_IN_BLOCK; then
            _BLOCK_LINES=$(( _BLOCK_LINES + 1 ))
        fi
    done < "$IMPL_PLAN"

    if [[ "$_CODE_BLOCK_VIOLATION" -eq 1 ]]; then
        _PQ_MSG2="plan.md contains a code block > 8 lines. Replace code bodies with signatures or pseudo-code."
        if [[ "$PLAN_QUALITY_GATE" == "block" ]]; then
            echo "ERROR: Plan quality gate blocked: $_PQ_MSG2" >&2
            exit 1
        else
            echo "WARNING: $_PQ_MSG2" >&2
        fi
    fi
    fi  # end: plan_quality_gate != off
fi

# Check for tasks.md if required
if $REQUIRE_TASKS && [[ ! -f "$TASKS" ]]; then
    echo "ERROR: tasks.md not found in $FEATURE_DIR" >&2
    echo "Run /tasks first to create the task list." >&2
    exit 1
fi

RUNTIME_PREFLIGHT_JSON="null"
if $REQUIRE_RUNTIME_READY; then
    RUNTIME_PREFLIGHT_SCRIPT="$SCRIPT_DIR/../runtime-preflight.py"
    if [[ ! -f "$RUNTIME_PREFLIGHT_SCRIPT" ]]; then
        echo "ERROR: runtime-preflight helper not found: $RUNTIME_PREFLIGHT_SCRIPT" >&2
        exit 1
    fi

    set +e
    RUNTIME_PREFLIGHT_JSON=$(invoke_gobuildme_python "$RUNTIME_PREFLIGHT_SCRIPT" --feature-dir "$FEATURE_DIR" --write-artifact --json 2>/dev/null)
    RUNTIME_PREFLIGHT_EXIT=$?
    set -e

    if [[ -z "$RUNTIME_PREFLIGHT_JSON" ]]; then
        echo "ERROR: runtime preflight did not produce output" >&2
        echo "Resolve: $FEATURE_DIR/validation/runtime-preflight.json" >&2
        exit 1
    fi

    if [[ "$RUNTIME_PREFLIGHT_EXIT" -ne 0 ]]; then
        echo "ERROR: implementation runtime preflight found checked missing resources." >&2
        echo "Resolve: $FEATURE_DIR/validation/runtime-preflight.json" >&2
        if command -v python3 >/dev/null 2>&1; then
            printf '%s' "$RUNTIME_PREFLIGHT_JSON" | python3 - <<'PYEOF' >&2 || true
import json
import sys
try:
    data = json.load(sys.stdin)
except Exception:
    raise SystemExit(0)
for blocker in data.get("blockers", []):
    message = str(blocker.get("message", "")).strip()
    if message:
        print(f"- {message}")
PYEOF
        fi
        exit 1
    fi
fi

# Build list of available documents
docs=()

# Always check these optional docs
[[ -f "$RESEARCH" ]] && docs+=("research.md")
[[ -f "$DATA_MODEL" ]] && docs+=("data-model.md")

# Check contracts directory (only if it exists and has files)
if [[ -d "$CONTRACTS_DIR" ]] && [[ -n "$(ls -A "$CONTRACTS_DIR" 2>/dev/null)" ]]; then
    docs+=("contracts/")
fi

[[ -f "$QUICKSTART" ]] && docs+=("quickstart.md")

# Include tasks.md if requested and it exists
if $INCLUDE_TASKS && [[ -f "$TASKS" ]]; then
    docs+=("tasks.md")
fi

# Output results
if $JSON_MODE; then
    # Build JSON array of documents
    if [[ ${#docs[@]} -eq 0 ]]; then
        json_docs="[]"
    else
        json_docs=$(printf '"%s",' "${docs[@]}")
        json_docs="[${json_docs%,}]"
    fi
    
    printf '{"FEATURE_DIR":"%s","AVAILABLE_DOCS":%s,"GBM_ROOT":"%s","WORKSPACE_ROOT":"%s","CONSTITUTION_PATH":"%s","ARCHITECTURE_DIRS":"%s","MODE":"%s","BRANCH":"%s","SKILLS_MANIFEST_PATH":"%s","MANIFEST_FRESH":"%s","SKILLS_DIR":"%s","workspace_repos":"%s","context_scope":{"repos":%s,"dependency_repos":%s,"total_repos":%d},"truncated":%s,"dropped_repos":%s,"runtime_preflight":%s}\n' \
        "$FEATURE_DIR" "$json_docs" "$GBM_ROOT" "$WORKSPACE_ROOT" "$CONSTITUTION_PATH" "$ARCHITECTURE_DIRS" "$MODE" "$CURRENT_BRANCH" "$MANIFEST_PATH" "$MANIFEST_FRESH" "$SKILLS_DIR" "$WORKSPACE_REPOS" "$CB_REPOS" "$CB_DEP_REPOS" "$CB_TOTAL" "$CB_TRUNCATED" "$CB_DROPPED" "$RUNTIME_PREFLIGHT_JSON"
else
    # Text output
    echo "FEATURE_DIR:$FEATURE_DIR"
    echo "AVAILABLE_DOCS:"
    
    # Show status of each potential document
    check_file "$RESEARCH" "research.md"
    check_file "$DATA_MODEL" "data-model.md"
    check_dir "$CONTRACTS_DIR" "contracts/"
    check_file "$QUICKSTART" "quickstart.md"
    
    if $INCLUDE_TASKS; then
        check_file "$TASKS" "tasks.md"
    fi
    if $REQUIRE_RUNTIME_READY; then
        echo "RUNTIME_PREFLIGHT:$FEATURE_DIR/validation/runtime-preflight.json"
    fi
fi

# Record metadata for plan.md (if it exists)
# This happens after AI agent has written to plan.md from /plan command
if command -v python3 >/dev/null 2>&1; then
  METADATA_SCRIPT="$SCRIPT_DIR/../record-metadata.py"
  if [[ -f "$METADATA_SCRIPT" ]] && [[ -f "$IMPL_PLAN" ]]; then
    python3 "$METADATA_SCRIPT" \
      --feature-name "$CURRENT_BRANCH" \
      --command "plan" \
      --artifact-path "$IMPL_PLAN" \
      --repo-root "$REPO_ROOT" \
      >/dev/null 2>&1 || true
  fi
fi
