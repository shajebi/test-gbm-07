---
description: "Implement lite workflow changes with full delivery rigor and compact ceremony."
skills:
  - name: "gbm-incremental-implementation"
    mode_policy: { full: "required", lite: "required", quickfix: "off" }
  - name: "gbm-tdd-cycle"
    mode_policy: { full: "required", lite: "required", quickfix: "off" }
  - name: "gbm-source-driven-development"
    mode_policy: { full: "required", lite: "required", quickfix: "off" }
  - name: "gbm-frontend-ui-engineering"
    mode_policy: { full: "conditional", lite: "conditional", quickfix: "off" }
    activation: "scope.json or tasks.md references UI files"
  - name: "gbm-visual-design-review"
    mode_policy: { full: "conditional", lite: "conditional", quickfix: "off" }
    activation: "scope.json or tasks.md references UI files"
  - name: "gbm-api-interface-design"
    mode_policy: { full: "conditional", lite: "conditional", quickfix: "off" }
    activation: "tasks.md references API endpoints or contract work"
  - name: "gbm-code-simplification"
    mode_policy: { full: "reference", lite: "reference", quickfix: "off" }
  - name: "gbm-git-workflow"
    mode_policy: { full: "reference", lite: "reference", quickfix: "off" }
  - name: "gbm-performance-optimization"
    mode_policy: { full: "conditional", lite: "conditional", quickfix: "off" }
    activation: "spec.md or plan.md contains performance requirements or SLOs"
scripts:
  sh: .gobuildme/scripts/bash/get-feature-mode.sh
  ps: .gobuildme/scripts/powershell/get-feature-mode.ps1
artifacts:
  - path: "(modified source files)"
    description: "Implementation changes for lite workflow"
  - path: "$FEATURE_DIR/tasks.md"
    description: "Updated tasks with completion status"
  - path: "$FEATURE_DIR/spec.md"
    description: "Lightweight feature spec with summary, changes, and capability impact (written in Step 5a when spec semantics enabled)"
  - path: "$FEATURE_DIR/<delta_dir_name>/<capability>/spec.md"
    description: "Delta spec per affected capability — ADDED/MODIFIED/REMOVED sections (written in Step 5a when spec semantics enabled)"
  - path: "$FEATURE_DIR/validation/implement-quality-review.md"
    description: "Machine-owned implementation quality summary for strict-lite completion validation"
  - path: "$FEATURE_DIR/validation/implement-checker.json"
    description: "Canonical implement completion checker for strict-lite delivery"
  - path: "$FEATURE_DIR/validation/architecture-impact.json"
    description: "Architecture-impact record when implementation introduces architectural signals"
---

## Output Style Requirements (MANDATORY)

- Progress updates as you work through tasks
- Task completion markers: [x] for done, [ ] for pending
- Brief summary of changes per file
- No verbose explanations - just what was done

You are implementing a lite workflow change. Focus on completing the tasks efficiently with good quality.

## Step 0: Track Command Start

1. Track command start:
   - Run `.gobuildme/scripts/bash/get-telemetry-context.sh --track-start --command-name "gbm.lite.implement" --quiet` from repo root.
   - **CRITICAL**: Capture the JSON output and extract the `command_id` field. Store this value - you MUST use it in the final step for track-complete.
   - Example: If output is `{"command_id": "abc-123", ...}`, store `command_id = "abc-123"`
   - Initialize error tracking: `script_errors = []`

## Quality Gates (Strict Lite)

| Gate | Full Workflow | Lite Workflow |
|------|---------------|---------------|
| Linter | Required | Required |
| Type check | Required | Required |
| Tests pass | Required | Required |
| Coverage 85% | Required | Required for equivalent delivery claims |
| TDD strict | Required | Required |
| Documentation | Required | Required when the change impacts contracts, operations, or usage |

## Prerequisites

- `$FEATURE_DIR/plan.md` must exist
- `$FEATURE_DIR/tasks.md` must exist
- `$FEATURE_DIR/mode.yaml` must have `mode: lite`

## Your Task

### Step 1: Verify Mode and Resolve Paths

Run `{SCRIPT} --json` to get mode and all paths. Parse the JSON output:
- `mode` - Workflow mode (must be `lite`)
- `feature_dir` - Resolved feature directory path
- `branch` - Current branch name
- `gbm_root` - GoBuildMe root directory
- `architecture_dirs` - Colon-separated list of architecture directories

If mode is not `lite`, suggest the correct command:
- `full` → `/gbm.implement`
- `quickfix` → `/gbm.quickfix`

Use `feature_dir` from the JSON output for all file operations. This ensures correct path resolution for:
- Epic--slice branches (e.g., `my-epic--my-slice` → `specs/epics/my-epic/my-slice/`)
- Workspace/monorepo environments

### Step 2: Load Context via Skills Registry
   a. Read `$SKILLS_MANIFEST_PATH` (compact registry, <5KB)
   b. **REQUIRED** (load only if they exist):
      - `$CONSTITUTION_PATH` — governance rules
      - `$FEATURE_DIR/request.md` — original user request
      - `$FEATURE_DIR/plan.md` — implementation plan
   c. **ON-DEMAND**: Use `gobuildme harness search "<query>" --feature <name> --json` for additional context
   d. **RULE**: Load ONLY what the current task needs.

### Step 2a: Resolve Persona (advisory)

1. Read `$FEATURE_DIR/persona.yaml` -> `feature_persona` (fallback: `driver`)
2. If not found: read `$GBM_ROOT/.gobuildme/config.yaml` -> `personas.default_persona` (repo-level first)
3. If not found: read `$WORKSPACE_ROOT/.gobuildme/config.yaml` -> `personas.default_persona` (workspace fallback)
4. If no persona resolved: proceed as generalist (no error)

**Persona priorities** (advisory -- shapes implementation focus, not blocking):
- `backend_engineer`: Extra attention to error handling, API contracts, data access patterns
- `frontend_engineer`: Extra attention to component composition, accessibility, state management
- `qa_engineer`: Extra attention to testability, edge case coverage
- `sre`: Extra attention to observability instrumentation, failure handling
- `security_compliance`: Extra attention to input validation, auth checks, data exposure
- Other personas: general awareness of persona-relevant quality concerns

### Step 2b: Spec Semantics Awareness

- System specs exist at `.gobuildme/<canonical_dir>/<capability>/spec.md` — these are living documents.
  (`canonical_dir` = `spec_semantics.canonical_dir` from config.yaml, default: `specs/system`; stored in `$CANONICAL_DIR`)
- Lite workflow generates delta specs **retrospectively** after implementation (Step 5a), based on what was actually changed.
- Keep this in mind while implementing: note which capabilities you touch, so Step 5a can generate accurate delta specs.

### Step 2.4: Challenge the Plan Before Coding

Before touching code, re-read `plan.md`, `tasks.md`, and the relevant spec rows as execution artifacts, not unquestionable truth.

Stop and raise the issue before implementing if any of these are true:
- the task contradicts the plan, spec, or a locked decision
- a planned file, command, dependency, or interface no longer exists
- the task ordering no longer makes sense in the current repo state
- repo drift or newly discovered context would make literal execution of the plan misleading

Do **not** cargo-cult an approved plan when current repo reality disagrees with it.

### Step 2.5: Implementation-Phase Skill Loading

**Always-active skills** — load before starting implementation:

- **`gbm-incremental-implementation`**: Load via `Skill` tool (name: `gbm-incremental-implementation`) or from `$SKILLS_DIR/gbm-incremental-implementation/SKILL.md` / `skills/gbm-incremental-implementation/SKILL.md`. Enforces incremental, commit-per-task discipline.
- **`gbm-tdd-cycle`**: Load via `Skill` tool (name: `gbm-tdd-cycle`) or from `$SKILLS_DIR/gbm-tdd-cycle/SKILL.md` / `skills/gbm-tdd-cycle/SKILL.md`. Enforces Red-Green-Refactor cycle.
- **`gbm-source-driven-development`**: Load via `Skill` tool (name: `gbm-source-driven-development`) or from `$SKILLS_DIR/gbm-source-driven-development/SKILL.md` / `skills/gbm-source-driven-development/SKILL.md`. Validates framework/library API usage against authoritative docs.

**Conditional skills** — activate when applicable:

- **`gbm-frontend-ui-engineering`** (UI files in scope): Component architecture, accessibility, responsive design.
- **`gbm-visual-design-review`** (UI files in scope): Hierarchy, typography, spacing, color coherence, AI-slop detection.
- **`gbm-api-interface-design`** (API work): Contract-first implementation.
- **`gbm-performance-optimization`** (perf requirements): Performance-aware implementation.

**Reference skills**: `gbm-code-simplification` and `gbm-git-workflow` — available for consultation.

If any always-active skill path is missing, block with `❌ <skill> is required. Install/create the skill and re-run /gbm.lite.implement.`

### Step 3: Load Tasks

Read `$FEATURE_DIR/tasks.md` (using `feature_dir` from Step 1) — task checklist to implement.

### Step 4: Implement Tasks

**Per-task context trim (MANDATORY before each task)**:

Before starting each individual task, perform a minimal context reset:
1. Identify the task's scope: target files, relevant AC IDs, and the single plan step it covers.
2. Load ONLY: constitution (already loaded), the specific task description, relevant spec AC(s), and the target file(s) — no sibling-task conversational history.
3. Exclude: other tasks' implementation state, full spec/plan prose, unrelated architecture sections.

This prevents context drift accumulation across multi-task lite flows.

For each task in tasks.md (with per-task context reset above):

1. **Announce task**: "Working on: {task description}"
2. **Scope trim**: identify target files and relevant ACs for this task only
3. **Implement**: Make the necessary code changes
4. **Mark complete**: Update tasks.md with `[x]`
5. **Brief summary**: "Completed: {what was done}"

**Implementation Guidelines**:
- **Reuse-first**: Before creating new code, search the codebase for existing functions/utilities/patterns that solve the problem. Extend existing code rather than duplicating.
- Follow existing code patterns — match naming, error handling, and structural conventions in nearby files
- Add tests for new functionality and meet the same coverage expectations required for equivalent full-mode delivery claims
- Run linter/type-check as you go
- Keep changes focused on the task
- Apply deviation decision matrix (RULE-1/2/3) for unexpected changes

### Step 5: Post-Implementation Checks (Pre-Commit)

After all tasks complete, run **targeted checks** on your working changes (not full test suite):

```bash
# Lint (required)
npm run lint  # or: ruff check . / go vet ./...

# Type check (required)
npm run type-check  # or: mypy . / go build ./...

# Tests - TARGETED ONLY (changed + related files)
# Node.js/Jest:
npx jest --findRelatedTests src/changed-file.ts --passWithNoTests

# Python:
pytest tests/path/to/related/ --maxfail=3 -q

# Go:
go test ./path/to/changed/package/... -count=1
```

**Required to pass before committing**:
- ✅ Tests on changed/related files pass
- ✅ No linter errors
- ✅ No type errors

**Strict-lite rule**:
- Do not treat lite as a license to skip required test, coverage, TDD, or documentation obligations when the same risk would block full mode.
- Fewer commands does not mean weaker delivery truth.

**Note**: `ready-to-push-lite.sh` runs **after commit** during `/gbm.lite.push` (requires clean tree).

**If checks fail - Loop Enforcement (MANDATORY)**:
| Check | Action |
|-------|--------|
| Tests fail | Fix code (prefer implementation fixes; update tests only if tests are wrong), re-run → **DO NOT proceed until passing** |
| Linter errors | Fix code, re-run linter → **DO NOT proceed until clean** |
| Type errors | Fix types, re-run type-check → **DO NOT proceed until passing** |

**CRITICAL**: Do NOT proceed to Steps 5a/5b/6/7/8/9 if any check fails. Loop back and fix until all pass:
1. Identify failing check
2. Fix the issue (prefer implementation fixes; update tests only if tests are demonstrably wrong)
3. Re-run the check
4. If still failing → repeat from step 2
5. Only proceed to Step 5a when ALL checks pass

### Step 5a: Generate Delta Specs (Spec Semantics)

Generate delta specs retrospectively based on what you implemented.

Unlike the full workflow (where `/gbm.specify` generates delta specs prospectively from the specification), lite workflow generates them after implementation based on actual changes:

1. **Determine if behavioral change occurred**: Did the implementation change behavior visible to callers or users?
   - **Purely internal refactor** (no behavioral change): Skip delta spec creation. Log: "No behavioral changes — delta specs not generated." → Jump directly to item 5 (spec.md).
   - **Behavioral change or new functionality**: Continue to item 2.

2. **Identify affected capabilities**: Review your changes and map modified files to system capabilities.
   - Resolve `$CANONICAL_DIR`: read `spec_semantics.canonical_dir` from `$GBM_ROOT/.gobuildme/config.yaml` (default: `specs/system`)
   - Resolve `$DELTA_DIR_NAME`: read `spec_semantics.delta_dir_name` from `$GBM_ROOT/.gobuildme/config.yaml` (default: `delta-specs`)
   - Check `.gobuildme/$CANONICAL_DIR/` for existing capability specs
   - A capability is a named area of system behavior (e.g., `user-auth`, `payment-processing`, `search`)
   - Files in the same domain typically map to the same capability

3. **For each affected capability**, create `$FEATURE_DIR/$DELTA_DIR_NAME/<capability>/spec.md`
   (`DELTA_DIR_NAME` comes from `spec_semantics.delta_dir_name` in config.yaml; default: `delta-specs`):
   - **Capability has a system spec** → use `## MODIFIED Requirements` for changed requirements, `## ADDED Requirements` for new requirements
   - **Capability has no system spec** → use `## ADDED Requirements` for all requirements (new capability being defined)
   - **Capability was removed** → use `## REMOVED Requirements`
   - **Capability was renamed** → use `## RENAMED Requirements`

   ```markdown
   # Delta Spec: <capability>

   ## MODIFIED Requirements

   ### Requirement: <Requirement Name>
   The system SHALL <describe the updated required behavior>.

   #### Scenario: <Scenario Name>
   - **GIVEN** <precondition>
   - **WHEN** <action that changed>
   - **THEN** <new expected outcome (updated behavior)>

   ## ADDED Requirements

   ### Requirement: <New Requirement Name>
   The system SHALL <describe the new required behavior>.

   #### Scenario: <Scenario Name>
   - **GIVEN** <precondition>
   - **WHEN** <action>
   - **THEN** <expected outcome>

   ## REMOVED Requirements

   ### Requirement: <Removed Requirement Name>

   ## RENAMED Requirements

   ### Requirement: <Old Name> → <New Name>
   ```

4. **Validate and align delta specs** (only if delta specs were created in item 3):
   ```bash
   gobuildme harness spec-validate <feature> --phase implement
   gobuildme harness spec-consistency <feature> --phase implement
   ```
   - `spec-validate` checks delta format; `spec-consistency` checks AC/delta alignment.
   - In `warn` mode (default): issues are warnings; note and proceed.
   - In `block` mode: fix format or consistency issues before proceeding.

5. **Update `$FEATURE_DIR/spec.md`** (always — regardless of whether delta specs were generated):

   `spec.md` was created prospectively by `/gbm.lite.request` and enriched by `/gbm.lite.plan`. Now update it retrospectively with what was actually implemented — do NOT rewrite from scratch.

   **Changes to make**:
   - Replace `## Acceptance Criteria` with `## Acceptance Criteria (Verified)`: convert each AC to a table row marking it ✅ Implemented (or ❌ Not implemented with reason if anything was deferred)
   - Add `## Summary` section (2-3 sentences: what was implemented and why, derived from request.md and plan.md) — insert after the frontmatter heading
   - Add `## Changes Made` section — list key behavioral changes (not implementation details)
   - Update `## Capabilities Affected` or add it if missing — list each capability and operation (e.g., `calculator-core`: ADDED)
   - **Preserve**: frontmatter (`description`, `metadata`, `artifact_type`, `spec_semantics`), `## Capability Area`, `## Non-Goals`

   The final spec.md should read as a complete record: what was intended (from request) → what was planned → what was verified.

### Step 5b: Architecture Documentation Update (Post-Implementation)

After implementation, scan for architectural signals and **automatically run `/gbm.architecture`** when major changes are detected. The `architecture_gate_mode` controls push-time blocking only — it does not gate this step.

**Phase 1 — Scan for architectural signals** (always runs):

Review your git diff and `$FEATURE_DIR/plan.md` for:
- New or modified API endpoints (new routes, changed request/response contracts)
- New or modified data models or schemas (entities, migrations, ORM models)
- New service or integration boundaries (new dependencies, third-party integrations, changed interfaces)
- New infrastructure or configuration (environment variables, feature flags, auth, caching strategy)
- New cross-cutting patterns (middleware, error handling, shared utilities used broadly)

**If NO architectural signals found**: Print `ℹ️  No architectural signals — architecture docs unchanged.` Continue to Step 6.

**If architectural signals found**: Run `/gbm.architecture` now (inline, before committing) to update the architecture documentation. Include the updated architecture files in your commit alongside the implementation. After `/gbm.architecture` completes, continue to Step 6.

**If `/gbm.architecture` fails or is unavailable**:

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

- `off` or `warn`: Print `⚠️  Architecture docs not updated — run /gbm.architecture manually before the next feature.` Continue to Step 6.
- `block`: Print `⚠️  Architecture docs not updated — fix /gbm.architecture before push (/gbm.lite.push will block when architecture_gate_mode=block).` Continue to Step 6.

**Strict-lite architecture rule**: this step may remain non-blocking during implementation, but if architectural signals are detected you MUST emit `validation/architecture-impact.json` and treat missing architecture follow-through as a real late-phase blocker, not advisory narration.

### Step 6: Self-Review

Quickly review your changes:
- [ ] Changes match the plan
- [ ] No debugging code left in
- [ ] Tests cover new functionality
- [ ] Code follows existing patterns

Before leaving this step, refresh the canonical implement completion bundle:
- Write `validation/implement-quality-review.md` summarizing the final implementation, checks run, and remaining warnings.
- Write `validation/implement-checker.json` with the actual owning command (`/gbm.lite.implement`), task counts, quality-review artifact hash, and architecture-impact status.
- If Step 5b detected architectural signals, write `validation/architecture-impact.json`; if no signals were found, record `architecture_impact: none` in the checker.
- Strict lite uses the same machine-owned completion truth as full mode; do not claim implementation completion without these artifacts.

### Step 7: Update Tasks with Results

Update `$FEATURE_DIR/tasks.md` to mark all tasks complete:

```markdown
# Tasks: {feature-name}

- [x] {Task 1: specific action}
- [x] {Task 2: specific action}
- [x] {Task 3: specific action}
- [x] Run tests and fix any failures
- [x] Self-review changes
```

### Step 8: Display Completion Summary

```
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
✅ Lite Implementation Complete
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

Tasks completed: {N}/{N}
Files changed:   {N}
Tests:           ✅ Passing

Quality checks:
  Linter:        ✅ Passed
  Type check:    ✅ Passed
  Tests:         ✅ Passed

Spec semantics:  {one of:
  "✅ spec.md written, {N} delta spec(s) generated" — if delta specs created
  "✅ spec.md written, no delta specs (internal change)" — if no delta specs
}

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
📋 Next Steps
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

1. Review changes: git diff
2. Commit: git add . && git commit -m "{message}"
3. Push: /gbm.lite.push

⚠️  Running /gbm.lite.push = approval of implementation.
```

## Scope Exceeded During Implementation

If you discover the change is larger than expected:

```
⚠️  Implementation exceeds lite limits

Files changed: {N} (limit: 5)
Lines changed: ~{N} (limit: 500)

Options:
  A. Complete current changes, note scope in PR
  B. Split into multiple lite PRs
  C. Escalate to full workflow

Continuing with current changes. Consider noting scope deviation in PR description.
```

## Error Handling

- **Plan missing**: "Run `/gbm.lite.plan` first"
- **Tasks missing**: "Run `/gbm.lite.plan` first"
- **Tests failing**: Fix code (prefer implementation fixes; update tests only if tests are wrong), re-run tests, **loop until passing**
- **Linter errors**: Fix code issues, re-run linter, **loop until clean**
- **Type errors**: Fix type issues, re-run type-check, **loop until passing**

### Loop Enforcement Rules

**❌ NEVER**:
- Proceed to Steps 5a/5b/6/7/8 with failing checks
- Mark tasks complete when checks fail
- Ask user "Should I continue?" when tests fail
- Suggest `/gbm.lite.push` with failing checks

**✅ ALWAYS**:
- Fix code when tests fail (prefer implementation fixes; update tests only if demonstrably wrong)
- Re-run failed checks after fixes
- Loop until ALL checks pass
- Only proceed to Step 5a when Step 5 checks all pass
- Keep the feature-owned question window closed. Failing checks are fixed or escalated through canonical remediation; they do not reopen a user interview.

## Step 9: Track Command Complete

- **CRITICAL**: Use the EXACT `command_id` value you captured in Step 0. Do NOT use a placeholder or fake UUID.
- Prepare results JSON: `{"feature_dir": "<feature_dir>", "tasks_completed": <N>, "files_changed": <N>, "lint_passed": true, "type_check_passed": true, "tests_passed": true}`
- Run `.gobuildme/scripts/bash/post-command-hook.sh --command "gbm.lite.implement" --status "success" --command-id "$command_id" --feature-dir "$FEATURE_DIR" --results "$results_json" --quiet`.
- If an error occurred during execution, use `--status "failure"` and add `--error "$error_msg"`.
