---
description: "Modify feature scope mid-implementation while preserving completed work. Invalidated tasks are flipped to incomplete."
scripts:
  sh: scripts/bash/iterate-context.sh
  ps: scripts/powershell/iterate-context.ps1
artifacts:
  - path: "$FEATURE_DIR/request.md"
    description: "Updated with scope change history entry"
  - path: "$FEATURE_DIR/spec.md"
    description: "Updated acceptance criteria (new ACs added, removed ACs marked)"
  - path: "$FEATURE_DIR/plan.md"
    description: "Updated file lists and phases (only if structural changes)"
  - path: "$FEATURE_DIR/tasks.md"
    description: "Invalidated tasks flipped to incomplete, removed tasks marked [~], new tasks appended"
  - path: "$FEATURE_DIR/scope.json"
    description: "Updated allowed files/patterns (if exists or new files referenced)"
---

<!-- Workspace overlay: If MODE from preflight context is workspace or monorepo,
     and templates/workspace-partials/iterate.md exists, include its content. -->

## Output Style Requirements (MANDATORY)

- Keep updates concise and execution-focused.
- Prefer compact tables/bullets over long prose.
- Report impacts and next actions explicitly.

## Step 0: Track Command Start

1. Track command start:
   - Run `.gobuildme/scripts/bash/get-telemetry-context.sh --track-start --command-name "gbm.iterate" --parameters "$(.gobuildme/scripts/bash/build-telemetry-parameters.sh "$ARGUMENTS")" --quiet` from repo root.
   - **CRITICAL**: Capture the JSON output and extract the `command_id` field. Store this value - you MUST use it in the final step for track-complete.
   - Example: If output is `{"command_id": "abc-123", ...}`, store `command_id = "abc-123"`
   - Initialize error tracking: `script_errors = []`

## Step 1: Validate & Load

**Parse user input**: Read `$ARGUMENTS` for the scope change description.
- If `$ARGUMENTS` is empty or whitespace only, **ask the user**: "What scope change do you want to make? Describe the addition, removal, or modification."
- **Classify the intent** from the user's description:
  - **Add**: User wants to add new functionality (keywords: add, include, also, new, plus)
  - **Change**: User wants to modify existing behavior (keywords: change, modify, update, instead, replace)
  - **Remove**: User wants to remove functionality (keywords: remove, drop, skip, no longer, delete)
  - If ambiguous, **ask the user** to clarify: "Is this an addition, modification, or removal?"

Run `{SCRIPT}` and parse the JSON output.

**If `error` key is present**: Display the error message and **STOP**.
**If `warning` key is present**: Display the warning message but **CONTINUE**.

**Mode Check** (after parsing preflight JSON):
- If `workflow_mode` is `"quickfix"`: **BLOCK** — "Scope iteration is not available for quickfix features. To make a new trivial fix: `/gbm.quickfix`. For a larger change: `/gbm.lite.request` or `/gbm.request`." **STOP**.
- If `workflow_mode` is `"lite"`: **BLOCK** — "Scope iteration is not available for lite features (lite artifacts use a different structure). To modify scope, restart with `/gbm.lite.request`." **STOP**.
- If `workflow_mode` is `"full"`: Continue.

**Load minimal context** (ONLY these sections — do NOT read entire files):
- **request.md**: Read ONLY the `## Goals` and `## Non-Goals` sections
- **spec.md** (if exists): Check YAML frontmatter `artifact_type` first:
  * If `artifact_type: spec` (minimal, unenriched) → **BLOCK**: `❌ spec.md is still a minimal prospective artifact. Run /gbm.specify to expand it before iterating scope.`
  * Otherwise → Read ONLY the `## Acceptance Criteria` section (from that header to the next `##` header). This provides AC grouping context (happy path vs error vs security) for correct insertion of new ACs. Fallback: if `## Acceptance Criteria` header not found, grep for lines containing `AC-` anywhere in the file
- **tasks.md** (if exists): Read ONLY checkbox lines: `grep "^[[:space:]]*- \[" tasks.md` — NOT the full file
- **scope.json** (if exists): Read full file (it is small)
- **constitution.md**: Read ONLY the `pr_scope` section (search for the section header, read until next `##`)
- **plan.md**: Load ONLY if the user's change implies structural modifications (new components, removed modules, new directories). Skip for additive-only changes like new endpoints or fields.

## Step 2: Impact Analysis

Classify the scope change as one of:
- **ADDITIVE**: New requirements, new ACs, new tasks (no existing work invalidated)
- **SUBTRACTIVE**: Removing requirements, ACs, or tasks (completed work may become irrelevant)
- **MUTATIVE**: Changing existing requirements (some completed work may be invalidated)

For each existing completed task (`[x]`), determine:
1. **Unaffected**: Task is unrelated to the scope change — leave as-is
2. **Invalidated**: Task was completed but the scope change makes it incorrect or incomplete — will flip to `[ ]`
3. **Removed**: Task is no longer needed at all — will mark as `[~]`

Check constitution `pr_scope` rules (if the section exists):
- If the scope change would cause the feature to exceed `pr_scope` limits (e.g., max files, max LoC), **WARN**: "Scope change may exceed PR size limits defined in constitution. Consider splitting with `/gbm.request` instead."
- If the scope change **conflicts with constitution rules** (e.g., violates architectural constraints, breaks naming conventions), **BLOCK**: display the conflict and stop.

Display impact summary as a compact table:

```
Scope Change Impact Analysis
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Type: <ADDITIVE|SUBTRACTIVE|MUTATIVE>
Description: <user's change description>

Tasks Impact:
  Unaffected:   N completed tasks preserved
  Invalidated:  N tasks will be flipped to incomplete
  Removed:      N tasks will be marked [~]
  New:          N new tasks to add

Artifacts to update: <list of files that will be modified>
```

Then proceed to Step 3 (no interactive gate unless blocked by constitution conflict).

## Step 3: Apply Changes

Apply all changes atomically. For each artifact:

### request.md
**Update Goals/Non-Goals**: Reflect the scope change in the existing sections:
- For **ADDITIVE** changes: Add new bullet(s) to `## Goals` describing the new functionality
- For **SUBTRACTIVE** changes: Move removed items from `## Goals` to `## Non-Goals` with annotation `(removed via scope iteration)`
- For **MUTATIVE** changes: Update affected bullet(s) in `## Goals` and append `(updated via scope iteration)` inline
- Preserve all original, unaffected goals and non-goals exactly as-is

**Append Scope Change History**: Add a `## Scope Change History` section at the end (create the section header if it doesn't exist). Add an entry:
```markdown
### Iteration: <YYYY-MM-DD HH:MM>
- **Type**: <ADDITIVE|SUBTRACTIVE|MUTATIVE>
- **Intent**: <add|change|remove>
- **Description**: <user's scope change description>
- **Impact**: <N tasks invalidated, N removed, N new>
```

### spec.md (if exists)
- **New ACs**: Use next available ID in existing format. If existing ACs are `AC-001`, `AC-002`, add `AC-003`. Mark each new AC with `[NEW — scope iteration]` at the end of the line. Insert into the appropriate AC group (happy path, error handling, security, etc.) based on the AC's nature.
- **Removed ACs**: Do NOT delete. Mark as: `[REMOVED — scope iteration: <brief reason>]`
- **Modified ACs**: Update the AC text. Append `(Updated: <YYYY-MM-DD> — <brief reason>)` at the end of the AC line.

### plan.md (if exists, ONLY if structural change)
- Update affected file lists, component descriptions, or phase descriptions
- Add a note in the relevant section: `> Scope iteration (<YYYY-MM-DD>): <brief description of structural change>`

### tasks.md (if exists)
- **Invalidated completed tasks**: Change `[x]` to `[ ]` and append ` (INVALIDATED: <brief reason>)` to the task description
- **Removed pending tasks**: Change `[ ]` to `[~]` and append ` (REMOVED: <brief reason>)` to the task description
- **New tasks**: Append at the appropriate location with next available numbering in the relevant phase. Use the same format as existing tasks.
- **Unaffected tasks**: Leave completely as-is (do not modify any unaffected task lines)

### scope.json (if exists and files changed, OR if new files are referenced)
- If file exists: Update `allowed_files` and `allowed_patterns` arrays, set `updated_at` to current ISO timestamp
- If file doesn't exist but new files are referenced by the scope change: Create `scope.json` following the schema documented in the plan template. Include `allowed_files` for explicit paths and `allowed_patterns` for glob patterns.

### verification-matrix.json (if exists AND ACs were changed)
- Update the matrix entries to reflect new/removed/modified ACs
- If the feature has already reached implement, verify, review, or push, invalidate downstream phase artifacts before completion by deleting:
  - `$FEATURE_DIR/validation/implement-checker.json`
  - `$FEATURE_DIR/validation/implement-quality-review.md`
  - `$FEATURE_DIR/validation/architecture-impact.json`
  - `$FEATURE_DIR/validation/tests-checker.json`
  - `$FEATURE_DIR/validation/constitution-clause-review.json`
  - `$FEATURE_DIR/validation/locked-decisions-semantic-review.json`
  - `$FEATURE_DIR/validation/oss-licensing-validation.json`
  - `$FEATURE_DIR/validation/ai-slop-validation.json`
  - `$FEATURE_DIR/validation/loc-validation.json`
  - `$FEATURE_DIR/validation/constitution-prose-review.json`
  - `$FEATURE_DIR/validation/end-state-verification.json`
  - `$FEATURE_DIR/validation/verify-findings.json`
  - `$FEATURE_DIR/validation/review-checker.json`
  - `$FEATURE_DIR/validation/review-skills.json`
  - `$FEATURE_DIR/validation/push-checker.json`
  - `$FEATURE_DIR/verification/resume-state.json`
  - `$FEATURE_DIR/verification/action-intercepts.jsonl`
  This is defensive cleanup: scope mutation means prior late-phase certifications no longer apply.

## Step 3b: Spec Semantics — Delta Sync

Sync delta specs with the iteration changes:

1. Resolve `$DELTA_DIR_NAME`: read `spec_semantics.delta_dir_name` from config.yaml (default: `delta-specs`).

2. Determine delta state — look for `spec.md` files in `$FEATURE_DIR/$DELTA_DIR_NAME/`:
   - **No delta specs yet** (directory absent or no `spec.md` files present):
     **Skip this entire Step 3b and proceed to Step 4.** Do NOT run spec gates — `spec-consistency` blocks in `block` mode when ACs exist but no delta specs are present, and there is no delta spec to sync yet.
     Delta specs will be generated from the updated `spec.md` at the next workflow step (`/gbm.specify`, `/gbm.lite.implement` Step 6a, or quickfix Step 8a).
   - **Delta specs exist**: continue to item 3.

3. Identify the target delta spec:
   - Read `## Capability Area` from `$FEATURE_DIR/spec.md` to get the capability slug.
   - Target: `$FEATURE_DIR/$DELTA_DIR_NAME/<capability-slug>/spec.md`
   - If the file does not exist, create it with a minimal skeleton:
     ```
     # <Capability> Delta Spec
     ```

4. Sync the AC changes made in Step 3 into the delta spec:

   **`[NEW — scope iteration]` ACs** (ACs added by this scope change):
   - If a `### Requirement: <name>` block already exists in `## ADDED Requirements`: update the body.
   - Otherwise: append a new block under `## ADDED Requirements` (create the section if absent).
   - Requirement body must use RFC 2119 language (SHALL/MUST).

   **`[REMOVED — scope iteration: ...]` ACs** (ACs removed by this scope change):
   - Block is in `## ADDED Requirements` of the delta spec (this feature added it, now it's gone before merge):
     → Remove the entire block — no REMOVED entry needed (it was never in the system spec).
   - Block is in `## MODIFIED Requirements` of the delta spec:
     → Move it to `## REMOVED Requirements` as `- <requirement name>`.
   - Not present in any delta section (pre-existing system spec requirement):
     → Add `- <requirement name>` under `## REMOVED Requirements` (create the section if absent).

   **`(Updated: ...)` ACs** (ACs modified by this scope change):
   - Block exists in `## ADDED Requirements` (this feature added it):
     → Update the body in place — it stays ADDED with revised content.
   - Otherwise:
     → Add/update a `### Requirement: <name>` block under `## MODIFIED Requirements` (create if absent). Body must use RFC 2119 language.

5. Run spec gates:
   ```bash
   gobuildme harness spec-consistency <feature> --phase implement
   gobuildme harness spec-validate <feature> --phase implement
   ```
   - In `block` mode: failures **prevent scope iteration from completing** — resolve all spec issues before proceeding.
   - In `warn` mode: show warnings and continue.

## Step 4: Wrap-up

Display a change summary with explicit diff lists:

```
Scope Iteration Complete
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Type: <ADDITIVE|SUBTRACTIVE|MUTATIVE>
Intent: <add|change|remove>
Preserved:    N completed tasks unchanged
Invalidated:  N tasks flipped to incomplete
Removed:      N tasks marked [~]
New:          N new tasks added
Progress:     <new completed>/<new total> (<new percentage>%)
```

**Diff Detail** (list each item explicitly):
- **New ACs**: List each new AC ID and brief description (e.g., `AC-005: Validate email format`)
- **Removed ACs**: List each removed AC ID and reason
- **Invalidated tasks**: List each task ID and invalidation reason
- **New tasks**: List each new task ID and description
- **scope.json changes**: List new `allowed_files` or `allowed_patterns` entries (if any)
- **Delta spec changes** (if spec semantics enabled and deltas synced): List each affected `$FEATURE_DIR/$DELTA_DIR_NAME/<capability>/spec.md` and the requirement names added, modified, or removed
- **Updated files**: List each modified file path

**Update progress file**: Append a session entry to `$FEATURE_DIR/verification/gbm-progress.txt` documenting the scope change:
```markdown
### Session <YYYY-MM-DD HH:MM>
**Status**: Scope iteration applied
**Phase**: Iteration
**Issues Encountered**:
- <any warnings or blockers encountered, or "None">
**Next Steps**:
1. <recommended next command based on impact>
```
If the progress file doesn't exist, create from the progress template at `.gobuildme/templates/gbm-progress-template.md` (if available) or create a minimal file with the session entry.

Recommend committing (do NOT auto-commit):
```
Recommend committing scope changes:
  git add <list of modified files>
  git commit -m "scope(<feature>): iterate — <brief description>"
```

Recommend next step based on impact:
- If structural changes were made to plan.md: "Next: `/gbm.plan` to review structural changes, then `/gbm.implement`"
- If tasks were invalidated: "Next: `/gbm.implement` to address invalidated tasks"
- If only additive (new tasks): "Next: `/gbm.implement` to work on new tasks"
- If only subtractive (removals only): "Next: `/gbm.implement` to refresh late-phase checkers, then `/gbm.verify` and `/gbm.review`"

## Step 5: Track Command Complete

- **CRITICAL**: Use the EXACT `command_id` value you captured in Step 0. Do NOT use a placeholder or fake UUID.
- Prepare results JSON: `{"type": "<ADDITIVE|SUBTRACTIVE|MUTATIVE>", "intent": "<add|change|remove>", "tasks_invalidated": <N>, "tasks_removed": <N>, "tasks_added": <N>, "acs_added": <N>, "acs_removed": <N>}`
- Run `.gobuildme/scripts/bash/post-command-hook.sh --command "gbm.iterate" --status "success" --command-id "$command_id" --feature-dir "$FEATURE_DIR" --results "$results_json" --quiet` from repo root.
- If an error occurred during execution, use `--status "failure"` and add `--error "$error_msg"`.
