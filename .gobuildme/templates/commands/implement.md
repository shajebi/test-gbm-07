---
description: "Execute the implementation plan by processing and executing all tasks defined in tasks.md. Updates tasks.md to mark implementation tasks (Phases 2-7) as complete."
skills:
  - name: "gbm-incremental-implementation"
    mode_policy: { full: "required", lite: "off", quickfix: "off" }
  - name: "gbm-tdd-cycle"
    mode_policy: { full: "required", lite: "off", quickfix: "off" }
  - name: "gbm-source-driven-development"
    mode_policy: { full: "required", lite: "off", quickfix: "off" }
  - name: "gbm-frontend-ui-engineering"
    mode_policy: { full: "conditional", lite: "off", quickfix: "off" }
    activation: "scope.json or tasks.md references UI files (*.tsx, *.jsx, *.vue, *.svelte, *.html, *.css)"
  - name: "gbm-visual-design-review"
    mode_policy: { full: "conditional", lite: "off", quickfix: "off" }
    activation: "scope.json or tasks.md references UI files"
  - name: "gbm-api-interface-design"
    mode_policy: { full: "conditional", lite: "off", quickfix: "off" }
    activation: "tasks.md references API endpoints or contract work"
  - name: "gbm-code-simplification"
    mode_policy: { full: "reference", lite: "off", quickfix: "off" }
  - name: "gbm-git-workflow"
    mode_policy: { full: "reference", lite: "off", quickfix: "off" }
  - name: "gbm-performance-optimization"
    mode_policy: { full: "conditional", lite: "off", quickfix: "off" }
    activation: "spec.md or plan.md contains performance requirements or SLOs"
scripts:
  sh: scripts/bash/check-prerequisites.sh --json --require-tasks --include-tasks --require-runtime-ready
  ps: scripts/powershell/check-prerequisites.ps1 -Json -RequireTasks -IncludeTasks -RequireRuntimeReady
artifacts:
  - path: "$FEATURE_DIR/validation/implement-quality-review.md"
    description: "Bounded code-quality and simplification review completed during implement"
  - path: "$FEATURE_DIR/validation/implement-skill-selection.json"
    description: "Deterministic implement-stage skill selection artifact for the current feature state"
  - path: "$FEATURE_DIR/validation/implement-skills.json"
    description: "Machine-readable receipts for implement-stage skill execution"
  - path: "$FEATURE_DIR/validation/implement-checker.json"
    description: "Machine-readable implement completion contract bound to the exact git/artifact state it certifies"
  - path: "$FEATURE_DIR/validation/architecture-impact.json"
    description: "Architecture impact signal for downstream verify/review when implementation touched architectural surfaces"
  - path: ".docs/implementations/<feature>/implementation-summary.md"
    description: "Concise implementation documentation with change summary, design decisions, and deployment notes"
  - path: "$FEATURE_DIR/tasks.md"
    description: "Updated task breakdown with completion markers ([x]) for all implemented tasks"
  - path: "$FEATURE_DIR/logs/implementation-details.md"
    description: "Full implementation details: verbose logs, complete diffs, raw command output (Tier 2 detail artifact)"
---

<!-- Workspace overlay: If MODE from preflight context is workspace or monorepo,
     and templates/workspace-partials/implement.md exists, include its content. -->
## Output Style Requirements (MANDATORY)

**Code Output**:
- Max 1 comment per 10 lines of code - prefer self-documenting names
- No "obvious" comments (e.g., `// increment counter` for `counter++`)
- No redundant docstrings that repeat function signatures
- No boilerplate scaffolding unless required by framework
- Minimal viable implementation - avoid over-engineering

**Documentation Output**:
- 3-5 bullets per section (more only if gates require)
- One-sentence section intros - no multi-paragraph preambles
- Tables over prose for comparisons and options
- Action-first language ("Run X" not "You should run X")
- No restating instructions or motivational language

**Implementation Summary**:
- Brief descriptions (1-2 sentences per item)
- File changes as table, not prose
- Design decisions: state decision and rationale only
- Deployment notes: actionable steps only

**Two-Tier Output Enforcement (Issue #51)**:
- **Progress summary first**: "X/Y tasks complete" or "Phase N: status" before any details
- Do NOT paste raw logs, full diffs, or verbose command output to CLI
- Write verbose details to: `$FEATURE_DIR/logs/implementation-details.md`
- CLI shows: progress summary + task table + "Full details: `<path>`"
- Max 5 items per list; if more → "See `$FEATURE_DIR/logs/implementation-details.md` for N more"
- Max 30 lines inline code; longer → write to file and reference path
## Artifact Locations

- `$FEATURE_DIR/tasks.md` — internal task tracking (updated inline throughout)
- `.docs/implementations/<feature>/implementation-summary.md` — public-facing summary for PR/release notes
- `$FEATURE_DIR/logs/implementation-details.md` — verbose logs, diffs, raw output (Tier 2)

For style guidance: `.gobuildme/templates/_concise-style.md`
---
## Helper Surfaces

- `runtime-preflight.py` owns evidence-backed resource checks; do not stop for "missing runtime/resources" until it has actually reported the blocker.
- `sync-dev-environment.sh` / `.ps1` owns project-level runtime/tooling policy updates when implementation reality forces a real decision change.
- `guard-protected-branch.sh` / `.ps1` is the first hard branch-boundary surface in the full workflow.
- `gobuildme harness write-stage-checker implement --feature-dir "$FEATURE_DIR" --json` remains the canonical implement checker writer.
- For repo-local execution, prefer:
  - Bash: `.gobuildme/scripts/bash/gbm-harness.sh write-stage-checker implement --feature-dir "$FEATURE_DIR" --json`
  - PowerShell: `.gobuildme/scripts/powershell/gbm-harness.ps1 write-stage-checker implement --feature-dir "$FEATURE_DIR" --json`
## Context Load Summary (print at command start)

```json
{
  "command": "/gbm.implement",
  "strategy": "selective_load",
  "loaded": {
    "artifacts": [
      "constitution",
      "spec.md",
      "plan.md",
      "decisions.md",
      "tasks.md",
      "scope.json",
      "architecture (if available)",
      "project-context.md (if present)"
    ],
    "skills": []
  },
  "omitted": ["patterns (consumed by spec/plan phase)"]
}
```
## Context Pressure Monitor (non-blocking)

This is a long-running command. Monitor remaining context budget and act proactively:

| Threshold | Remaining context | Action |
|---|---|---|
| ⚠️ Warning | ≤35% | Wrap up current task, commit in-progress work, update `gbm-progress.txt` |
| 🔴 Critical | ≤25% | Persist progress, compact context, and keep going when autonomous-mode continuation is allowed. Only stop when a real blocker exists or the active surface cannot continue in the same turn. |

**At critical threshold**, emit:
```
⚠️ Context critical (≤25% remaining). Progress checkpoint written.
Autonomous mode: continue in this same turn after compaction if no true blocker class or gate failure exists.
Human-in-the-loop mode: stop only after writing the explicit resume point.
Resume point: /gbm.implement — next task: <task-id> (<task-description>)
Progress saved: $FEATURE_DIR/verification/gbm-progress.txt
```
Debounce: do not repeat warning within 5 consecutive tool calls.
---
## Step 0: Orientation (MANDATORY — DO THIS FIRST)

Before ANY work, establish context:

```bash
# Resume from previous session — progress notes are the source of truth
cat "$FEATURE_DIR/verification/gbm-progress.txt" 2>/dev/null || echo "No progress file yet"

# Load task status and count incomplete items
head -80 "$FEATURE_DIR/tasks.md" 2>/dev/null || echo "No tasks.md yet"
grep -c "^\- \[ \]" "$FEATURE_DIR/tasks.md" 2>/dev/null || echo "0"

# Recent git history
git log --oneline -10 2>/dev/null || true
```

**DO NOT proceed until you understand**: what was done, what's next, any blockers.

**If progress notes exist**: Resume from where the previous session left off.
**If no progress notes**: First session — proceed normally and create progress notes at session end.

**If re-running after a blocked review**:
- Load `$FEATURE_DIR/verification/review-diagnosis.md` (if it exists) — contains root-cause analysis from `/gbm.review`
- Load `$FEATURE_DIR/verification/test-session.json` (if it exists) — read `gap_ledger` entries where `root_cause` is set; these are the exact repair targets
- Fix exactly the diagnosed gaps, not the symptoms. Do not re-derive root causes already captured.
---
## Step 0.1: Feature Focus (MANDATORY — After Orientation)

**CRITICAL**: ONE feature per session. No switching without explicit user request.

1. Identify current feature from command context or progress notes
2. Confirm scope: read `$FEATURE_DIR/request.md` + `tasks.md`, count remaining: `grep -c "^- \[ \]" "$FEATURE_DIR/tasks.md"`
3. Issues in other features → document only, do not fix
---
## Step 0.2: Branch Guard (MANDATORY — Before Any Commits)

Run ONCE at session start — BLOCKS commits to protected branches (main, master, develop, etc.):

| Platform | Command |
|---|---|
| Bash | `.gobuildme/scripts/bash/guard-protected-branch.sh` |
| PowerShell | `.gobuildme/scripts/powershell/guard-protected-branch.ps1` |
| Inline (bash) | `.gobuildme/scripts/bash/guard-protected-branch.sh --quiet \|\| exit 1` |
| Inline (PS) | `.gobuildme/scripts/powershell/guard-protected-branch.ps1 -Quiet; if ($LASTEXITCODE -ne 0) { exit 1 }` |

**If fails**: Create feature branch (`git checkout -b <feature-name>`) before proceeding.
In autonomous mode, protected `main`/`master`/`develop` at implement entry is a branch-preparation task, not a user checkpoint. Create or switch to the feature branch derived from `$FEATURE_DIR`/locked request metadata and continue; do **not** ask for confirmation solely because source files, tests, migrations, Docker/Makefile, or docs will be written.
---
## Step 0.3: Attribution Trailers (Automatic for GBM Commands)

GBM commits auto-include trailers: `GoBuildMe-assisted: true`, `GoBuildMe-version: <ver>`, `GoBuildMe-command: workspace-commit`.

For manual commits, add trailers: `GoBuildMe-assisted: true` + `GoBuildMe-version: $(gobuildme --version | head -1 | awk '{print $3}')` + `GoBuildMe-command: manual-implement`.

Query: `git log --grep="GoBuildMe-assisted"` | Disable: `"attribution": {"enabled": false}` in `.gobuildme/manifest.json`.
---
## Step 0.5: Smoke Test (MANDATORY — Before Starting Work)

Run project tests to catch regressions before starting new work:

```bash
source "$REPO_ROOT/.gobuildme/scripts/bash/common.sh" 2>/dev/null || true
DEV_ENV_PATH=$(get_dev_environment_path 2>/dev/null || echo "$REPO_ROOT/.gobuildme/policies/dev-environment.md")
[ -f "$DEV_ENV_PATH" ] && sed -n '1,80p' "$DEV_ENV_PATH" 2>/dev/null || true

TEST_CMD=""
if [ -f "$DEV_ENV_PATH" ]; then
  TEST_CMD=$(grep -A 12 "## How to Run" "$DEV_ENV_PATH" 2>/dev/null | \
             grep -E "^[[:space:]]*(npm test|pytest|make test|go test)" | \
             head -1 | sed 's/^[[:space:]]*//')
fi

# Auto-detect and run tests
if [ -n "$TEST_CMD" ]; then eval "$TEST_CMD" 2>/dev/null
elif [ -f "$REPO_ROOT/package.json" ]; then npm test --passWithNoTests 2>/dev/null
elif [ -f "$REPO_ROOT/pyproject.toml" ]; then pytest --co -q 2>/dev/null
elif [ -f "$REPO_ROOT/Makefile" ] && grep -q "^test:" "$REPO_ROOT/Makefile"; then make test 2>/dev/null
else echo "No standard test command detected"; fi
```

| Result | Action |
|---|---|
| Tests FAIL | DO NOT proceed. Fix regression first, document in progress notes |
| Tests PASS | Proceed with implementation |
---

The user input can be provided directly by the agent or as a command argument - you **MUST** consider it before proceeding with the prompt (if not empty).

User input:

$ARGUMENTS

**Script Output Variables**: The `{SCRIPT}` output above provides key paths. Parse and use these values:
- `FEATURE_DIR` - Feature directory path (e.g., `.gobuildme/specs/<feature>/` or `.gobuildme/specs/epics/<epic>/<slice>/`)
- `AVAILABLE_DOCS` - List of available documentation files in the feature directory

1. Track command start:
   - Run `.gobuildme/scripts/bash/get-telemetry-context.sh --track-start --command-name "gbm.implement" --feature-dir "$FEATURE_DIR" --parameters "$(.gobuildme/scripts/bash/build-telemetry-parameters.sh "$ARGUMENTS")" --quiet` from repo root.
   - **CRITICAL**: Capture the JSON output and extract the `command_id` field. Store this value - you MUST use it in the final step for track-complete.
   - Example: If output is `{"command_id": "abc-123", ...}`, store `command_id = "abc-123"`
   - Initialize error tracking: `script_errors = []`

2. **Load Persona Configuration** (with Participants Support):

   - Read `$FEATURE_DIR/persona.yaml` → extract `feature_persona` (driver) + `participants` list
   - Fallback: `$GBM_ROOT/.gobuildme/config.yaml` → `$WORKSPACE_ROOT/.gobuildme/config.yaml`
   - Active personas = [driver] + participants (if empty → driver only)
   - Include `templates/personas/partials/<persona_id>/implement.md` for each active persona (if exists)
   - Missing participant → skip with warning | Missing driver → fallback to default | No valid personas → generalist
   - Note: Implementation doesn't merge required_sections/quality_gates (enforced in /gbm.review and /gbm.push)

3. Run `{SCRIPT}` from repo root and parse FEATURE_DIR and AVAILABLE_DOCS list. All paths must be absolute.
   - For single quotes in args like "I'm Groot", use escape syntax: e.g 'I'\''m Groot' (or double-quote if possible: "I'm Groot").

4. **Prerequisite Validation** (MANDATORY - BLOCKING):

   | Artifact | Check | Missing Action |
   |---|---|---|
   | `$FEATURE_DIR/tasks.md` | Exists and non-empty | **BLOCK**: "Run `/gbm.tasks` first" |
   | `$FEATURE_DIR/plan.md` | Exists and non-empty | **BLOCK**: "Run `/gbm.plan` first" |
   | Phase 1 Analysis (A1-A3) | Marked `[x]` in tasks.md | **WARN**: Recommend `/gbm.analyze`; user may override |
   | Task quality | Has file paths, specific descriptions, [P] markers | **WARN**: Consider regenerating with `/gbm.tasks` |
   | Runtime preflight | `validation/runtime-preflight.json` reports `status=ready` | **BLOCK** only when the checked preflight found real missing resources |

   All blocking checks pass → Proceed to Context Loading.
   - If runtime hints are only speculative or unchecked, they are **not** a valid stop reason. Re-run the shared runtime preflight and continue unless it reports concrete blockers.
   - **Autonomous resource remediation rule**: Autonomous mode means continue until the feature is verified, reviewed, pushed, and a PR is opened. `/gbm.implement` is not a human-review checkpoint.
   - Do **not** stop for missing `node_modules`, package-manager installs, browser binaries, local database containers, migrations, executable bits, `.env` files, generated local secrets, or test-only environment values. Bootstrap them and continue; if `.env.example` exists, create/use local-only values, generate secrets such as `STUDIO_SECRET`, `SESSION_SECRET`, or `JWT_SECRET`, and use local container URLs such as `DATABASE_URL`.
   - Missing paid/live external credentials (for example `OPENAI_API_KEY`) do **not** block automated implementation tests when production code uses the real SDK/integration path. Use fixture/route-interception/test-double coverage at the external-service boundary, and treat blockers as valid only after self-service remediation is exhausted and the remaining item truly requires operator action.

5. **Load Context via Skills Registry**:
   a. Read `$SKILLS_MANIFEST_PATH` (compact registry, <5KB)
   b. **REQUIRED** (load only if they exist):
      - `$CONSTITUTION_PATH` — governance rules (NON-NEGOTIABLE)
      - `$FEATURE_DIR/tasks.md` — complete task list and execution plan
      - `$FEATURE_DIR/plan.md` — tech stack, architecture, and file structure
      - `$FEATURE_DIR/spec.md` — feature specification with requirements
      - `$FEATURE_DIR/request.md` — original user request (for context)
   c. **ON-DEMAND** (check registry `.exists` before loading):
      - Architecture → check `gobuildme-architecture` skill, load specific file needed
      - Entities → check `gobuildme-feature-specs` for `data-model.md`
      - Persona guidance → load active persona YAML from `gobuildme-personas`
      - Project context → load `.gobuildme/memory/project-context.md` if present (active epics, tech debt, live integration constraints)
      - Decisions → load `$FEATURE_DIR/decisions.md` if present; every `status: locked` record is a non-negotiable implementation constraint
      - Development environment → load `.gobuildme/policies/dev-environment.md` if present; use it as the primary source for install/run/test/build commands (constitution is fallback only)
   d. **SEARCH**: `gobuildme harness search "<query>" --feature <name> --json`
   e. **RULE**: Load ONLY what the current task needs. Never eagerly load all available artifacts.

   **f. Context Load Confirmation** (print after loading — MANDATORY):

   Print actual resolved absolute paths (not static template) for: constitution, dev-environment.md, tasks.md, spec.md, plan.md, architecture, patterns.md, decisions.md, project-context, gbm-progress. Format: `<name>: <path or "not found — skipped">`. End with `Strategy: selective_load`.

   **Locked decision guardrail**:
   - If `$FEATURE_DIR/decisions.md` exists, extract all `status: locked` records before editing code.
   - If any task, command choice, file layout, dependency choice, or implementation approach would violate a locked decision: **STOP** with the concrete remediation path (`/gbm.iterate`, `/gbm.plan`, or explicit user reopen outside the phase). Do not silently work around or reinterpret locked decisions, and do not open an ad-hoc user interview from `/gbm.implement`.

   **Architecture** (MANDATORY for existing codebases):
   - Load via `gobuildme-architecture` skill in registry → `gobuildme harness search "architecture" --json`
   - Root resolution: `get_architecture_dirs()` (module → workspace root)
   - **BLOCKING** if codebase exists but no architecture → "Run `/gbm.architecture` first."
   - **Skip** for new/empty projects with no existing source code.

5.25. **Challenge the Plan Before Coding** (MANDATORY):

- Re-read `plan.md`, `tasks.md`, `spec.md`, and any `status: locked` decisions as execution artifacts, not infallible truth.
- Before the first code edit, stop and raise the issue if any of these are true:
  - a task contradicts `spec.md`, `plan.md`, or a locked decision
  - planned files, commands, dependencies, or interfaces no longer exist in the repo
  - task ordering is impossible or unsafe given the current codebase state
  - repo drift or newly discovered context would make literal execution of the plan misleading
- Minor clarifications that do not change feature intent may be noted in progress output and implementation can continue.
- Do **not** cargo-cult an approved plan when current repo reality disagrees with it.

5.5. **Implementation-Phase Skill Loading** (MANDATORY):

**Always-active skills** — load these before starting implementation:

- **`gbm-incremental-implementation`**: Load via `Skill` tool (name: `gbm-incremental-implementation`) or from `$SKILLS_DIR/gbm-incremental-implementation/SKILL.md` / `skills/gbm-incremental-implementation/SKILL.md`. Enforces incremental, commit-per-task implementation discipline. Required in full mode.
- **`gbm-tdd-cycle`**: Load via `Skill` tool (name: `gbm-tdd-cycle`) or from `$SKILLS_DIR/gbm-tdd-cycle/SKILL.md` / `skills/gbm-tdd-cycle/SKILL.md`. Enforces Red-Green-Refactor cycle for every task. Required in full mode.
- **`gbm-source-driven-development`**: Load via `Skill` tool (name: `gbm-source-driven-development`) or from `$SKILLS_DIR/gbm-source-driven-development/SKILL.md` / `skills/gbm-source-driven-development/SKILL.md`. Ensures framework and library API usage is validated against authoritative documentation. Required in full mode.

**Conditional skills** — check scope and activate when applicable:

- **`gbm-frontend-ui-engineering`** (conditional: UI files in scope): If `scope.json` or `tasks.md` references UI files (`.tsx`, `.jsx`, `.vue`, `.svelte`, `.html`, `.css`), load via `Skill` tool (name: `gbm-frontend-ui-engineering`). Covers component architecture, accessibility, responsive design.
- **`gbm-visual-design-review`** (conditional: UI files in scope): If UI files are in scope, load via `Skill` tool (name: `gbm-visual-design-review`). Checks hierarchy/composition, typography, spacing, color coherence, and AI-slop detection for UI implementations.
- **`gbm-api-interface-design`** (conditional: API work): If tasks reference API endpoints or contract implementation, load via `Skill` tool (name: `gbm-api-interface-design`). Ensures contract-first implementation.
- **`gbm-performance-optimization`** (conditional: perf requirements): If `spec.md` or `plan.md` contains performance requirements or SLOs, load via `Skill` tool (name: `gbm-performance-optimization`). Guides performance-aware implementation.

**Reference skills** — available for consultation during implementation:

- **`gbm-code-simplification`**: Reference skill for code simplification and complexity reduction. Consult when implementation feels over-engineered.
- **`gbm-git-workflow`**: Reference skill for atomic commit discipline, branch hygiene, and delivery practices.

If any always-active skill path is missing in full mode, block with `❌ <skill> is required in full mode. Install/create the skill and re-run /gbm.implement.`

6. Parse tasks.md structure and extract:
   - **Task phases**: Setup, Tests, Core, Integration, Polish
   - **Task dependencies**: Sequential vs parallel execution rules
   - **Task details**: ID, description, file paths, parallel markers [P]
   - **Execution flow**: Order and dependency requirements

   **Parallel Execution with [P] markers**:
   - Run `gobuildme harness next-batch <feature>` to get current batch
   - If `is_parallel: true`: first record the batch with `gobuildme harness pending-batch-start <feature> --batch-id <batch_id> --task-id <task_id>...`
   - Then prepare each task with `gobuildme harness dispatch-task <feature> <task_id> --run-id <rNN> --json`
     - This generates task scope slice + worktree + context paths in one step
     - Use `task_branch`, `worktree_path`, and `task_scope_path` from JSON output
     - Execute each task in its own worktree/session context
   - If `is_parallel: false`: execute strictly in order
   - [P] tasks don't wait for each other; failures don't block siblings

   ### Parallel Batch Execution (Agent-Specific)

   Check `$SKILLS_MANIFEST_PATH` → `agent_capabilities` to determine strategy. All agents: first run `gobuildme harness dispatch-task <feature> <task_id> --run-id <rNN> --json`, use `worktree_path` + `task_scope_path` + `context_paths` from output. Results go to `$FEATURE_DIR/verification/task-results/<task_id>-<run_id>.json`.

   | Agent Capability | Agents | Dispatch Method | Notes |
   |---|---|---|---|
   | `parallel_execution: true` | Claude Code, Auggie | Claude: Task tool sub-agents; Auggie: `/agents` command | Max workers: min(`max_parallel_tasks`, `GOBUILDME_MAX_WORKERS`, 4). Sub-agents load only minimal files via `gobuildme harness search`. Auggie fallback: sequential if `/agents` unavailable |
   | `manual_parallel: true` | Cursor | Background Agents (Ctrl+E) | Manual setup; monitor at cursor.com/agents. Sequential fallback available |
   | Neither | All others | Sequential in listed order | — |

   **Autonomous-mode ownership rule**:
   - Do **not** end in “I launched background agents and now I’ll wait.”
   - If you cannot safely own detached/background work to completion in the current session, choose sequential execution before dispatch.
   - In Claude autonomous flows, prefer blocking subagents or same-session result collection over detached waiting.
   - If a pending batch already exists, check `gobuildme harness pending-batch-status <feature> --json`; when it is ready, run `gobuildme harness integrate-results <feature>` and `gobuildme harness pending-batch-clear <feature>` before continuing `/gbm.implement`.

   ### After Parallel Batch Completes

   Run `gobuildme harness integrate-results {FEATURE_NAME}` to:
   1. Read all sub-agent result files
   2. Check for file modification conflicts (STOP if any found)
   3. Update tasks.md checkboxes (`[ ]` → `[x]`) for successful tasks
   4. Merge verification updates into verification-matrix.json
   5. Update verification_evidence for passed ACs
   6. Clear runtime batch state with `gobuildme harness pending-batch-clear {FEATURE_NAME}`

   ### Sub-Agent Result Format

   Each sub-agent writes JSON to `$FEATURE_DIR/verification/task-results/<task_id>-<run_id>.json` with fields: `version` (1.0), `batch_id`, `task_id`, `run_id`, `status` (success|failure), `started_at`/`completed_at` (ISO-8601), `artifacts_created`/`artifacts_modified` (file paths), `test_results` ({total, passed, failed, phase: RED|GREEN}), `verification_updates` ([{id, passes, verification_evidence}]), `output_summary`, `errors`, `context_for_parent`.

6a. **Verify Ignore Files** (MANDATORY):
   Run `.gobuildme/scripts/bash/verify-ignore-files.sh` (or PowerShell equivalent) to auto-detect technologies and create missing ignore files. Never overwrites existing files. Manual override if detection is incorrect.
---
## Step 0.6: Repository/Scope Guardrails (workspace-aware)

1. Workspace + cross-repo epic: run from slice repo, never workspace root
2. Cadence: `ONE TASK → VERIFY → COMMIT → NEXT TASK`
3. Scope enforcement: prefer `$FEATURE_DIR/scope.json` (`allowed_files`, `allowed_patterns`, `excludes`); fallback to paths in `tasks.md`/`plan.md`
4. Before each commit: `git diff --staged --name-only` — out-of-scope files → stop, unstage, update scope or defer
5. Never batch unrelated tasks; never expand scope silently

Pre-commit helper (when `scope.json` exists):
```bash
SCOPE_JSON="$FEATURE_DIR/scope.json"
if [ -f "$SCOPE_JSON" ] && command -v python3 >/dev/null 2>&1; then
  python3 - <<'PY'
import json, os, subprocess, sys
from pathlib import Path
scope = json.loads(Path(os.environ["SCOPE_JSON"]).read_text())
allowed = set(scope.get("allowed_files", []))
patterns = scope.get("allowed_patterns", [])
excludes = scope.get("excludes", [])
def ok(p: str) -> bool:
    path = Path(p)
    if any(path.match(e) for e in excludes):
        return False
    return p in allowed or any(path.match(a) for a in patterns)
staged = [p for p in subprocess.check_output(["git","diff","--staged","--name-only"], text=True).splitlines() if p]
bad = [p for p in staged if not ok(p)]
if bad:
    print("❌ Out-of-scope files:")
    for path in bad:
        print(f"  - {path}")
    sys.exit(1)
print(f"✅ {len(staged)} staged files are in scope")
PY
fi
```
---
## Implementation Deviation Decision Matrix

When encountering unexpected situations (missing import, scope gap, new dependency), apply:

| Rule | Trigger | Action | Logging |
|---|---|---|---|
| **RULE-1: Auto-Fix** | Missing import/typo/build-harness issue, `__init__.py`, test harness error — no contract change | Fix without asking | `[auto-fix] <desc>` in gbm-progress.txt |
| **RULE-2: Bounded Auto-Add** | Implied sub-task for existing AC, ≤30 LoC, no new dependency/scope/API change | Fix without asking, annotate | `[auto-added] <rationale>` in tasks.md + `[auto-add] <desc>` in gbm-progress.txt |
| **RULE-3: Canonical Remediation** | New external dependency, schema/API contract change, security/compliance decision, pattern shift from patterns.md/grounding-context.md, scope expansion beyond scope.json, new utility when existing one could extend | **Stop and route to the canonical remediation command** (`/gbm.iterate`, `/gbm.plan`, `/gbm.request`, or explicit human-action blocker) instead of opening a late feature question | `[deviation-rerouted] <decision> — owner: agent` in gbm-progress.txt |
### RULE-4 — Reuse-First Check (per task, before writing new code)
1. Search existing code for functions/classes solving this or a close variant
2. Check `patterns.md` reuse section + architecture docs (`grounding-context.md`, `architecture-summary.md`)
3. Reuse candidate at ≥70% fit → extend/adapt instead of new code
4. New code despite alternatives → document as `[deviation-justified]` in tasks.md
5. Monorepo/workspace: also check shared modules and dependency repos
---
## TDD Mode Configuration

**Read `tdd_mode`**: Check `.gobuildme/config.yaml` under `workflow_enforcement` for `tdd_mode` value. Default to `strict` if the key is missing. Values: `off`, `warn`, `batched`, `strict`.

**Mode-aware behavior**: This is the full-mode `/gbm.implement` command. The `tdd_mode` value is used as-is — full and lite both respect configured modes including `strict` (blocking) and `batched` (slice-bound evidence for greenfield/bootstrap). Quickfix skips TDD entirely.

## Coverage Gate Mode Configuration

**Read `coverage_gate_mode`**: Check `.gobuildme/config.yaml` under `workflow_enforcement` for `coverage_gate_mode`. Default to `warn` if missing. Values: `strict`, `warn`, `off`.

| `coverage_gate_mode` | Behavior |
|---|---|
| `strict` *(default)* | Coverage below threshold → **BLOCK** (current behavior — do not mark tasks complete) |
| `warn` | Coverage below threshold → emit warning and continue; log to `gbm-progress.txt` as `[coverage-warn]` |
| `off` | Skip coverage check entirely (proceed regardless of coverage numbers) |

All coverage BLOCKER sections below apply this mode. References to "BLOCKER: Coverage" mean: block if `strict`, warn if `warn`, skip if `off`.
---
## CRITICAL: Validation Gates (Must Pass Before Marking Complete)

**Rule**: Run lint + tests BEFORE marking any task `[x]`. Behavior varies by `tdd_mode`.

**Per-task completion check** (applies to all tasks, any `tdd_mode`):

1. **TDD RED phase only** (`tdd_mode=warn/batched/strict`, test-writing tasks before implementation exists):
   - Run the test for the file(s) just written. **Expect failure** (no implementation yet).
   - ✅ Tests fail for the right reasons → mark `[x]`, proceed to GREEN.
   - ❌ Tests pass unexpectedly → do NOT mark complete; investigate.

2. **All other tasks** — run both checks:
   ```bash
   # Linter (detect project type)
   if [ -f "$REPO_ROOT/package.json" ]; then
       npm run lint 2>/dev/null || npx eslint . 2>/dev/null || echo "⚠️ No linter"
   elif [ -f "$REPO_ROOT/pyproject.toml" ]; then
       ruff check . 2>/dev/null || python -m flake8 . 2>/dev/null || echo "⚠️ No linter"
   elif [ -f "$REPO_ROOT/go.mod" ]; then
       golangci-lint run 2>/dev/null || go vet ./... 2>/dev/null || echo "⚠️ No linter"
   fi
   # Tests
   if [ -f "$REPO_ROOT/package.json" ]; then npm test
   elif [ -f "$REPO_ROOT/pyproject.toml" ]; then pytest
   elif [ -f "$REPO_ROOT/go.mod" ]; then go test ./...
   elif grep -q "^test:" "$REPO_ROOT/Makefile" 2>/dev/null; then make test
   fi
   ```
   - 🟢 Both pass → mark `[x]` and commit.
   - 🔴 Either fails → fix first; do NOT mark complete.

| Condition | Action |
|---|---|
| Linter fails | Fix issues; do NOT mark complete |
| Tests fail | Fix implementation; do NOT mark complete |
| RED phase tests fail as expected | Mark complete; expected for TDD |
| All checks pass | Mark `[x]` |
---
### **If `tdd_mode` is `warn`, `batched`, or `strict`**:

7. **Execute implementation with MANDATORY TDD discipline** (RED → GREEN → REFACTOR):
   Phase-by-phase execution. Sequential tasks in order; parallel [P] tasks can run together.

   | TDD Phase | Actions | Block If |
   |---|---|---|
   | **RED** (Tests) | Create test files from spec.md, run tests — **expect failures** | Tests skipped or not created first |
   | **GREEN** (Code) | Write code to pass RED tests, run after each component | Code without passing tests; tests modified to pass code |
   | **REFACTOR** | Improve quality keeping tests green, run tests after each change | Tests fail after refactoring (revert) |

   **CRITICAL: Test Modification Anti-Pattern** — NEVER modify test assertions to match code. Fix code to match tests.

   **Only justified test changes**:
   - Spec/contract artifact updated in this PR (`request.md`, `spec.md`, `plan.md`, `ADR-*.md`, `openapi.yaml`, `*.proto`, `*.graphql`, `types/`/`interfaces/`/`contracts/` dirs)
   - Original test demonstrably wrong (`warn` mode only — must document)

   **If changing a test**: Document WHY + reference specific spec/contract change. No spec change in PR → `warn` mode only (blocked in `strict`).

   **Guardrail check** (MANDATORY when tests changed, full workflow only):
   - Bash: `.gobuildme/scripts/bash/validate-tdd-guardrails.sh --phase implement`
   - PowerShell: `.gobuildme/scripts/powershell/validate-tdd-guardrails.ps1 -Phase implement`
   - `PASS`/`SKIP` → continue | `WARN` → document, continue | `BLOCK` → revert test edits or update spec first

   - [ ] **Update Verification Matrix** (if exists): Use `json-update.sh` to set `proof_items[N].passes=true`, `verified_at`, `verification_evidence` for passed ACs. `proof_items` is canonical; do not mutate `policy_items` manually.

   **Coverage Checkpoint**: Run coverage tool, verify ≥ 85% (or project threshold). Block if 0% coverage.

   **Additional Rules**:
   - **Test fixtures**: If `tests/fixtures/` missing, suggest `/gbm.qa.generate-fixtures`
   - File-based coordination: same-file tasks run sequentially
   - Hierarchical execution: complete all subtasks before marking parent complete
   - Validate each phase completion before proceeding
   - **DevSpace** (optional): If `devspace.yaml` detected, prefer `devspace dev`/`devspace run <task>`
### **If `tdd_mode` is `off`**:

No TDD guardrails are enforced. Tests are still required but do not need to come before implementation.

7. **Execute implementation following the task plan** (phase-by-phase, sequential tasks in order, parallel [P] together):
   - [ ] Implement code per task plan, write/update tests (no TDD sequencing), run tests — all must pass
   - [ ] Refactor for quality while keeping tests green
   - [ ] Coverage checkpoint: verify ≥ 85% (or project threshold)
   - [ ] **Update Verification Matrix** (if exists): Use `json-update.sh` to set `proof_items[N].passes=true`, `verified_at`, `verification_evidence`

   Same additional rules as TDD mode: test fixtures, file-based coordination, hierarchical execution, phase validation, DevSpace optional.

5a. **Task Completion Tracking** (MANDATORY):
   Mark `[ ]` → `[x]` in `$FEATURE_DIR/tasks.md` immediately after each task completes. Do not batch updates.

5a.1 **Definition of Done Gate (`dod_mode`)** — behavioral guidance, not deterministic enforcement:
   Read `dod_mode` from `.gobuildme/config.yaml` → `workflow_enforcement` (default: `warn`).
   **Note**: This gate is applied by the AI agent only. No script validates DoD at review/push. For deterministic evidence checks, rely on `evidence_gate`.

   | Mode | Requirement to mark `[x]` |
   |---|---|
   | `off` | Checkbox sufficient |
   | `warn` | Emit warning if no test/verification evidence, continue |
   | `strict` | Requires: (1) source file changed, (2) test covers behavior, (3) `> verified:` note or matrix evidence. Missing → keep `[ ]`, report blocker |

5b. **Command Execution Rules** (CRITICAL):
   When tasks.md specifies a command: **run it character-for-character. No substitutions.**

   - NEVER substitute commands (e.g., `compileKotlin` for `test`, `npm build` for `npm test`)
   - NEVER mark complete if you ran a different command than specified
   - Verify output matches expected behavior (test counts, BUILD SUCCESSFUL, artifacts created)
   - Cannot run exact command → report reason, ask user, do NOT mark complete or substitute
   - In `batched` mode, RED/GREEN/REFACTOR can bind to a slice instead of each task, but `validation/tdd-events.jsonl` must include command evidence and a `tradeoff_justification`.

8. **Architecture-Aware Implementation Rules** (MANDATORY):
   Follow established patterns, tech stack, security architecture, integration landscape, and boundary/layering rules from architecture docs.

   **Validation**: Run `scripts/bash/validate-architecture.sh` (or PS twin) at phase boundaries (Setup, Core, Integration) and before finalizing. Fix violations before proceeding.

   **Implementation order**: Setup (structure, deps, config) → Tests → Core (models, services, endpoints) → Integration (DB, middleware, external services) → Polish (optimization, docs).

   Align with documented patterns (MVC, microservices, etc.), security patterns (JWT, OAuth, RBAC), and integration protocols.

9. **Progress and blockers** (mode-aware):
   - `tdd_mode: warn/batched/strict` → maintain RED→GREEN→REFACTOR; unjustified test edits and failing GREEN/REFACTOR tests are blockers
   - `tdd_mode: off` → no TDD guardrails; tests and lint must still pass before completion
   - All modes: apply `coverage_gate_mode` (`strict|warn|off`) exactly as configured
## Context Management: Proactive Session Boundaries

When context gets tight: `gobuildme harness progress-checkpoint <feature> --command-name gbm.implement --next-command gbm.implement --persona <persona>` (or manually update `$FEATURE_DIR/verification/gbm-progress.txt` with resume instructions).
---
## Implementation Documentation (MANDATORY)

After tasks complete, update `.docs/implementations/<feature>/implementation-summary.md` with: request context, implemented vs deferred scope, design decisions, changed files (`git diff --name-status`), testing/coverage evidence, deployment + rollback notes, and a `## Locked Decisions Honored` section that lists every `status: locked` decision summary from `$FEATURE_DIR/decisions.md` that shaped the implementation. Use the decision summaries verbatim so downstream verify can validate them. Verbose details go to `$FEATURE_DIR/logs/implementation-details.md`. Ensure `tasks.md` checkboxes reflect reality.
## Task Completion Check (MANDATORY)

All must be true before declaring completion: (1) `grep -c "^- \[ \]" "$FEATURE_DIR/tasks.md"` = 0, (2) tests pass, (3) git status clean, (4) verification matrix evidence updated for passed ACs. Any check fails → continue implementation; do not advance.
## Architecture Documentation Update (MANDATORY)
When implementation changes architecture-relevant areas (data model, APIs, integrations, security, core dependencies), update docs under `$GBM_ROOT/.gobuildme/docs/technical/architecture/`.
Run `.gobuildme/scripts/bash/check-architecture-freshness.sh` first:
| Result | Action |
|---|---|
| `CURRENT:<N>` | Targeted patch — update only changed sections |
| `STALE:<N>` | Record `documentation_action=full_refresh_via_gbm_architecture` or `pending_post_implement_refresh`; `/gbm.verify` must refresh before it can pass |
| `UNKNOWN:*` | Record `documentation_action=pending_post_implement_refresh`; `/gbm.verify` must run architecture refresh before it can pass |
Then: identify changed areas (git diff) → patch or refresh → update `.architecture-meta.yaml` → commit.
Completion law for architecture-impacting work:
- If the freshness precheck returns `CURRENT:*`, either:
  - patch the impacted architecture docs directly, or
  - run `/gbm.architecture` for a full refresh
- If the freshness precheck returns `STALE:*` or `UNKNOWN:*`, do **not** create a stub architecture doc just to satisfy implement. Record the pending refresh in `validation/architecture-impact.json`; `/gbm.verify` must run `/gbm.architecture` and prove `architecture_freshness=current` before review/push may proceed.
- Do **not** treat missing architecture docs, `UNKNOWN`, or `STALE` as done when `architecture_impact` is `detected`; it is an explicit verify-time blocker until architecture freshness is current.
- In a previously greenfield repo, the first introduction of real application code, dependency manifests, routes, data models, services, or external integrations counts as `architecture_impact=detected` even if no architecture docs existed before this run.
## Capture Implementation Lessons (Optional)

Capture only high-signal lessons (pattern/anti-pattern/decision) to lessons-learned
for future sessions. Skip routine/no-surprise changes.
---
## Spec Coverage Check (Spec Semantics)

Run both with `--phase implement` (applies `phase_overrides.implement` if configured):
- `gobuildme harness spec-validate <feature> --phase implement` — verify delta spec format/structure
- `gobuildme harness spec-consistency <feature> --phase implement` — verify AC alignment with delta requirements

`block` mode → halt on errors | `warn` mode → warn and continue.

Edit delta specs anytime: add `### Requirement:` under `## ADDED`, move/update under `## MODIFIED`, add name under `## REMOVED`, or re-run `/gbm.specify`.
## Final State and Quality Pass (MANDATORY)

Before writing `implement-checker.json` or calling `post-command-hook.sh`, finish the true phase-end work:

- update progress notes / checkpoint state
- ensure all required implementation tasks are complete
- run a syntax/build smoke check appropriate for the repo before any blocker or success claim (`npm install`/package install first when needed, then format/lint/type-check/build/tests as available)
- ensure targeted tests still pass
- ensure no non-managed implementation drift remains in the working tree; if any of those remain incomplete, `/gbm.implement` is not done

Generated-code quality law: if newly written source, tests, docs, or config contain parser errors, broken imports, corrupted prose fragments, malformed markdown/code fences, or obvious copy/paste artifacts, fix them immediately. They are implementation defects, not environment blockers. Do **not** write `validation/implement-blocker.md` for missing local tooling/resources until self-service remediation and the syntax/build smoke check have been attempted or shown impossible. Do **not** stop after writing source files. Continue through install, smoke checks, tests, task completion, verify, review, push, and PR creation unless a true operator-action blocker remains.

For this phase, "clean enough to continue" is stricter than "nothing at all is dirty" but narrower than raw `git status`:

- Product code, tests, docs, config, manifests, and any non-GoBuildMe delivery files must already be committed or otherwise resolved before success.
- GoBuildMe-managed implement evidence may still be the only dirty content while you finish the phase-end artifacts:
  - `$FEATURE_DIR/validation/*`
  - `$FEATURE_DIR/verification/*`
  - `.gobuildme/review/$FEATURE_NAME/*`
  - `.gobuildme/test-results/*`
  - `.gobuildme/docs/*`
  - `.gobuildme/metadata/runtime/*`
- Do **not** use ad hoc `git reset`, `git stash`, or amend loops just to silence checker noise caused by those managed phase artifacts.
- If non-managed files are still dirty, `/gbm.implement` is not complete.
## Bounded Quality Pass (MANDATORY)

Before claiming `/gbm.implement` is done, run one bounded code-quality pass on the implementation you just produced:

- simplify obvious complexity
- remove dead or redundant structure
- fix maintainability issues that reasonably fit inside the agreed task scope
- write the result to `$FEATURE_DIR/validation/implement-quality-review.md`

`implement-quality-review.md` must be an auditable summary, not a placeholder. Include at minimum:

- `## TDD Evidence`
  - which tests went red first
  - what made them green
  - what refactor or explicit "no refactor needed" decision followed while tests stayed green
- `## Simplification / Maintainability Review`
  - simplifications made, duplication removed, or an explicit statement that no further bounded simplification was needed
- `## Reference Skill Consultations`
  - whether `gbm-code-simplification` and any other consulted reference skill materially influenced the implementation, or that no consultation was needed

This is **not** an open-ended refactor loop. The goal is "good enough to enter verify," not perfection.

Late-phase research is allowed only when implementation hits a real unknown that cannot be resolved from the loaded repo context, architecture context, constitution, or locked decisions.
## Implement Skill Selection and Receipts (MANDATORY)

Before writing `implement-checker.json` or calling `post-command-hook.sh`, make the implement-stage skill contract explicit:

- Write the implement skill-selection artifact first:
  - Bash: `.gobuildme/scripts/bash/write-skill-selection.sh --feature-dir "$FEATURE_DIR" --stage "implement" --mode "full" --json`
  - PowerShell: `.gobuildme/scripts/powershell/write-skill-selection.ps1 --feature-dir "$FEATURE_DIR" --stage "implement" --mode "full" --json`
- Persist receipts to `$FEATURE_DIR/validation/implement-skills.json` as skills run. Do **not** wait until the end of the command.
- Every `status=ran` receipt must include deterministic skill provenance:
  - `skill_provenance.loaded_from` and `skill_provenance.skill_sha256` for the exact `SKILL.md` loaded. PathFallback receipts without matching provenance are invalid.
- Required implement skills:
  - `gbm-incremental-implementation`
  - `gbm-tdd-cycle`
  - `gbm-source-driven-development`
- If the selection artifact marks any conditional skill `selected=true`, write a matching receipt immediately after the disposition:
  - `gbm-frontend-ui-engineering`
  - `gbm-visual-design-review`
  - `gbm-api-interface-design`
  - `gbm-performance-optimization`
- Reference skills (`gbm-code-simplification`, `gbm-git-workflow`) are selected context surfaces. If selected, record a receipt immediately: `status=ran` when consulted, `status=failed` if loading/consultation failed, or `status=not_needed` with `applicability.reason` when explicitly skipped. Do **not** invent `status=ran` receipts for reference skills that were not actually loaded.
- Verify the required implement receipts before success:
  - Bash: `.gobuildme/scripts/bash/verify-skill-receipts.sh --feature-dir "$FEATURE_DIR" --command "gbm.implement" --required-skill "gbm-incremental-implementation" --required-skill "gbm-tdd-cycle" --required-skill "gbm-source-driven-development" --require-artifacts-for-ran --require-provenance-for-ran --json`
  - PowerShell: `.gobuildme/scripts/powershell/verify-skill-receipts.ps1 --feature-dir "$FEATURE_DIR" --command "gbm.implement" --required-skill "gbm-incremental-implementation" --required-skill "gbm-tdd-cycle" --required-skill "gbm-source-driven-development" --require-artifacts-for-ran --require-provenance-for-ran --json`
- If `implement-skill-selection.json` says a conditional skill was selected and no receipt exists for it, fix the receipt telemetry before closing the loop, but do not treat the missing receipt alone as proof that implementation work itself failed.

## TDD Event Log (MANDATORY when `tdd_enforced=passed`)

Before writing `implement-checker.json`, write `$FEATURE_DIR/validation/tdd-events.jsonl`. Each changed task/slice must have RED -> GREEN -> REFACTOR JSONL events:
```json
{"task_id":"T1","phase":"RED","command":"<exact command>","status":"failed","exit_code":1,"timestamp":"<phase-start ISO-8601>","recorded_at":"<live-capture ISO-8601>","capture_method":"live_command","output_artifact":"validation/tdd/T1-red.txt","output_sha256":"<sha256>","summary":"expected failure before implementation"}
{"task_id":"T1","phase":"GREEN","command":"<exact command>","status":"passed","exit_code":0,"timestamp":"<phase-start ISO-8601>","recorded_at":"<live-capture ISO-8601>","capture_method":"live_command","output_artifact":"validation/tdd/T1-green.txt","output_sha256":"<sha256>","summary":"minimal implementation passed"}
{"task_id":"T1","phase":"REFACTOR","command":"<exact command>","status":"passed|not_applicable","exit_code":0,"timestamp":"<phase-start ISO-8601>","recorded_at":"<live-capture ISO-8601>","capture_method":"live_command","output_artifact":"validation/tdd/T1-refactor.txt","output_sha256":"<sha256>","summary":"refactor preserved behavior or no bounded refactor was needed"}
```
Do not set `implement-checker.json.tdd_enforced=passed` from prose alone. The validator requires live command output artifacts, matching hashes, numeric exit codes, and non-reconstructed event provenance.
## Implement Checker (MANDATORY)

Before reporting success, write `$FEATURE_DIR/validation/implement-checker.json` with the shared checker writer. Do **not** hand-author the JSON when the helper is available.

Preferred command:

```bash
.gobuildme/scripts/bash/gbm-harness.sh write-stage-checker implement \
  --feature-dir "$FEATURE_DIR" \
  --command-name "/gbm.implement" \
  --lint "passed|failed|not_applicable" \
  --type-check "passed|failed|not_applicable" \
  --targeted-tests "passed|failed|not_applicable" \
  --scope-alignment "passed|failed|not_applicable" \
  --tdd-enforced "passed|failed|not_applicable" \
  --architecture-impact "none|detected|unknown" \
  [--freshness-precheck "CURRENT|STALE|UNKNOWN"] \
  [--documentation-action "targeted_patch|full_refresh_via_gbm_architecture|pending_post_implement_refresh"] \
  [--documentation-path ".gobuildme/docs/technical/architecture/<doc>.md"] \
  [--surface "<surface-name>"] \
  [--notes "why verify must run architecture freshness"]
```

The helper computes task counts, input hashes, phase-aware git cleanliness, quality-review hash, and writes `validation/architecture-impact.json` automatically when `--architecture-impact detected`.

Checker contract:

```json
{
  "command": "/gbm.implement",
  "feature": "<feature-name>",
  "timestamp": "<ISO-8601>",
  "git": {
    "head_commit": "<git-sha>",
    "working_tree_clean": true
  },
  "inputs": {
    "spec_sha256": "<sha256>",
    "plan_sha256": "<sha256>",
    "tasks_sha256": "<sha256>",
    "scope_sha256": "<sha256>"
  },
  "tasks": {
    "completed": 0,
    "total": 0,
    "remaining": 0
  },
  "checks": {
    "lint": "passed|failed|not_applicable",
    "type_check": "passed|failed|not_applicable",
    "targeted_tests": "passed|failed|not_applicable",
    "scope_alignment": "passed|failed|not_applicable"
  },
  "architecture_impact": "none|detected|unknown",
  "quality_review_artifact": "validation/implement-quality-review.md",
  "quality_review_artifact_sha256": "<sha256>",
  "tdd_enforced": "passed|failed|not_applicable",
  "blockers": []
}
```

- `git.working_tree_clean` MUST be `true`.
- For `/gbm.implement`, `git.working_tree_clean=true` means no **non-managed** implementation drift remains. GoBuildMe-managed implement evidence/checker artifacts may be the only dirty paths at checker-generation time.
- `tasks.remaining` MUST be `0`.
- `quality_review_artifact` MUST point to `validation/implement-quality-review.md`.
- `blockers` MUST be empty for a successful implement phase.
- If architecture-relevant surfaces changed, write `validation/architecture-impact.json` and set `architecture_impact` accordingly.
- In a previously greenfield repo, creating the first real source/manifests/integration surfaces is architecture-relevant work and must not be reported as `architecture_impact=none`.

When `architecture_impact` is `detected`, write `validation/architecture-impact.json` with at least:

```json
{
  "feature": "<feature-name>",
  "timestamp": "<ISO-8601>",
  "git": {
    "head_commit": "<git-sha>"
  },
  "impact": "detected",
  "freshness_precheck": "CURRENT|STALE|UNKNOWN",
  "documentation_action": "targeted_patch|full_refresh_via_gbm_architecture|pending_post_implement_refresh",
  "documentation_paths": [],
  "surfaces": [
    "<surface-1>",
    "<surface-2>"
  ],
  "notes": "<why verify must run architecture freshness>"
}
```

- `documentation_paths` must be non-empty and point to existing files only when `documentation_action=targeted_patch`.
- `documentation_paths: []` is valid for `full_refresh_via_gbm_architecture` or `pending_post_implement_refresh`; `/gbm.verify` will require current architecture freshness evidence before passing.
- `freshness_precheck=STALE|UNKNOWN` requires `documentation_action=full_refresh_via_gbm_architecture` or `pending_post_implement_refresh`.
- `freshness_precheck=CURRENT` allows `targeted_patch`, `full_refresh_via_gbm_architecture`, or `pending_post_implement_refresh` when the feature intentionally defers a full refresh to `/gbm.verify`.
## Persona-Aware Continuation Routing (only after the hook succeeds and ALL tasks complete)

Before printing any completion summary, read `.gobuildme/config.yaml` and inspect `harness.execution_mode`.

Use persona as a routing hint, then keep routing simple:
- Default: `/gbm.verify`
- Architecture-heavy changes: `/gbm.analyze`
- Product acceptance-focused slice: `/gbm.review`

Always preserve re-entry paths in output:
- Scope/design changed: `/gbm.iterate`
- Session interrupted/context lost: `/gbm.resume`

**Autonomous mode**:
- Continue directly to the required next `/gbm.*` phase in the same turn once the hook succeeds.
- `/gbm.implement` is not a terminal delivery point in autonomous full mode. Do **not** print an end-to-end delivery summary, manual local run instructions, manual commit instructions, or a future cleanup suggestion while `/gbm.verify`, `/gbm.review`, or `/gbm.push` remain unrun.
- Do **not** tell the user to run `/gbm.verify`, `/gbm.review`, or `/gbm.push` manually when the next phase is already mandatory and no blocker exists.
- If the next phase command text is not already loaded by the host, load it yourself from the generated command pack or `.gobuildme/templates/commands/<next>.md` and execute it immediately in this same turn.
- Do **not** claim `/gbm.verify` "requires its own invocation", is "too large to continue inline", should wait for a "fresh session", or should stop at a "phase boundary" when no true blocker class or gate failure exists.
- Do **not** stop with uncommitted implementation work and say `/gbm.push` or a manual `git add && git commit` can run later, and do **not** suggest `/schedule`, a future agent, or a later cleanup to close remaining `/gbm.*` ceremony. In autonomous mode, `/gbm.push` owns commit, push, and PR creation after verify/review pass.
- Do **not** claim "no mocks", "no stubs", or "real, runnable code — no mocks" if any test double, fake service flag, fixture substitute, deterministic stub, or mocked dependency exists, and label each mocked/stubbed/fake path explicitly while keeping live-contract evidence distinct from stub-backed evidence.
- If you stopped incorrectly and the user later says `continue`, resume from the canonical next phase; do **not** rerun `/gbm.implement` unless the implementation artifacts are actually invalid and must be rebuilt.
- It is acceptable to state the continuation path briefly, for example: `Autonomous continuation: /gbm.verify`.
- Do **not** end with human-mode phrasing such as `Next (human-in-the-loop ...)`, `Run /gbm.verify when ready`, `Would you like me to continue`, or any `when ready` wording in this mode.

**Human-in-the-loop mode**:
- Print the explicit next command for the user.

```
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Next Action (human-in-the-loop only):
  Full mode:  /gbm.verify (run tests and validate coverage)
  Lite mode:  /gbm.lite.push (tests are inline for lite)
  Unsure?     /gbm.discover — emits next_best_action based on artifact state
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
```

- **CRITICAL**: Use the exact `command_id` captured in step 1.
- Track completion with:
  - `.gobuildme/scripts/bash/post-command-hook.sh --command "gbm.implement" --status "success|failure" --command-id "$command_id" --feature-dir "$FEATURE_DIR" --results "$results_json" --quiet`
  - Run this only **after** the mandatory clean-state and progress-note work above is complete and `implement-checker.json` has been written.
  - If `post-command-hook.sh` exits non-zero, `/gbm.implement` failed. Do **not** print `complete`, `Next Action`, or recommend `/gbm.verify` after that point.
## Optional: Spec Repository Upload

Optional handoff:
- `/gbm.upload-spec` (use `--dry-run` first when unsure of credentials)
## Final Step Reminder

The required end-of-phase checklist is the **Final State and Quality Pass** above. Do not call `post-command-hook.sh` until that checkpoint is fully satisfied.
