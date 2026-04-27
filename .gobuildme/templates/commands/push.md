---
description: "Push the reviewed feature branch and open a PR to the base branch. Updates tasks.md to mark Release phase tasks (P1-P3) as complete."
artifacts:
  - path: "(GitHub PR)"
    description: "Pull request created with implementation summary and tracking information"
  - path: "$FEATURE_DIR/validation/push-skill-selection.json"
    description: "Deterministic push-stage skill selection artifact for the current feature state"
  - path: "$FEATURE_DIR/validation/push-checker.json"
    description: "Machine-readable push completion contract: ready-to-push result, policy/spec gates, origin/clean-tree status, and PR URL"
  - path: "$FEATURE_DIR/tasks.md"
    description: "Updated task breakdown with Release phase tasks (P1-P3) marked complete"
reads:
  - request.md
  - slice-registry.yaml  # For multi-slice epics
updates:
  - slice-registry.yaml  # Marks current slice complete
skills:
  - name: "gbm-ci-cd"
    mode_policy: { full: "reference", lite: "reference", quickfix: "off" }
  - name: "gbm-git-workflow"
    mode_policy: { full: "reference", lite: "reference", quickfix: "off" }
  - name: "gbm-shipping-launch"
    mode_policy: { full: "reference", lite: "reference", quickfix: "off" }
  - name: "gbm-comprehensive-review"
    mode_policy: { full: "reference", lite: "reference", quickfix: "off" }
  - name: "gbm-security-review"
    mode_policy: { full: "reference", lite: "reference", quickfix: "off" }
scripts:
  sh: scripts/bash/push.sh {ARGS}
  ps: scripts/powershell/push.ps1 {ARGS}
---

<!-- Workspace overlay: If MODE from preflight context is workspace or monorepo,
     and templates/workspace-partials/push.md exists, include its content. -->
## Output Style Requirements (MANDATORY)

**PR Description Output**:
- Summary: 3-5 bullets of key changes
- Files changed as collapsible section or table
- Test coverage: single line with percentage
- Deployment notes: numbered steps only
- No restating spec or plan content - link to them

**Pre-push Validation Output**:
- Gate results as table: check | status | details
- Only show failed/warning items in detail
- Pass items as single summary line
For complete style guidance, see `$GBM_ROOT/.gobuildme/templates/_concise-style.md`
---
<!-- DEEP APPENDIX START -->
## Context Load Summary (print at command start)

```json
{
  "command": "/gbm.push",
  "strategy": "full_load",
  "loaded": {
    "artifacts": [
      "constitution",
      "request.md",
      "spec.md",
      "plan.md",
      "tasks.md",
      "tests-checker.json",
      "policy-validation.json",
      "locked-decisions-validation.json",
      "review-checker.json",
      "verification-matrix.json",
      "architecture (if available)"
    ]
  },
  "omitted": ["patterns", "assumptions (already consumed upstream)"]
}
```
<!-- DEEP APPENDIX END -->
---
## Helper Surfaces

- `gobuildme push run --feature-dir "$FEATURE_DIR" --json` is the canonical producer for `validation/push-checker.json`.
- `gobuildme checkers sync --feature-dir "$FEATURE_DIR" --json` is the canonical late-phase provenance refresh surface.
- `gobuildme harness schema push-checker --json` is the exact field contract for push-owned payloads.
- `gobuildme harness final-status --feature-dir "$FEATURE_DIR" --json` is the canonical single-surface late-phase status verdict.
- For repo-local execution, prefer:
  - Bash: `.gobuildme/scripts/bash/gbm-cli.sh push run --feature-dir "$FEATURE_DIR" --json`
  - Bash: `.gobuildme/scripts/bash/gbm-cli.sh checkers sync --feature-dir "$FEATURE_DIR" --json`
  - Bash: `.gobuildme/scripts/bash/gbm-harness.sh final-status --feature-dir "$FEATURE_DIR" --json`
  - PowerShell: `.gobuildme/scripts/powershell/gbm-cli.ps1 push run --feature-dir "$FEATURE_DIR" --json`
  - PowerShell: `.gobuildme/scripts/powershell/gbm-cli.ps1 checkers sync --feature-dir "$FEATURE_DIR" --json`
  - PowerShell: `.gobuildme/scripts/powershell/gbm-harness.ps1 final-status --feature-dir "$FEATURE_DIR" --json`
## Post-Push CI and PR Review Closure (MANDATORY)

After a PR URL exists, read `post_push_ci_mode` default `warn` and `post_push_pr_review_mode` default `warn`; `off` skips, `warn` checks/fixes and records external blockers, `block` prevents success while reachable CI or blocking review is red. Use provider tools such as `gh pr checks <pr-url> --watch --fail-fast`, `gh pr checks <pr-url> --json name,state,conclusion,detailsUrl`, and `gh run view --log-failed`; on failure inspect logs, fix root cause, run local evidence, rerun `/gbm.verify` and `/gbm.review`, push, and re-check. Run `gbm-comprehensive-review` and `gbm-security-review` on pushed diff/PR context when available; fix CRITICAL, HIGH, and security findings or record evidence-backed external/false-positive disposition. Do not report terminal success while accessible CI is red, required PR review is blocking, or remaining work is only "monitor CI later" without a concrete external blocker.
## Workspace-Aware Path Resolution (from script output)

The script `{SCRIPT}` outputs workspace-aware paths. Parse these from the JSON output:
- `WORKSPACE_ROOT` - Workspace/monorepo root (for constitution, personas)
- `GBM_ROOT` - Nearest `.gobuildme/` (for feature artifacts, specs, local scripts)
- `CONSTITUTION_PATH` - Path to constitution.md
- `ARCHITECTURE_DIRS` - Colon-separated list of architecture directories (module → root order)
- `FEATURE_DIR` - **Absolute path** to feature directory (do NOT prepend REPO_ROOT)

Use these resolved paths for all file access in monorepo/workspace environments.
---
## Step 0: Orientation (MANDATORY — DO THIS FIRST)

Before ANY work, establish context by running these commands:
<!-- DEEP APPENDIX START -->
```bash
# 1. Resolve repo root (works from any subdirectory)
# Source common.sh for workspace-aware root resolution
# NOTE: First try relative path (if in repo), then from GBM_ROOT if set
source ".gobuildme/scripts/bash/common.sh" 2>/dev/null || \
source "$GBM_ROOT/.gobuildme/scripts/bash/common.sh" 2>/dev/null || true

# Check deployment mode
DEPLOYMENT_MODE=$(get_mode 2>/dev/null || echo "single")
IS_AT_WORKSPACE_ROOT=$(is_at_workspace_root 2>/dev/null && echo "true" || echo "false")

# GUARD RAIL: Cross-repo epics require push from within each repo
if [ "$IS_AT_WORKSPACE_ROOT" = "true" ]; then
  echo "⚠️  At workspace root - checking for cross-repo epic context..."
  # Will validate below after loading slice registry
fi

# Try git first, fallback to searching for .gobuildme/manifest.json
REPO_ROOT=$(git rev-parse --show-toplevel 2>/dev/null)
if [ -z "$REPO_ROOT" ]; then
  # Non-git project: search upward for .gobuildme/manifest.json
  dir="$PWD"
  while [ "$dir" != "/" ]; do
    if [ -f "$dir/.gobuildme/manifest.json" ]; then
      REPO_ROOT="$dir"
      break
    fi
    dir=$(dirname "$dir")
  done
fi
[ -z "$REPO_ROOT" ] && REPO_ROOT="$PWD"
cd "$REPO_ROOT"

# 2. Verify GoBuildMe project structure
if [ -d "$REPO_ROOT/.gobuildme/specs/" ]; then
    ls -la "$REPO_ROOT/.gobuildme/specs/"
else
    echo "No specs directory yet (run /gbm.request first)"
fi

# 3. Read progress notes (CRITICAL) — tolerant of missing file
# NOTE: FEATURE_DIR is an absolute path (from script output), do not prepend REPO_ROOT
cat "$FEATURE_DIR/verification/gbm-progress.txt" 2>/dev/null || echo "No progress file yet"

# 4. Review git history
if git rev-parse --git-dir >/dev/null 2>&1; then
    git log --oneline -15
else
    echo "Not a git repository - skipping git history"
fi

# 5. Load task status
# NOTE: FEATURE_DIR is an absolute path (from script output), do not prepend REPO_ROOT
cat "$FEATURE_DIR/tasks.md" 2>/dev/null | head -100

# 6. Count remaining work
grep -c "^\- \[ \]" "$FEATURE_DIR/tasks.md" 2>/dev/null || echo "0"
```

**DO NOT proceed until you understand**:
- What was completed in previous sessions
- Current task completion status (should be 100% before push)
- Any blockers or issues to be aware of

**If progress notes exist**: Review session history to confirm all work is complete.
**If no progress notes**: Verify all tasks are marked complete in tasks.md before proceeding.
<!-- DEEP APPENDIX END -->
---
<!-- DEEP APPENDIX START -->
## Step 0.25: Cross-Repo Push Validation (BLOCKING for workspace mode)

**Purpose**: Prevent push from workspace root for cross-repo epics. Each repo requires separate push.

**Validation** (if `$IS_AT_WORKSPACE_ROOT` is true):

1. Check if current feature is part of a cross-repo epic:
   - Read request.md frontmatter for `epic_slug`
   - If epic_slug exists, locate registry at `$WORKSPACE_ROOT/.gobuildme/specs/epics/<epic>/slice-registry.yaml`
   - Read registry `mode` field

2. **If `mode: cross_repo`** and at workspace root:
   ```
   ❌ **Push Blocked: Cross-Repo Epic**

   This epic spans multiple repositories. /gbm.push must be run from within each repo.

   Current slices in this epic:
   | Slice | Repository | Status |
   |-------|-----------|--------|
   | <slice_1> | <repo_path> | <status> |
   | <slice_2> | <repo_path> | <status> |

   To push a slice:
   1. cd <workspace>/<repo_path>  # Enter the target repo
   2. git checkout <epic>--<slice_name>  # Switch to slice branch
   3. /gbm.push  # Run push from within the repo

   Reason: Git operations require being inside a git repository.
   ```
   **STOP** - do not proceed with push from workspace root.

3. **If `mode: local` or `mode: cross_module`**: Continue (these modes have git context).

4. **If not at workspace root**: Continue (normal push flow).
<!-- DEEP APPENDIX END -->
---

**Script Output Variables**: The `{SCRIPT}` output above provides key paths. Parse and use these values:
- `FEATURE_DIR` - Feature directory path (e.g., `.gobuildme/specs/<feature>/` or `.gobuildme/specs/epics/<epic>/<slice>/`)
- `AVAILABLE_DOCS` - List of available documentation files in the feature directory

1. Track command start:
   - Run `.gobuildme/scripts/bash/get-telemetry-context.sh --track-start --command-name "gbm.push" --feature-dir "$FEATURE_DIR" --parameters "$(.gobuildme/scripts/bash/build-telemetry-parameters.sh "$ARGUMENTS")" --quiet` from repo root.
   - **CRITICAL**: Capture the JSON output and extract the `command_id` field. Store this value - you MUST use it in the final step for track-complete.
   - Example: If output is `{"command_id": "abc-123", ...}`, store `command_id = "abc-123"`
   - Initialize error tracking: `script_errors = []`

2. **Load Persona Configuration** (with Participants Support):
<!-- DEEP APPENDIX START -->
   **Load feature persona file**:
   - Read `$FEATURE_DIR/persona.yaml`
   - Extract `feature_persona` (driver persona ID)
   - Extract `participants` (list of participant persona IDs, may be empty list or missing field)
   - If file missing, fall back to `personas.default_persona`: check `$GBM_ROOT/.gobuildme/config.yaml` first (repo-level), then `$WORKSPACE_ROOT/.gobuildme/config.yaml` (workspace fallback)

   **Build active personas list**:
   - Active personas = [driver] + participants
   - Example: If driver=`backend_engineer` and participants=`[security_compliance, sre]`
   - Then active_personas = `[backend_engineer, security_compliance, sre]`
   - If participants empty or missing: active_personas = [driver] only

   **Merge quality gates for /push** (CRITICAL - Final validation before push):
   - For each persona in active_personas:
     * Read `$WORKSPACE_ROOT/.gobuildme/personas/<persona_id>.yaml`
     * Extract `defaults.quality_gates` list (may not exist for all personas)
     * Collect all gates into a merged list
   - Ensure ALL merged gates pass before allowing push
   - Example merged quality gates:
     * Backend Engineer: ["contracts_present", "migrations_planned"]
     * Security: ["threat_model_present", "data_classification"]
     * SRE: ["slos_defined", "rollback_plan"]
     * Result: All 6 persona gates MUST pass + standard preflight gates

   **Include persona partials**:
   - For each persona in active_personas:
     * If `$GBM_ROOT/.gobuildme/templates/personas/partials/<persona_id>/push.md` exists:
       - Include its content in PR description generation step
   - If no persona files exist, proceed as generalist

   **Error Handling**:
   - If participant persona file missing: Skip with warning, continue with remaining personas
   - If driver persona file missing: Fall back to default_persona
   - If no valid personas found: Proceed with standard preflight gates only

   **Validation**:
   - Report which personas are active (driver + participants)
   - Show merged quality gates grouped by persona
   - All merged gates must pass for push to succeed
<!-- DEEP APPENDIX END -->

3. **Load Context via Skills Registry**:
   a. Read `$SKILLS_MANIFEST_PATH` (compact registry, <5KB)
   b. **REQUIRED** (load only if they exist):
      - `$CONSTITUTION_PATH` — governance rules
      - `$FEATURE_DIR/tasks.md` — task list for completion validation
      - `$FEATURE_DIR/plan.md` — implementation plan
      - `$FEATURE_DIR/spec.md` — feature specification and acceptance criteria
      - `$FEATURE_DIR/request.md` — original user request
   c. **ON-DEMAND** (check registry `.exists` before loading):
      - Architecture → check `gobuildme-architecture` skill, load specific file needed
      - Entities → check `gobuildme-feature-specs` for `data-model.md`
      - Persona guidance → load active persona YAML from `gobuildme-personas`
      - Implementation docs → `.docs/implementations/<feature>/implementation-summary.md` (if exists)
      - Test results → `.gobuildme/test-results/quality-review.md` (if exists)

      **Architecture** (when needed for this command):
      - Check `gobuildme-architecture` skill exists in registry
      - If exists: load needed files via `gobuildme harness search "architecture" --json`
      - **BLOCKING**: If codebase exists but no architecture files found → Stop and display: "❌ Architecture required. Run `/gbm.architecture` first."
      - **Skip for**: New/empty projects with no existing source code.

   d. **SEARCH**: `gobuildme harness search "<query>" --feature <name> --json`
   e. **RULE**: Load ONLY what the current task needs. Never eagerly load all available artifacts.
<!-- DEEP APPENDIX START -->
4. **Capture Complexity Baseline Lesson (Auto-Update if ≥50% Variance)**:

   **When to capture**: Automatically if estimated vs. actual complexity variance ≥50%

   a) **Detect base branch** (6-step fallback):
      ```bash
      # Try symbolic-ref first
      BASE_BRANCH=$(git symbolic-ref refs/remotes/origin/HEAD 2>/dev/null | sed 's@refs/remotes/origin/@@')

      # Fallback chain
      if [[ -z "$BASE_BRANCH" ]]; then
          for branch in main master develop trunk; do
              if git show-ref --verify --quiet "refs/remotes/origin/$branch"; then
                  BASE_BRANCH="$branch"
                  break
              fi
          done
      fi

      # If still empty, WARN and skip (subsequent guards will prevent execution)
      if [[ -z "$BASE_BRANCH" ]]; then
          echo "⚠️  WARNING: Cannot detect base branch - skipping complexity lesson"
      fi
      ```

   b) **Calculate actual complexity** (only if BASE_BRANCH detected):
      ```bash
      # Guard: Skip if base branch detection failed
      if [[ -z "$BASE_BRANCH" ]]; then
          echo "Skipping complexity calculation - no base branch"
      else
          # Files changed
          FILES_CHANGED=$(git diff --name-only origin/$BASE_BRANCH...HEAD | wc -l)

          # LoC added/modified
          LOC_ADDED=$(git diff --shortstat origin/$BASE_BRANCH...HEAD | grep -oE '[0-9]+ insertions?' | grep -oE '[0-9]+' || echo "0")
      fi
      ```

   c) **Extract planned complexity** from plan.md:
      ```bash
      # Skip entire variance flow if BASE_BRANCH missing
      if [[ -z "$BASE_BRANCH" ]]; then
          echo "⚠️  Skipping variance check - no base branch detected"
      else
          # Get feature name with multiple fallbacks
          FEATURE_NAME=$(basename "$FEATURE_DIR" 2>/dev/null || basename "$PWD" 2>/dev/null || git rev-parse --abbrev-ref HEAD 2>/dev/null || echo "unknown")

          # Parse Planned Complexity from plan.md (matches plan-template.md fields)
          PLAN_FILE="$FEATURE_DIR/plan.md"
          if [[ -f "$PLAN_FILE" ]]; then
              PLANNED_FILES=$(grep -i "Files to change" "$PLAN_FILE" | grep -oE '[0-9]+' | head -1 || echo "0")
              PLANNED_LOC=$(grep -i "Estimated LoC" "$PLAN_FILE" | grep -oE '[0-9]+' | head -1 || echo "0")
          else
              PLANNED_FILES="0"
              PLANNED_LOC="0"
              echo "⚠️  WARNING: plan.md not found - skipping variance check"
          fi

          # Hard skip variance if planned values missing
          if [[ "$PLANNED_FILES" == "0" || "$PLANNED_LOC" == "0" ]]; then
              echo "⚠️  Skipping variance check - planned complexity not found in plan.md"
              BASE_BRANCH=""  # Clear to skip auto-update below
          fi
      fi
      ```

   d) **Calculate variance** (only if BASE_BRANCH and planned values exist):
      ```bash
      # Guard: Skip variance calculation if prerequisites missing
      if [[ -z "$BASE_BRANCH" ]]; then
          echo "Skipping variance calculation - prerequisites not met"
      else
          # Files variance = (actual - planned) / planned * 100
          FILES_VARIANCE=$(( (FILES_CHANGED - PLANNED_FILES) * 100 / PLANNED_FILES ))

          # LoC variance = (actual - planned) / planned * 100
          LOC_VARIANCE=$(( (LOC_ADDED - PLANNED_LOC) * 100 / PLANNED_LOC ))

          # Use higher of the two for decision
          MAX_VARIANCE=$FILES_VARIANCE
          if [[ $LOC_VARIANCE -gt $MAX_VARIANCE ]]; then
              MAX_VARIANCE=$LOC_VARIANCE
          fi
      fi
      ```

   e) **If variance ≥50%** (only if variance calculated):

      **Guard check**:
      ```bash
      # Skip auto-update if variance not calculated or below threshold
      if [[ -z "$BASE_BRANCH" ]] || [[ -z "$MAX_VARIANCE" ]] || [[ $MAX_VARIANCE -lt 50 ]]; then
          echo "Skipping auto-update - variance below threshold or not calculated"
      else
          # Proceed with lesson capture and auto-update below
      fi
      ```

      **If variance ≥50%, proceed with**:
      - Resolve lessons path: `LESSONS_PATH=$(get_lessons_learned_path)`
      - If missing: Create in first arch dir (same logic as review.md step above)
      - Append complexity lesson to lessons-learned.md:
        ```markdown
        | YYYY-MM-DD | feature-slug | push | Complexity | Estimated X files/Y LoC, actual A files/B LoC (Z% variance) | HIGH | plan.md vs git diff | [Category] features typically [pattern] | Yes | [AUTO-PROMOTED YYYY-MM-DD] |
        ```
      - Set `Status: [AUTO-PROMOTED YYYY-MM-DD]` (prevents duplicate manual promotion)

      - **Auto-update grounding-context.md Section 5**:
        ```bash
        GROUNDING_CONTEXT=$(get_grounding_context_path)
        if [[ -z "$GROUNDING_CONTEXT" ]]; then
            echo "⚠️  WARNING: No grounding-context.md found"
            echo "   Run /gbm.architecture first to create it"
            echo "   Skipping auto-update of complexity baselines"
            # Continue without auto-update (non-blocking)
        else
            # Determine complexity rating based on LoC
            COMPLEXITY_RATING="Medium"
            if [[ $LOC_ADDED -lt 100 ]]; then
                COMPLEXITY_RATING="Simple"
            elif [[ $LOC_ADDED -gt 400 ]]; then
                COMPLEXITY_RATING="Complex"
            fi

            # Create new baseline row
            NEW_ROW="| $FEATURE_NAME | $FILES_CHANGED | ~$LOC_ADDED | $COMPLEXITY_RATING | Auto-captured (${FILES_CHANGED}F/${LOC_ADDED}L actual vs ${PLANNED_FILES}F/${PLANNED_LOC}L planned) | $(date +%Y-%m-%d) |"

            # Insert new row before the section end (before next ## heading or end of file)
            # Use awk to find Section 5 and append row to table
            awk -v row="$NEW_ROW" '
                /^## 5\. Complexity Baselines/ { in_section=1 }
                in_section && /^## [0-9]/ && !/^## 5\./ { in_section=0 }
                in_section && /^\|.*\|$/ { last_table_line=NR }
                { lines[NR]=$0 }
                END {
                    for (i=1; i<=NR; i++) {
                        print lines[i]
                        if (i == last_table_line) print row
                    }
                }
            ' "$GROUNDING_CONTEXT" > "$GROUNDING_CONTEXT.tmp" && mv "$GROUNDING_CONTEXT.tmp" "$GROUNDING_CONTEXT"

            # Update Section 5 Last Updated header
            sed -i.bak '/^## 5\. Complexity Baselines/,/^## [0-9]/ s/^\*\*Last Updated\*\*: .*/\*\*Last Updated\*\*: '"$(date +%Y-%m-%d)"'/' "$GROUNDING_CONTEXT"
            rm -f "$GROUNDING_CONTEXT.bak"
        fi
        ```

   f) **Non-blocking**: Lesson capture failures don't stop push workflow
<!-- DEEP APPENDIX END -->

5. Run `{SCRIPT}` to perform a final preflight with **architecture validation**, push the current feature branch, and open a pull request.
<!-- DEEP APPENDIX START -->
**Architecture-Aware Behavior**:
- **Pre-push Architecture Validation**: Validate architectural compliance before pushing
- **Architecture Change Documentation**: Document any architectural changes in PR description
- **Integration Point Validation**: Ensure integration points work correctly
- **Security Compliance Check**: Validate security implementation follows security architecture
- **Technology Stack Validation**: Confirm use of approved technologies and frameworks

**Standard Behavior**:
- Verifies preconditions: clean git tree; on a feature branch (not main/master/etc.); remote `origin` set; GitHub auth available.
- Runs the local preflight `$GBM_ROOT/.gobuildme/scripts/bash/ready-to-push.sh` unless the user passed `--no-verify`.
- Builds a high‑quality PR description from `$FEATURE_DIR/request.md`, `spec.md`, `plan.md`, and `.docs/implementations/<feature>/implementation-summary.md` when present.
- **PR Slice Context (MANDATORY)**: PR description MUST include:
  - Epic Link/Name (if provided)
  - PR Slice (`standalone` or `N/M`)
  - “This PR Delivers (In-Scope)” (from request/spec/plan)
  - “Deferred to Future PRs (Out of Scope)” (from request/spec/plan)
  - **Rule**: If the work is part of an epic, ensure the PR description clearly states what is NOT included in this PR.
- **Includes architecture context**: Adds architectural impact and compliance information to PR description
- **Includes implementation summary**: Adds key implementation details, design decisions, and deployment notes to PR description
- Pushes to `origin` and opens a PR via GitHub CLI (`gh`).

Arguments (optional, pass after `/gbm.push`):
- `--base main` — Target base branch (default: `main`).
- `--draft` — Open PR as draft.
- `--labels “label1,label2”` — Comma‑separated labels.
- `--reviewers “user1,user2”` — Comma‑separated GitHub users.
- `--team-reviewers “org/team1,org/team2”` — Comma‑separated teams.
- `--title “Custom PR title”` — Override default title.
- `--body-file path/to/body.md` — Use a custom body file.
- `--no-verify` — Skip local preflight (format/lint/type/test/security). Not recommended.
- `--preview` / `--no-commit` — Run all gates and print a push summary but **skip commit and push**. Useful for reviewing what would be pushed before committing. No changes to remote.

**Persona Context**: Loaded in step 2 with participants support. Multiple personas may be active (driver + participants), and their quality gates are merged and validated before push.
<!-- DEEP APPENDIX END -->
---
<!-- DEEP APPENDIX START -->
## CRITICAL: Architecture Documentation Sync Validation (Prevents Stale Docs)

**Purpose**: Validate that architecture documentation was updated during `/gbm.implement` (as required by the "Architecture Documentation Update" step).

> **Note**: Architecture docs should be updated during implementation, not at push time. This check validates that step was completed.

**Validation Steps:**

Run the following validation script to check architecture doc sync:

```bash
#!/usr/bin/env bash
# Architecture Documentation Sync Validation
BASE_BRANCH=${BASE_BRANCH:-main}

# Step 1: Check if architecture docs were updated in this branch (with fallback if no remote)
ARCH_DOCS_CHANGED=$(git diff --name-only "origin/${BASE_BRANCH}...HEAD" 2>/dev/null | grep -E "\.gobuildme/docs/technical/architecture/" || \
                    git diff --name-only "${BASE_BRANCH}...HEAD" 2>/dev/null | grep -E "\.gobuildme/docs/technical/architecture/" || \
                    true)

if [ -n "$ARCH_DOCS_CHANGED" ]; then
  echo "✅ Architecture docs updated:"
  echo "$ARCH_DOCS_CHANGED"
else
  echo "⚠️  No architecture doc changes detected"
fi

# Step 2: Detect if architectural changes were made without doc updates
IMPL_FILES=$(git diff --name-only "origin/${BASE_BRANCH}...HEAD" 2>/dev/null || git diff --name-only "${BASE_BRANCH}...HEAD")

HAS_ARCH_CHANGES=$(echo "$IMPL_FILES" | grep -E "(migration|model|schema|entities|route|api|endpoint|handler|auth|security|guard|service|integration|adapter|external|package\.json|requirements\.txt|go\.mod|Cargo\.toml|pom\.xml|build\.gradle|Gemfile|\.prisma|\.sql|\.graphql|\.pem|\.key)" || true)

if [ -n "$HAS_ARCH_CHANGES" ] && [ -z "$ARCH_DOCS_CHANGED" ]; then
  echo ""
  echo "⚠️  WARNING: Architectural code changes detected but no architecture docs updated!"
  echo "Changed files with architectural impact:"
  echo "$HAS_ARCH_CHANGES"
  echo ""
  echo "Action required: Update architecture docs or confirm changes are internal-only"
fi
```

**If architecture docs are missing updates**:
   - ⚠️ **WARNING**: "Architecture documentation may be outdated"
   - **Option A**: Go back to `/gbm.implement` and complete the "Architecture Documentation Update" step
   - **Option B**: Update docs now before pushing (follow the mapping table below)
### Architecture Change → Doc Mapping

| If implementation changed... | Should have updated... |
|------------------------------|------------------------|
| `migrations/`, `models/`, `schema/`, `**/entities/`, `*.prisma`, `*.sql` | `data-architecture.md` |
| `package.json`, `requirements.txt`, `go.mod`, `Cargo.toml`, `pom.xml`, `build.gradle`, `Gemfile` | `technology-stack.md` |
| `routes/`, `controllers/`, `api/`, `endpoints/`, `**/handlers/`, `*.graphql` | `component-architecture.md` |
| `auth/`, `security/`, `**/middleware/auth*`, `**/guards/`, `*.pem`, `*.key` | `security-architecture.md` |
| `services/`, `clients/`, `integrations/`, `**/external/`, `**/adapters/` | `integration-landscape.md` |
### Architecture Validation Checklist

Before proceeding with push:

- [ ] Ran architecture doc change detection (step 1)
- [ ] If architectural code changes exist, verified corresponding doc updates exist
- [ ] If docs missing, either updated them or confirmed changes are internal-only
### ❌ BLOCK push if:
- Added new database entities WITHOUT updating `data-architecture.md`
- Upgraded dependency versions WITHOUT updating `technology-stack.md`
- Added new API endpoints WITHOUT updating `component-architecture.md`
- Integrated new external services WITHOUT updating `integration-landscape.md`
### ✅ OK to push without doc updates if:
- Changes are purely internal refactoring (no new entities, deps, or APIs)
- Bug fixes that don't change documented behavior
- Test-only changes

**Why this matters**: Issue #51 identified stale architecture docs as a key problem. This validation ensures the mandatory update step in `/gbm.implement` was completed.
<!-- DEEP APPENDIX END -->
---
<!-- DEEP APPENDIX START -->
**Pre-Push LoC Consumption**:

6. **Consume Verify LoC Output**:
   - Read `$FEATURE_DIR/validation/loc-validation.json`
   - Surface advisory warnings if LoC limits were exceeded
   - Do **not** block push on LoC overages alone in this redesigned flow
   - If the verify LoC artifact is missing or unreadable, treat that as a verify/provenance problem and return to `/gbm.verify`
<!-- DEEP APPENDIX END -->
<!-- DEEP APPENDIX START -->
**CRITICAL Pre-Push Task Validation** (MANDATORY - MUST RUN BEFORE PUSHING):

1. **Load and Validate ALL Tasks**:
   - Run `{SCRIPT}` to get FEATURE_DIR
   - Load tasks.md from FEATURE_DIR
   - Parse ALL tasks across ALL 10 phases
   - Count total tasks and completed tasks

2. **Phase-by-Phase Validation**:
   - **Phase 1 (Analysis)**: Count tasks starting with A1, A2, A3 - ALL must be `[x]`
   - **Phase 2 (Setup)**: Count numbered tasks 1, 2, 3 - ALL must be `[x]`
   - **Phase 3 (Tests First)**: Count numbered tasks 4, 5 - ALL must be `[x]`
   - **Phase 4 (Core Implementation)**: Count numbered tasks 6-9 - ALL must be `[x]`
   - **Phase 5 (Integration)**: Count numbered tasks 10-12 - ALL must be `[x]`
   - **Phase 6 (Polish)**: Count numbered tasks 13-14, T022-T024 - ALL must be `[x]`
   - **Phase 7 (Reliability & Observability)**: Count tasks R1-R5 - ALL must be `[x]`
   - **Phase 8 (Verify)**: Count tasks T1-T3 - ALL must be `[x]`
   - **Phase 9 (Review)**: Count tasks RV1-RV4 - ALL must be `[x]`
   - **Phase 10 (Release)**: Count tasks P1-P3 - will mark as `[x]` if all previous phases complete

3. **Task Completion Report** (MANDATORY - Display before proceeding):
   ```
   ═══════════════════════════════════════════════════════════
   COMPLETE WORKFLOW TASK VALIDATION
   ═══════════════════════════════════════════════════════════

   Phase 1 (Analysis):           X/Y tasks complete [✓/✗]
   Phase 2 (Setup):              X/Y tasks complete [✓/✗]
   Phase 3 (Tests First):        X/Y tasks complete [✓/✗]
   Phase 4 (Implementation):     X/Y tasks complete [✓/✗]
   Phase 5 (Integration):        X/Y tasks complete [✓/✗]
   Phase 6 (Polish):             X/Y tasks complete [✓/✗]
   Phase 7 (Reliability):        X/Y tasks complete [✓/✗]
   Phase 8 (Verify):             X/Y tasks complete [✓/✗]
   Phase 9 (Review):             X/Y tasks complete [✓/✗]
   Phase 10 (Release):           X/Y tasks complete [✓/✗]

   ───────────────────────────────────────────────────────────
   TOTAL: X/Y tasks complete (Z%)

   Status: [✓ READY TO PUSH / ✗ BLOCKED - INCOMPLETE TASKS]
   ═══════════════════════════════════════════════════════════
   ```

4. **Push Decision Gate**:
   - 🟢 **ALL COMPLETE**: All tasks (Phases 1-9) are `[x]` → Mark Phase 10 tasks complete → Proceed with push
   - 🔴 **INCOMPLETE**: Any tasks `[ ]` in Phases 1-9 → **BLOCK PUSH** → List incomplete tasks → Instruct to complete missing tasks

5. **If Blocked** (any incomplete tasks):
   - List ALL incomplete tasks by phase
   - Output: "❌ Push blocked: X tasks incomplete across Y phases"
   - Suggest which command to run for incomplete phase:
     * Phase 1 incomplete → Run `/gbm.analyze`
     * Phases 2-7 incomplete → Run `/gbm.implement`
     * Phase 8 incomplete → Run `/gbm.verify`
     * Phase 9 incomplete → Run `/gbm.review`
   - **DO NOT PROCEED** with push until all tasks complete

6. **Mark Release Phase Tasks Complete** (ONLY if all Phases 1-9 complete):
   - Find all Phase 10 (Release) tasks (tasks starting with P1, P2, P3)
   - Mark each Release task as complete by changing `[ ]` to `[x]`:
     * P1: Pre-push validation
     * P2: Commit preparation
     * P3: Final quality check
   - Save updated tasks.md
   - Report: "✅ Marked Phase 10 Release tasks complete in tasks.md"

7. **Final Task Summary in Commit/PR**:
   - Include task completion summary in PR description
   - Format: "Completed X tasks across 10 phases (100%)"
   - List phases completed
<!-- DEEP APPENDIX END -->
<!-- DEEP APPENDIX START -->
## Persona-Aware PR Monitoring Guidance

**Detecting Persona** (always do this):
1. Read: `$GBM_ROOT/.gobuildme/config.yaml` → check `personas.default_persona` field (repo-level first)
2. If not found, read: `$WORKSPACE_ROOT/.gobuildme/config.yaml` → check `personas.default_persona` field (workspace fallback)
3. Store the value in variable: `$CURRENT_PERSONA`
4. If neither file exists or field not set → `$CURRENT_PERSONA = null`

**Standard Next Step** (for all personas):
- **Monitor PR and CI**: Review the created PR, ensure CI checks are running, respond to review feedback, and prepare to address any CI failures or blockers before merge.

**Persona-Specific Monitoring Focus Areas** (display based on $CURRENT_PERSONA):

**architect**: Review architectural compliance checks in CI (boundary validation, pattern consistency) · Monitor for architectural feedback from reviewers · Prepare to defend architectural decisions and trade-offs documented in ADRs · Ensure non-functional requirements validation passes in CI/CD · Track architectural impact metrics (complexity, coupling, dependencies)

**backend_engineer**: Monitor API contract validation tests and integration test results in CI · Review performance benchmarks and ensure latency budgets are met · Track database migration execution and rollback safety in staging · Monitor observability instrumentation (metrics, logs, traces) in pre-production · Prepare to address code review feedback on error handling and resilience

**frontend_engineer**: Monitor accessibility audit results and WCAG 2.1 AA compliance checks in CI · Review performance metrics (LCP, FID, CLS) from automated testing · Track visual regression test results and cross-browser compatibility reports · Monitor bundle size impact and ensure performance budgets are maintained · Prepare to address UX feedback from reviewers or stakeholders

**fullstack_engineer**: Monitor both frontend and backend CI checks (API + UI integration tests) · Review end-to-end test results and contract validation across full stack · Track performance metrics spanning API latency and UI rendering · Monitor observability dashboards showing full-stack request flow · Prepare to address integration issues or contract mismatches in staging

**qa_engineer**: Monitor test suite execution results and coverage reports in CI · Review acceptance criteria traceability and ensure all ACs have passing tests · Track non-functional test results (performance, security, load tests) · Monitor for flaky tests or test reliability issues in CI pipeline · Prepare test evidence and quality metrics for release decision-making

**data_engineer**: Monitor data quality checks and contract validation tests in CI · Review backfill/reprocessing dry-run results in staging environment · Track freshness and latency SLA metrics in pre-production monitoring · Monitor pipeline execution for idempotency and error handling robustness · Prepare runbooks and on-call documentation for production rollout

**data_scientist**: Review statistical validation results and reproducibility checks in CI · Monitor metric consistency across analysis artifacts and documentation · Track experimental results and ensure hypothesis testing is properly documented · Prepare to address methodology questions or statistical concerns from reviewers · Verify analysis artifacts (notebooks, reports) are version-controlled and accessible

**ml_engineer**: Monitor offline evaluation metrics and model performance regression tests in CI · Review training/serving parity checks and feature consistency validation · Track model artifact versioning and registry updates · Monitor drift/skew detection and alerting configuration in pre-production · Prepare canary deployment plan and rollback procedures for production

**sre**: Monitor CI/CD pipeline execution and ensure all build/deploy stages pass · Review SLO compliance checks and alert sensitivity validation in staging · Track capacity planning metrics and resource utilization in pre-production · Monitor runbook completeness and on-call documentation accuracy · Prepare rollout plan, rollback procedures, and incident response strategy

**security_compliance**: Monitor security scanning results (SAST, DAST, dependency audits) in CI · Review secrets detection and sensitive data handling validation · Track authentication/authorization test results and access control verification · Monitor compliance checks and ensure regulatory requirements are met · Prepare security sign-off documentation and residual risk assessment

**product_manager**: Review PR description and ensure user stories and acceptance criteria are clearly documented · Track CI status and prepare stakeholder updates on release timeline · Monitor success metrics instrumentation and measurement readiness · Prepare release communication and user-facing documentation updates · Coordinate with stakeholders for final sign-off and deployment approval

**maintainer**: Monitor all CI checks and ensure pipeline is green before merge · Review PR for completeness (release notes, version bumps, ownership updates) · Track code review status and ensure required approvers have signed off · Monitor for merge conflicts or dependencies that might block merge · Prepare merge strategy (squash, rebase, merge commit) and post-merge validation plan

**No persona set** ($CURRENT_PERSONA = null):
- Suggested: Run `/gbm.persona` first to set your role and get personalized guidance
- Default: Follow the standard next step above
<!-- DEEP APPENDIX END -->
## Pre-Push Policy Compliance Gate

```bash
gobuildme policies validate --json
```

- If `verdict: NON_COMPLIANT` (any `block`-enforcement principle fails): **Block push**.
- If `verdict: NEEDS_ATTENTION` (warn-only): Report but allow push.
- If `verdict: COMPLIANT`: Pass.
- `ready-to-push.sh` also runs deterministic policy checks independently.
## Pre-Push Spec Gate (Spec Semantics)

```bash
gobuildme harness spec-consistency <feature> --phase push
gobuildme harness spec-validate <feature> --phase push
```
- The `--phase push` flag applies `phase_overrides.push` when configured.
- In `block` mode: consistency failures or validation ERRORs block push completion.
- In `warn` mode: warnings are shown and push can continue.
## Deterministic Push Contract (MANDATORY)

- When `{SCRIPT}` exists, use it as the canonical push path. Do **not** manually recreate push with ad hoc `git add`, `git commit`, `git push`, or `gh pr create` heuristics.
- `/gbm.push` is delivery-only on the current feature branch. Do **not** `git checkout main`, `git switch main`, `git merge origin/main`, `git rebase origin/main`, or push any protected branch ref from inside this command.
- Do **not** auto-create a remote repository or `origin` unless the user explicitly asked for that outcome in this command.
- If no git remote `origin` exists, stop and report the blocker. Do **not** write a successful `push-checker.json`, do **not** mark `/gbm.push` as passed, and do **not** present the workflow as complete locally under the `/gbm.push` contract.
- Do **not** open a PR from a dirty working tree.
- Do **not** stage files outside the intended feature scope unless the user explicitly approves them.
- Do **not** hand-edit `push-checker.json`, `review-checker.json`, `tests-checker.json`, or test-result artifacts to "freshen" them after a new commit. If code, commits, or upstream evidence changed, rerun the owning upstream phases before push can pass.

Before reporting success, write `$FEATURE_DIR/validation/push-checker.json` with the shared checker writer. Do **not** hand-author the final JSON when the helper is available.

Preferred flow:

1. Draft the push-only fields into a temporary JSON payload.
2. Canonicalize and persist the final checker with:

```bash
# Use `gobuildme harness schema push-checker --json` for the exact field set.
PUSH_CHECKER_PAYLOAD="$(mktemp)"
cat > "$PUSH_CHECKER_PAYLOAD" <<'JSON'
{
  "command": "/gbm.push",
  "review_decision": "APPROVED",
  "ready_to_push": "passed",
  "verification-matrix.json": "verification/verification-matrix.json",
  "review_checker_sha256": "<sha256>",
  "policy_json_parsed": true,
  "architecture_freshness": "CURRENT:<n>|STALE:<n>|UNKNOWN:<reason>|not_applicable",
  "origin_present": true,
  "working_tree_clean": true,
  "staged_scope_status": "passed|not_applicable",
  "unexpected_staged_files": [],
  "pr_url": "https://github.com/<owner>/<repo>/pull/<n>"
}
JSON

.gobuildme/scripts/bash/gbm-cli.sh push run \
  --feature-dir "$FEATURE_DIR" \
  --command-name "/gbm.push" \
  --payload-file "$PUSH_CHECKER_PAYLOAD"

rm -f "$PUSH_CHECKER_PAYLOAD"
```

Canonical checker contract:
- Inspect the exact schema with `gobuildme harness schema push-checker --json`.
- `gobuildme push run` owns `command`, `status`, `phase_outcome`, `git.head_commit`, and `inputs.review_checker_sha256`.
- The push payload only needs the delivery-owned fields:
  - `review_decision`, `ready_to_push`
  - governance mirror fields copied from the current `validation/review-checker.json`
  - `origin_present`, `working_tree_clean`, `staged_scope_status`, `unexpected_staged_files`, `pr_url`
- Successful delivery still requires the current review/governance contract to be clean enough for push: `policy_verdict` cannot be `NON_COMPLIANT`, `governance_status` must remain `passed`, `end_state_verification_status` cannot be `failed`, and `origin_present` plus `working_tree_clean` must both be `true`.

- `git.head_commit` MUST match the exact reviewed HEAD being published.
- `inputs.review_checker_sha256` MUST hash the current `validation/review-checker.json`.
- `review_decision` MUST be `APPROVED`.
- `constitution_clause_status`, `constitution_clause_counts`, `constitution_prose_status`, `constitution_prose_counts`, `end_state_verification_status`, `end_state_verification_counts`, `policy_verdict`, `policy_json_parsed`, `locked_decisions_status`, `locked_decisions_semantic_status`, `ai_slop_status`, `oss_licensing_status`, `loc_constraints_status`, `verify_findings_status`, and `governance_status` MUST match `validation/review-checker.json`.
- `architecture_freshness` may be `CURRENT:*`, `STALE:*`, `UNKNOWN:*`, or `not_applicable`, but it MUST match the current `validation/review-checker.json`.
- `phase_outcome` MUST match the delivery quality implied by the current review checker:
  - `clean_pass`: clean review, compliant governance, current architecture freshness
  - `pass_with_warnings`: delivery is allowed but retained warn-level concerns remain
  - `blocked`: push must not report success
- `constitution_clause_status` MUST NOT be `failed`.
- `constitution_prose_status=failed` is allowed only when `constitution_prose_review_mode=warn`; in `block` mode it MUST NOT appear in a successful push.
- `end_state_verification_status` MUST NOT be `failed`.
- `policy_verdict` MUST NOT be `NON_COMPLIANT`, and `governance_status` MUST be `passed`.
- `origin_present` and `working_tree_clean` MUST both be `true`.
- If any out-of-scope files were staged, list them in `unexpected_staged_files` and treat the push as failed until the user explicitly approves them.
- `status` may remain `passed` for successful delivery, but `phase_outcome=pass_with_warnings` must remain visible to downstream resume/operator surfaces. Do not collapse warned delivery into a clean pass.
<!-- DEEP APPENDIX START -->
## Post-Merge Finalization (Spec Semantics)

Check whether delta specs exist for this feature:
- Resolve `$DELTA_DIR_NAME` from `spec_semantics.delta_dir_name` in config.yaml (default `delta-specs`).
- If `$FEATURE_DIR/$DELTA_DIR_NAME/` contains files, `/gbm.push` owns the post-merge archive reminder for the same delivery, and `/gbm.push` owns post-merge spec finalization before declaring merged delivery complete.
- If merge lands in this session, run `gobuildme harness spec-archive <feature>` on the base branch before declaring merged delivery complete.
- If merge lands later, print an explicit follow-up saying merged delivery still requires `gobuildme harness spec-archive <feature>` on the base branch.
- Do **not** manually move or delete the feature directory before `spec-archive`; let the helper handle archive and cleanup atomically.
<!-- DEEP APPENDIX END -->

- If you merged the branch in the same session and delta specs existed, do not treat `/gbm.push` as complete until the post-merge `spec-archive` step above has succeeded or you have clearly reported the blocking error.
- **CRITICAL**: Use the EXACT `command_id` value you captured in step 1. DO NOT use a placeholder or fake UUID.
7. Push skill selection (MANDATORY before success):
   - Write the push skill-selection artifact before `push-checker.json` is treated as final:
     - Bash: `.gobuildme/scripts/bash/write-skill-selection.sh --feature-dir "$FEATURE_DIR" --stage "push" --mode "full" --json`
     - PowerShell: `.gobuildme/scripts/powershell/write-skill-selection.ps1 --feature-dir "$FEATURE_DIR" --stage "push" --mode "full" --json`
   - Push-stage skill selection records `gbm-ci-cd`, `gbm-git-workflow`, `gbm-shipping-launch`, `gbm-comprehensive-review`, and `gbm-security-review` as reference context; selected reference skills must have `push-skills.json` receipts showing `status=ran`, `status=failed`, or `status=not_needed` with `applicability.reason`. Do **not** invent `status=ran` receipts for reference skills that were not actually loaded.
   - If the post-push closure loop invokes PR/security review skills, persist their findings in review artifacts or rerun `/gbm.review`; do not create ad hoc push receipts.
8. Track command complete:
   - Prepare results JSON per schema `$GBM_ROOT/.gobuildme/docs/technical/telemetry-schemas.md#gbm-push` (include error details if command failed)
   - Run `.gobuildme/scripts/bash/post-command-hook.sh --command "gbm.push" --status "success|failure" --command-id "$command_id" --feature-dir "$FEATURE_DIR" --results "$results_json" --quiet` (add `--error "$error_msg"` if failures occurred)
   - If the hook fails with "Command ID not found", you used the wrong command_id. Go back and check step 1 output.
   - If `post-command-hook.sh` exits non-zero, `/gbm.push` failed. Do **not** print success, PR URLs, merge guidance, or tell the user to continue after that point.
## Final Push Wrap-Up

Read `.gobuildme/config.yaml` and inspect `harness.execution_mode` before presenting final routing guidance.

- **Autonomous mode**: `/gbm.push` is the terminal engineering workflow step. When push succeeds and no blocker remains, report completion and stop; do **not** invent an extra approval boundary.
- **Human-in-the-loop mode**: Review the generated push/PR output for alignment and completeness. No further `/gbm.*` phase is mandatory after a successful push.
- Reference skills remain optional consult surfaces: `gbm-ci-cd` for pipeline troubleshooting, `gbm-git-workflow` for delivery discipline, and `gbm-shipping-launch` for post-merge rollout guidance.
- If this feature is one slice of an epic, update only the matching `slice-registry.yaml` entry and report the next planned slice; otherwise skip epic follow-up entirely.
