---
description: "Push lite workflow changes with compact ceremony and full late-phase rigor."
skills:
  - name: "gbm-ci-cd"
    mode_policy: { full: "reference", lite: "reference", quickfix: "off" }
  - name: "gbm-git-workflow"
    mode_policy: { full: "reference", lite: "reference", quickfix: "off" }
  - name: "gbm-shipping-launch"
    mode_policy: { full: "reference", lite: "reference", quickfix: "off" }
  - name: "gbm-browser-testing"
    mode_policy: { full: "conditional", lite: "conditional", quickfix: "off" }
    activation: "strict-lite late-phase path with browser tests in scope"
  - name: "gbm-performance-optimization"
    mode_policy: { full: "conditional", lite: "conditional", quickfix: "off" }
    activation: "strict-lite late-phase path with performance requirements"
  - name: "gbm-visual-design-review"
    mode_policy: { full: "conditional", lite: "conditional", quickfix: "off" }
    activation: "strict-lite late-phase path with UI files in active scope"
scripts:
  sh: .gobuildme/scripts/bash/push.sh --lite {ARGS}
  ps: .gobuildme/scripts/powershell/push.ps1 -Lite {ARGS}
artifacts:
  - path: "(GitHub PR)"
    description: "Pull request for lite workflow changes"
---

## Output Style Requirements (MANDATORY)

- Quick preflight status (pass/fail for each check)
- PR creation confirmation with link
- No verbose explanations

You are pushing a lite workflow change. This uses the `--lite` flag to keep the workflow compact while still enforcing the same canonical late-phase truth as full mode.

## Step 0: Track Command Start

1. Track command start:
   - Run `.gobuildme/scripts/bash/get-telemetry-context.sh --track-start --command-name "gbm.lite.push" --quiet` from repo root.
   - **CRITICAL**: Capture the JSON output and extract the `command_id` field. Store this value - you MUST use it in the final step for track-complete.
   - Example: If output is `{"command_id": "abc-123", ...}`, store `command_id = "abc-123"`
   - Initialize error tracking: `script_errors = []`

## What --lite Does

| Check | Regular Push | --lite Push |
|-------|--------------|-------------|
| `ready-to-push.sh` | ✅ Runs | ✅ Enforced via strict-lite path |
| `ready-to-push-lite.sh` | ❌ Skipped | ✅ Runs as strict-lite dispatcher |
| `comprehensive-review.sh` | ✅ Runs | ✅ Runs |

**Strict-lite push requirements**:
- canonical preflight must pass
- comprehensive review must pass
- canonical verify / review / push artifacts must be fresh and coherent
- compact-but-canonical `scope.json`, `verification-matrix.json`, and `verification-matrix.lock.json` must exist when strict-lite delivery is claimed

**Checkpoint / resume continuity**:
- `/gbm.lite.push` is still a resumable late-phase command. If the session stops after preflight, review, push, or post-merge finalization, the next operator must be able to resume from the recorded checkpoint instead of guessing state from logs.
- Preserve `progress_storage` and `delivery_branch` continuity exactly as other late-phase commands do; do not describe lite push as "skipping" resume behavior.

**Quickfix remains the only intentionally lighter delivery path.** Lite no longer skips review, scope, or required governance checks.

## Prerequisites

- All tasks in `$FEATURE_DIR/tasks.md` must be `[x]` complete
- Working tree must be clean (all changes committed)
- `$FEATURE_DIR/mode.yaml` must have `mode: lite`

## Your Task

### Step 1: Resolve Feature Directory and Verify Prerequisites

First, resolve the feature directory from the current branch:
```bash
# Source common functions
source .gobuildme/scripts/bash/common.sh

# Get current branch and resolve feature directory
BRANCH=$(git branch --show-current 2>/dev/null || echo "")
FEATURE_DIR=$(get_feature_dir "$BRANCH")

if [[ -z "$FEATURE_DIR" ]] || [[ ! -d "$FEATURE_DIR" ]]; then
  echo "❌ Could not resolve feature directory from branch '$BRANCH'"
  echo "   Ensure you're on a feature branch with a spec directory."
  exit 1
fi
```

Then verify mode and prerequisites:
```bash
# Verify mode
MODE=$(.gobuildme/scripts/bash/get-feature-mode.sh)
if [[ "$MODE" != "lite" ]]; then
  echo "This feature uses $MODE workflow. Use /gbm.push instead."
  exit 1
fi

# Check tasks complete
if [[ -f "$FEATURE_DIR/tasks.md" ]]; then
  INCOMPLETE=$(grep -c '^\- \[ \]' "$FEATURE_DIR/tasks.md" || echo 0)
  if [[ "$INCOMPLETE" -gt 0 ]]; then
    echo "⚠️  $INCOMPLETE tasks incomplete. Complete tasks before pushing."
    exit 1
  fi
fi

# Check clean working tree
if [[ -n "$(git status --porcelain)" ]]; then
  echo "⚠️  Working tree not clean. Commit or stash changes first."
  exit 1
fi
```

### Step 2: Load Context via Skills Registry
   a. Read `$SKILLS_MANIFEST_PATH` (compact registry, <5KB)
   b. **REQUIRED** (load only if they exist):
      - `$CONSTITUTION_PATH` — governance rules
      - `$FEATURE_DIR/request.md` — original user request
      - `$FEATURE_DIR/plan.md` — implementation plan
   c. **ON-DEMAND**: Use `gobuildme harness search "<query>" --feature <name> --json` for additional context
   d. **RULE**: Load ONLY what the current task needs.

### Step 2.5: Resolve Persona (advisory)

1. Read `$FEATURE_DIR/persona.yaml` -> `feature_persona` (fallback: `driver`)
2. If not found: read `$GBM_ROOT/.gobuildme/config.yaml` -> `personas.default_persona` (repo-level first)
3. If not found: read `$WORKSPACE_ROOT/.gobuildme/config.yaml` -> `personas.default_persona` (workspace fallback)
4. If no persona resolved: proceed as generalist (no error)

**Persona priorities** (advisory -- shapes PR description, not blocking):
- Include persona-relevant review hints in PR description:
  - `backend_engineer`: "Review focus: API contracts, error handling, data access patterns"
  - `frontend_engineer`: "Review focus: component design, accessibility, state management"
  - `qa_engineer`: "Review focus: test coverage, edge cases, acceptance criteria"
  - `sre`: "Review focus: deployment safety, observability, rollback path"
  - `security_compliance`: "Review focus: auth flow, input validation, data exposure"
  - Other personas: general review focus based on persona's domain

### Step 3: Run Push Script

The script `{SCRIPT}` will:
1. Run strict-lite preflight (via `ready-to-push-lite.sh`, which dispatches to the full preflight path for lite features)
2. Run `comprehensive-review.sh`
3. Push branch to origin
4. Create PR with auto-generated body

### Step 3.5: Lite-Push Skill Activation

**Conditional skills for strict-lite late-phase path**:

- **`gbm-browser-testing`** (conditional: browser tests in scope): If the feature scope includes frontend files or `plan.md` declares browser/UI test suites, load `gbm-browser-testing` via `Skill` tool (name: `gbm-browser-testing`) or from `$SKILLS_DIR/gbm-browser-testing/SKILL.md` / `skills/gbm-browser-testing/SKILL.md`. Verify browser test evidence is present before push.
- **`gbm-performance-optimization`** (conditional: performance requirements): If `spec.md` or `plan.md` contains performance requirements with evidence needs, load `gbm-performance-optimization` via `Skill` tool (name: `gbm-performance-optimization`). Verify performance evidence is captured.
- **`gbm-visual-design-review`** (conditional: UI files in active scope): If the push scope includes UI files, load `gbm-visual-design-review` via `Skill` tool (name: `gbm-visual-design-review`). Check UI quality: hierarchy, typography, spacing, color coherence, AI-slop patterns.

**Reference skills**:

- **`gbm-git-workflow`**: Delivery discipline — branch hygiene, atomic commits, push safety.
- **`gbm-ci-cd`**: Quality gate pipeline guidance for CI troubleshooting.
- **`gbm-shipping-launch`** (post-merge guidance only): Pre-launch checklist, staged rollout, rollback plan. Advisory only until `/gbm.ship` exists.

### Step 4: Handle Preflight Results

**If preflight passes**:
- Continue to PR creation
- Include lite workflow note in PR body

**If preflight fails**:
- Show which check failed
- Suggest fix action
- Do NOT create PR

### Step 4a: Architecture Freshness Enforcement (Plan-Aware)

This gate fires at push time to ensure architecture docs were updated **only when the implementation introduced architectural changes**. It combines plan analysis with the `architecture_gate_mode` setting.

**Phase 1 — Read gate mode:**

```bash
ARCH_GATE=$(python3 -c "
import yaml
from pathlib import Path
try:
    config_path = None
    for d in [Path.cwd(), *Path.cwd().parents]:
        candidate = d / '.gobuildme' / 'config.yaml'
        if candidate.is_file():
            config_path = candidate
            break
    if config_path is None:
        print('warn')
    else:
        with open(config_path) as f:
            m = yaml.safe_load(f) or {}
        print(m.get('workflow_enforcement', {}).get('architecture_gate_mode', 'warn'))
except Exception:
    print('warn')
" 2>/dev/null || echo "warn")
```

**If `off`**: Skip this step entirely.

**Phase 2 — Scan plan for architectural signals:**

Read `$FEATURE_DIR/plan.md`. Check whether the listed files or described changes touch architectural concerns. Architectural signals include any of:

- API or endpoint changes (new routes, modified contracts, request/response shape)
- Data model or schema changes (new/modified entities, database migrations)
- Service or integration boundary changes (new dependencies, changed interfaces, third-party integrations)
- Infrastructure or configuration changes (environment variables, feature flags, auth, caching strategy)
- Cross-cutting patterns (logging, error handling, middleware, shared utilities used broadly)

**If NO architectural signals are found in the plan**: Skip the freshness check. Print:
```
ℹ️  Architecture freshness check skipped — no architectural signals in plan.md
```
Proceed to Step 6.

**If architectural signals ARE found**: Continue to Phase 3.

**Phase 3 — Run freshness check and apply gate:**

```bash
FRESHNESS=$(.gobuildme/scripts/bash/check-architecture-freshness.sh 2>/dev/null || echo "UNKNOWN:no-script")
STATUS="${FRESHNESS%%:*}"
```

| Result | `warn` | `block` |
|--------|--------|---------|
| `CURRENT:*` | ✅ proceed | ✅ proceed |
| `STALE:*` | ⚠️ warn in PR body, proceed | ❌ Block push — run `/gbm.architecture` first |
| `UNKNOWN:no_meta_file` | ⚠️ no baseline — consider `/gbm.architecture` after merge, proceed | ⚠️ no baseline — consider `/gbm.architecture` after merge, proceed |
| `UNKNOWN:*` | ⚠️ caution note, proceed | ⚠️ caution note, proceed |

**If `block` and `STALE:*`**:
- Print: `"❌ Architecture docs are stale and this change has architectural signals (gate mode: block). Run /gbm.architecture to update architecture documentation before pushing."`
- Do NOT create the PR.
- **STOP.**

**If `warn` and `STALE:*`**:
- Add a `## ⚠️ Architecture Notice` section to the PR body: `"Architecture docs may be stale. This change has architectural signals — consider running /gbm.architecture after merge."`

### Step 5: Create PR with Lite Context

PR body template for lite workflow:

```markdown
## Summary

> {First 3-4 lines of request.md}

## Lite Workflow

This PR was created using lite workflow (3-5 files, ≤500 LoC).
- Passed the same canonical preflight and comprehensive review gates required for strict delivery
- Passed: lint, type-check, required tests, and governance preflight

## Files Changed

- {file1}
- {file2}
- {file3}

## Checklist

- [x] Tests pass
- [x] Linter clean
- [x] Self-reviewed
```

### Step 6: Spec Semantics Push Gate

```bash
gobuildme harness spec-consistency <feature> --phase push
gobuildme harness spec-validate <feature> --phase push
```
- The `--phase push` flag applies `phase_overrides.push` when configured.
- In `block` mode: consistency failures or validation ERRORs block push.
- In `warn` mode: show warnings and continue.

### Step 7: Post-Merge Finalization (Spec Semantics)

Check whether delta specs exist for this feature:
- Resolve `$DELTA_DIR_NAME`: read `spec_semantics.delta_dir_name` from `$GBM_ROOT/.gobuildme/config.yaml` (default: `delta-specs`)
- Look for `$FEATURE_DIR/$DELTA_DIR_NAME/`
- **If delta specs exist** (files present in the delta directory):
  - `/gbm.lite.push` owns post-merge spec finalization for the same delivery. Do **not** rely on repo-local `.git/hooks` for this.
  - If you merge the PR during this `/gbm.lite.push` invocation or immediately afterward in the same session, treat that merge as part of `/gbm.lite.push`. After the merge lands and you are on the base branch, run:
    ```
    gobuildme harness spec-archive <feature>
    ```
    before declaring merged delivery complete.
  - If the merge will happen later or outside the current session, print an explicit follow-up telling the operator that merged delivery still requires:
    ```
    gobuildme harness spec-archive <feature>
    ```
    on the base branch after merge.
  - This merges delta specs into system specs, then copies the entire `$FEATURE_DIR/` (planning artifacts + delta specs) to `.gobuildme/specs/archive/<timestamp>-<feature>/` and removes `$FEATURE_DIR`. **⚠️ Do NOT manually move or delete the feature directory before running `spec-archive`** — let the command handle archive and cleanup atomically.
  - **Do not run spec-archive before merge** — it is guarded to only execute on base branches (default: main/master/develop, configurable via `spec_semantics.base_branches` in `config.yaml`).
  - Use `--dry-run` for a pre-merge preview of what would change.
- **If no delta specs exist**: No archive action needed. Delta specs are generated in Step 6a of `/gbm.lite.implement` — if none were created (e.g., purely internal change with no behavioral impact), no archive is required.

### Step 8: Display Completion Summary

```
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
✅ Lite Push Complete
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

Preflight checks:
  Lint:          ✅ Passed
  Type check:    ✅ Passed
  Tests:         ✅ Passed (related tests)

PR created: {PR_URL}

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
📋 Next Steps
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

1. Add reviewers to PR
2. Monitor CI checks
3. Merge when approved
{if delta specs exist in $FEATURE_DIR/$DELTA_DIR_NAME/: "4. After merge: run `gobuildme harness spec-archive <feature>`" else omit this line}

Lite workflow complete! 🎉
```

## Error Handling

- **Tasks incomplete**: "Complete all tasks before pushing. Run `/gbm.lite.implement` to continue."
- **Working tree dirty**: "Commit or stash changes first."
- **Preflight failed**: Show specific failure and suggest fix.
- **PR creation failed**: Show error and suggest manual `gh pr create`.

## Step 9: Track Command Complete

- If you merged the branch in the same session and delta specs existed, do not treat `/gbm.lite.push` as complete until the post-merge `spec-archive` step above has succeeded or you have clearly reported the blocking error.
- **CRITICAL**: Use the EXACT `command_id` value you captured in Step 0. Do NOT use a placeholder or fake UUID.
- Prepare results JSON: `{"feature_dir": "<feature_dir>", "pr_url": "<PR_URL>", "lint_passed": true, "type_check_passed": true, "tests_passed": true}`
- Run `.gobuildme/scripts/bash/post-command-hook.sh --command "gbm.lite.push" --status "success" --command-id "$command_id" --feature-dir "$FEATURE_DIR" --results "$results_json" --quiet`.
- If an error occurred during execution, use `--status "failure"` and add `--error "$error_msg"`.

## Escalation

If reviewers request significant changes that exceed lite scope:

```
⚠️  PR feedback suggests larger scope needed

Consider:
1. Address feedback in follow-up lite PRs
2. Convert to full workflow for thorough review

To convert:
  cp $FEATURE_DIR/request.md $FEATURE_DIR/request-backup.md
  /gbm.request "{original description}"
```
