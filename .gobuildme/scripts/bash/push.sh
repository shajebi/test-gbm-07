#!/usr/bin/env bash
# Purpose : Automate the `/push` command by enforcing preflight checks and
#           opening GitHub pull requests.
# Why     : Ensures branches are clean, gated, and properly documented before
#           they leave the feature workflow.
# How     : Parses CLI options, runs review gates, pushes to origin, prepares a
#           contextual PR body, and invokes `gh pr create` with metadata.
set -euo pipefail

SCRIPT_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

BASE_BRANCH="main"
DRAFT="false"
LABELS=""
REVIEWERS=""
TEAM_REVIEWERS=""
TITLE=""
BODY_FILE=""
VERIFY="true"
LITE="false"
PREVIEW="false"

for arg in "$@"; do
  case "$arg" in
    --base*) BASE_BRANCH="${arg#*=}" ;;
    --draft) DRAFT="true" ;;
    --labels*) LABELS="${arg#*=}" ;;
    --reviewers*) REVIEWERS="${arg#*=}" ;;
    --team-reviewers*) TEAM_REVIEWERS="${arg#*=}" ;;
    --title*) TITLE="${arg#*=}" ;;
    --body-file*) BODY_FILE="${arg#*=}" ;;
    --no-verify) VERIFY="false" ;;
    --lite) LITE="true" ;;
    --preview|--no-commit) PREVIEW="true" ;;
  esac
done

REPO_ROOT=$(get_repo_root)
cd "$REPO_ROOT"

# Preconditions
if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  echo "Error: Not inside a git repository." >&2
  exit 1
fi

BRANCH=$(get_current_branch)
if ! check_feature_branch "$BRANCH" "true"; then
  exit 1
fi

eval "$(get_feature_paths)"
WORKFLOW_MODE="full"
if [[ -n "${FEATURE_DIR:-}" ]] && [[ -x .gobuildme/scripts/bash/get-feature-mode.sh ]]; then
  DETECTED_MODE=$(.gobuildme/scripts/bash/get-feature-mode.sh --feature-dir "$FEATURE_DIR" 2>/dev/null || echo "full")
  case "$DETECTED_MODE" in
    full|lite|quickfix) WORKFLOW_MODE="$DETECTED_MODE" ;;
  esac
fi

read_progress_storage_mode() {
  local manifest_file=".gobuildme/manifest.json"
  if [[ ! -f "$manifest_file" ]]; then
    echo "ref"
    return 0
  fi
  python3 -c '
import json,sys
from pathlib import Path
try:
    data=json.load(open(sys.argv[1],"r",encoding="utf-8"))
    try:
        from gobuildme_cli.core.project_config import manifest_with_project_config
        data=manifest_with_project_config(Path(sys.argv[1]).parent.parent, data)
    except Exception:
        pass
    harness=data.get("harness",{}) if isinstance(data,dict) else {}
    value=str(harness.get("progress_storage","ref")).strip().lower()
    print(value if value in {"ref","delivery_branch"} else "ref")
except Exception:
    print("ref")
' "$manifest_file" 2>/dev/null || echo "ref"
}

if [[ "$PREVIEW" == "true" ]]; then
  echo "▶ Push preview mode — gates will run but no commit or push will occur."
fi

if [[ -n "$(git status --porcelain)" ]]; then
  echo "Error: Working tree is not clean. Commit or stash changes before pushing." >&2
  exit 1
fi

if ! git remote get-url origin >/dev/null 2>&1; then
  echo "Error: Remote 'origin' not configured." >&2
  exit 1
fi

if ! command -v gh >/dev/null 2>&1; then
  echo "Error: GitHub CLI 'gh' is required. Install: https://cli.github.com/" >&2
  exit 1
fi

if ! gh auth status >/dev/null 2>&1; then
  echo "Error: 'gh' is not authenticated. Run: gh auth login" >&2
  exit 1
fi

# Preflight checks invoke readiness scripts unless explicitly disabled.
if [[ "$VERIFY" == "true" ]]; then
  if [[ "$LITE" == "true" ]]; then
    if [[ "$WORKFLOW_MODE" == "quickfix" ]]; then
      if [[ -x .gobuildme/scripts/bash/ready-to-push-lite.sh ]]; then
        echo "Running quickfix preflight: .gobuildme/scripts/bash/ready-to-push-lite.sh"
        .gobuildme/scripts/bash/ready-to-push-lite.sh || {
          echo "Error: Quickfix preflight checks failed. Fix issues or pass --no-verify to override." >&2
          exit 1
        }
      elif [[ -x .gobuildme/scripts/bash/ready-to-push.sh ]]; then
        echo "Warning: ready-to-push-lite.sh not found; falling back to full preflight." >&2
        .gobuildme/scripts/bash/ready-to-push.sh || {
          echo "Error: Preflight checks failed. Fix issues or pass --no-verify to override." >&2
          exit 1
        }
      else
        echo "Warning: No preflight script found; skipping preflight." >&2
      fi
      echo "ℹ️  Quickfix mode: comprehensive review remains optional"
    else
      if [[ -x .gobuildme/scripts/bash/ready-to-push-lite.sh ]]; then
        echo "Running lite preflight: .gobuildme/scripts/bash/ready-to-push-lite.sh"
        .gobuildme/scripts/bash/ready-to-push-lite.sh || {
          echo "Error: Lite preflight checks failed. Fix issues or pass --no-verify to override." >&2
          exit 1
        }
      elif [[ -x .gobuildme/scripts/bash/ready-to-push.sh ]]; then
        echo "Warning: ready-to-push-lite.sh not found; falling back to full preflight." >&2
        .gobuildme/scripts/bash/ready-to-push.sh || {
          echo "Error: Preflight checks failed. Fix issues or pass --no-verify to override." >&2
          exit 1
        }
      else
        echo "Warning: No preflight script found; skipping preflight." >&2
      fi

      if [[ -x .gobuildme/scripts/bash/comprehensive-review.sh ]]; then
        echo "Running review gate: .gobuildme/scripts/bash/comprehensive-review.sh"
        .gobuildme/scripts/bash/comprehensive-review.sh >/dev/null || {
          echo "Error: Review gate failed. Resolve blocking issues reported by /review before pushing." >&2
          exit 1
        }
      else
        echo "Warning: .gobuildme/scripts/bash/comprehensive-review.sh not found; skipping review gate." >&2
      fi
    fi
  else
    # Full mode: run full preflight + comprehensive review
    if [[ -x .gobuildme/scripts/bash/ready-to-push.sh ]]; then
      echo "Running preflight: .gobuildme/scripts/bash/ready-to-push.sh"
      .gobuildme/scripts/bash/ready-to-push.sh || {
        echo "Error: Preflight checks failed. Fix issues or pass --no-verify to override." >&2
        exit 1
      }
    else
      echo "Warning: .gobuildme/scripts/bash/ready-to-push.sh not found; skipping preflight." >&2
    fi

    # Enforce review gating if available
    if [[ -x .gobuildme/scripts/bash/comprehensive-review.sh ]]; then
      echo "Running review gate: .gobuildme/scripts/bash/comprehensive-review.sh"
      .gobuildme/scripts/bash/comprehensive-review.sh >/dev/null || {
        echo "Error: Review gate failed. Resolve blocking issues reported by /review before pushing." >&2
        exit 1
      }
    else
      echo "Warning: .gobuildme/scripts/bash/comprehensive-review.sh not found; skipping review gate." >&2
    fi
  fi
fi

# Preview mode: print summary and exit without committing or pushing.
# IMPORTANT: must check BEFORE harness finalize-delivery (which creates commits).
if [[ "$PREVIEW" == "true" ]]; then
  echo ""
  echo "════════════════════════════════════════════════════════"
  echo "  Push Preview — All Gates Passed"
  echo "════════════════════════════════════════════════════════"
  echo "  Branch       : $BRANCH"
  echo "  Base         : $BASE_BRANCH"
  echo "  Workflow     : $WORKFLOW_MODE"
  echo "  Preflight    : $( [[ "$VERIFY" == "true" ]] && echo "ran" || echo "skipped (--no-verify)" )"
  echo ""
  echo "  Pending commits that would be pushed:"
  if git rev-parse --abbrev-ref --symbolic-full-name "@{u}" >/dev/null 2>&1; then
    git log "@{u}..HEAD" --oneline --no-color || true
  else
    echo "  (no upstream tracking branch — branch would be pushed for the first time)"
  fi
  echo ""
  echo "  Files changed vs base:"
  git diff --stat "$(git merge-base HEAD "origin/${BASE_BRANCH}" 2>/dev/null || echo "HEAD~1")" 2>/dev/null | tail -5 || true
  echo ""
  echo "  No commit or push performed. Remove --preview to proceed."
  echo "════════════════════════════════════════════════════════"
  exit 0
fi

# Ensure harness finalization commit exists for full mode before push.
if [[ "$WORKFLOW_MODE" == "full" ]]; then
  echo "Validating harness finalization state..."
  if command -v gobuildme >/dev/null 2>&1; then
    gobuildme harness finalize-delivery "$BRANCH" --auto-commit --json >/dev/null || {
      echo "Error: Could not finalize harness delivery state for '$BRANCH'." >&2
      exit 1
    }
  elif [[ -x .gobuildme/scripts/bash/gbm-harness.sh ]]; then
    .gobuildme/scripts/bash/gbm-harness.sh finalize-delivery "$BRANCH" --auto-commit --json >/dev/null || {
      echo "Error: Could not finalize harness delivery state for '$BRANCH'." >&2
      exit 1
    }
  else
    echo "Warning: Harness CLI unavailable; cannot auto-finalize harness state." >&2
  fi
fi

# Ensure upstream tracking branch exists before pushing.
if ! git rev-parse --abbrev-ref --symbolic-full-name "@{u}" >/dev/null 2>&1; then
  echo "Pushing branch '$BRANCH' to origin..."
  git push -u origin "$BRANCH"
else
  echo "Pushing latest commits for '$BRANCH'..."
  git push
fi

# Default retention policy: delete progress refs on push when using ref storage.
if [[ "$WORKFLOW_MODE" == "full" ]] && [[ "$(read_progress_storage_mode)" == "ref" ]]; then
  if command -v gobuildme >/dev/null 2>&1; then
    gobuildme harness progress-prune "$BRANCH" --delete --json >/dev/null || \
      echo "Warning: Failed to prune progress ref for '$BRANCH' after push." >&2
  elif [[ -x .gobuildme/scripts/bash/gbm-harness.sh ]]; then
    .gobuildme/scripts/bash/gbm-harness.sh progress prune "$BRANCH" --delete --json >/dev/null || \
      echo "Warning: Failed to prune progress ref for '$BRANCH' after push." >&2
  fi
fi

# Refresh manifest/skills index post-push (non-blocking).
if command -v gobuildme >/dev/null 2>&1; then
  gobuildme harness refresh-manifest --json >/dev/null || \
    echo "Warning: Failed to refresh harness manifest post-push." >&2
elif [[ -x .gobuildme/scripts/bash/gbm-harness.sh ]]; then
  .gobuildme/scripts/bash/gbm-harness.sh refresh-manifest --json >/dev/null || \
    echo "Warning: Failed to refresh harness manifest post-push." >&2
fi

# Build PR body if not provided
TMP_BODY=""
if [[ -z "$BODY_FILE" ]]; then
  TMP_BODY=$(mktemp)
  {
    echo "## Summary"
    if [[ -f "$REQUEST_FILE" ]]; then
      sed -n '1,40p' "$REQUEST_FILE" | sed 's/^/> /'
    elif [[ -f "$FEATURE_SPEC" ]]; then
      sed -n '1,40p' "$FEATURE_SPEC" | sed 's/^/> /'
    else
      echo "> No request/spec found; summarize the change here."
    fi
    echo
    echo "## Plan Highlights"
    if [[ -f "$IMPL_PLAN" ]]; then
      awk '/^## Technical Context/{flag=1;print;next}/^## /{if(flag){exit}}flag' "$IMPL_PLAN" || true
    else
      echo "- See linked plan."
    fi
    echo
    echo "## Files"
    echo "- request: ${REQUEST_FILE:-"(none)"}"
    echo "- spec: ${FEATURE_SPEC:-"(none)"}"
    echo "- plan: ${IMPL_PLAN:-"(none)"}"
    echo
    echo "## Checks"
    echo "- Preflight: $( [[ "$VERIFY" == "true" ]] && echo "passed" || echo "skipped" )"
  } > "$TMP_BODY"
  BODY_FILE="$TMP_BODY"
fi

# Title defaults to "branch → base" when not supplied.
if [[ -z "$TITLE" ]]; then
  TITLE="$BRANCH → $BASE_BRANCH"
fi

set +e
ARGS=(pr create --base "$BASE_BRANCH" --head "$BRANCH" --title "$TITLE")
[[ -n "$BODY_FILE" ]] && ARGS+=(--body-file "$BODY_FILE")
[[ "$DRAFT" == "true" ]] && ARGS+=(--draft)

IFS=',' read -r -a arr <<< "${LABELS,,}"
for l in "${arr[@]}"; do [[ -n "$l" ]] && ARGS+=(--label "$l"); done

IFS=',' read -r -a rarr <<< "$REVIEWERS"
for r in "${rarr[@]}"; do [[ -n "$r" ]] && ARGS+=(--reviewer "$r"); done

IFS=',' read -r -a tarr <<< "$TEAM_REVIEWERS"
for t in "${tarr[@]}"; do [[ -n "$t" ]] && ARGS+=(--team-reviewer "$t"); done

echo "Creating PR: ${ARGS[*]}"
PR_CREATE_OUTPUT="$(gh "${ARGS[@]}" 2>&1)"
PR_CREATE_STATUS=$?
printf '%s\n' "$PR_CREATE_OUTPUT"
if [[ "$PR_CREATE_STATUS" -eq 0 ]]; then
  PR_URL="$(printf '%s\n' "$PR_CREATE_OUTPUT" | grep -Eo 'https://[^[:space:]]+/pull/[0-9]+' | tail -1 || true)"
  POST_PUSH_CI_STATUS="not_applicable"
  POST_PUSH_PR_REVIEW_STATUS="not_applicable"
  POST_PUSH_SECURITY_REVIEW_STATUS="not_applicable"
  POST_PUSH_COMPREHENSIVE_REVIEW_STATUS="not_applicable"

  if [[ -n "$PR_URL" ]]; then
    CHECKS_JSON="$(mktemp "${TMPDIR:-/tmp}/gbm-pr-checks.XXXXXX")"
    if gh pr checks "$PR_URL" --json name,state,conclusion,detailsUrl >"$CHECKS_JSON" 2>/dev/null; then
      POST_PUSH_CI_STATUS="$(python3 - "$CHECKS_JSON" <<'PY' 2>/dev/null || echo "external_blocker"
import json, sys
try:
    checks = json.load(open(sys.argv[1], "r", encoding="utf-8"))
except Exception:
    print("external_blocker")
    raise SystemExit(0)
if not checks:
    print("not_applicable")
elif any(str(item.get("conclusion") or item.get("state") or "").lower() in {"failure", "failed", "cancelled", "timed_out", "action_required"} for item in checks):
    print("failed")
elif all(str(item.get("conclusion") or item.get("state") or "").lower() in {"success", "passed", "neutral", "skipped"} for item in checks):
    print("passed")
else:
    print("external_blocker")
PY
)"
    else
      POST_PUSH_CI_STATUS="external_blocker"
    fi
    rm -f "$CHECKS_JSON"

    PR_VIEW_JSON="$(mktemp "${TMPDIR:-/tmp}/gbm-pr-view.XXXXXX")"
    if gh pr view "$PR_URL" --json reviewDecision >"$PR_VIEW_JSON" 2>/dev/null; then
      REVIEW_DECISION="$(python3 - "$PR_VIEW_JSON" <<'PY' 2>/dev/null || echo ""
import json, sys
try:
    print(str(json.load(open(sys.argv[1], "r", encoding="utf-8")).get("reviewDecision") or "").upper())
except Exception:
    print("")
PY
)"
      case "$REVIEW_DECISION" in
        APPROVED|"") POST_PUSH_PR_REVIEW_STATUS="passed" ;;
        CHANGES_REQUESTED) POST_PUSH_PR_REVIEW_STATUS="failed" ;;
        *) POST_PUSH_PR_REVIEW_STATUS="external_blocker" ;;
      esac
    else
      POST_PUSH_PR_REVIEW_STATUS="external_blocker"
    fi
    rm -f "$PR_VIEW_JSON"
  fi

  if [[ -n "${FEATURE_DIR:-}" ]]; then
    if command -v gobuildme >/dev/null 2>&1; then
      gobuildme push run --feature-dir "$FEATURE_DIR" --pr-url "$PR_URL" \
        --post-push-ci-status "$POST_PUSH_CI_STATUS" \
        --post-push-pr-review-status "$POST_PUSH_PR_REVIEW_STATUS" \
        --post-push-security-review-status "$POST_PUSH_SECURITY_REVIEW_STATUS" \
        --post-push-comprehensive-review-status "$POST_PUSH_COMPREHENSIVE_REVIEW_STATUS" \
        --json >/dev/null || echo "Warning: Failed to refresh push-checker post-push status." >&2
    elif [[ -x .gobuildme/scripts/bash/gbm-cli.sh ]]; then
      .gobuildme/scripts/bash/gbm-cli.sh push run --feature-dir "$FEATURE_DIR" --pr-url "$PR_URL" \
        --post-push-ci-status "$POST_PUSH_CI_STATUS" \
        --post-push-pr-review-status "$POST_PUSH_PR_REVIEW_STATUS" \
        --post-push-security-review-status "$POST_PUSH_SECURITY_REVIEW_STATUS" \
        --post-push-comprehensive-review-status "$POST_PUSH_COMPREHENSIVE_REVIEW_STATUS" \
        --json >/dev/null || echo "Warning: Failed to refresh push-checker post-push status." >&2
    fi
  fi

  if [[ "$POST_PUSH_CI_STATUS" == "failed" ]]; then
    echo "Error: Post-push CI checks are failing for $PR_URL. Inspect logs, fix, verify/review, push again." >&2
    exit 1
  fi
  if [[ "$POST_PUSH_PR_REVIEW_STATUS" == "failed" ]]; then
    echo "Error: Post-push PR review is blocking for $PR_URL. Address requested changes, verify/review, push again." >&2
    exit 1
  fi

  echo "\nNext Steps:"
  echo "- Post-push CI status: $POST_PUSH_CI_STATUS"
  echo "- Post-push PR review status: $POST_PUSH_PR_REVIEW_STATUS"
  echo "- Optionally run /gbm.preflight for an automated summary."
  exit 0
else
  echo "Error: Failed to create PR." >&2
  exit 1
fi
