---
description: "Verify the implemented feature by running the broad validation suite, enforcing coverage and traceability, and emitting machine-verifiable evidence. Tests should already exist from TDD during /gbm.implement. Updates tasks.md to mark Verify phase tasks (T1-T3) as complete."
skills:
  - name: "gbm-browser-testing"
    mode_policy: { full: "conditional", lite: "off", quickfix: "off" }
    activation: "plan.md end-state verification includes browser/UI tests or scope contains frontend files"
  - name: "gbm-performance-optimization"
    mode_policy: { full: "conditional", lite: "off", quickfix: "off" }
    activation: "spec.md or plan.md contains performance requirements with late-phase evidence needs"
scripts:
  sh: scripts/bash/run-tests.sh --json
  ps: scripts/powershell/run-tests.ps1 -Json
artifacts:
  - path: ".gobuildme/test-results/quality-review.md"
    description: "Test quality review results with coverage analysis and AC traceability validation"
  - path: "$FEATURE_DIR/validation/verify-skill-selection.json"
    description: "Deterministic verify-stage skill selection artifact for the current feature state"
  - path: "$FEATURE_DIR/validation/verify-skills.json"
    description: "Machine-readable receipts for verify-stage skill execution when conditional verify skills run"
  - path: "tests/"
    description: "Test suite directory with acceptance, unit, integration, and E2E tests"
  - path: "$FEATURE_DIR/validation/spec-validate-output.json"
    description: "Verify-phase spec-semantics validation output wrapped in a machine-readable JSON artifact"
  - path: "$FEATURE_DIR/validation/spec-consistency-output.json"
    description: "Verify-phase spec-semantics consistency output wrapped in a machine-readable JSON artifact"
  - path: "$FEATURE_DIR/validation/scope-validation.json"
    description: "Deterministic scope-validation result for the current feature"
  - path: "$FEATURE_DIR/validation/end-state-verification.json"
    description: "Verify-time proof that every declared end-state suite from plan.md ran with exact local commands"
  - path: "$FEATURE_DIR/validation/runtime-reality.json"
    description: "Verify-owned runtime proof derived from end-state execution for every declared executable suite on the current HEAD"
  - path: "$FEATURE_DIR/validation/architecture-freshness.json"
    description: "Architecture freshness output when implement recorded architecture impact, wrapped in a machine-readable JSON artifact"
  - path: "$FEATURE_DIR/validation/policy-validation.json"
    description: "Verify-phase constitution and policy validation result"
  - path: "$FEATURE_DIR/validation/constitution-clause-review.json"
    description: "Verify-phase clause-level review of the compiled constitution obligations"
  - path: "$FEATURE_DIR/validation/constitution-clause-agentic-review.json"
    description: "Verify-phase agentic assessment for constitution clauses marked verification_mode: agentic"
  - path: "$FEATURE_DIR/validation/constitution-prose-review.json"
    description: "Verify-phase agentic review of uncovered constitution prose outside the compiled clause surface"
  - path: "$FEATURE_DIR/validation/locked-decisions-validation.json"
    description: "Deterministic locked-decisions compliance result for the current feature"
  - path: "$FEATURE_DIR/validation/locked-decisions-semantic-review.json"
    description: "Agentic semantic locked-decision verification against the actual implementation and diffs"
  - path: "$FEATURE_DIR/validation/oss-licensing-validation.json"
    description: "Verify-phase OSS licensing and dependency-policy verification result"
  - path: "$FEATURE_DIR/validation/ai-slop-validation.json"
    description: "Verify-phase ai_slop_gate_mode result from the governance runner"
  - path: "$FEATURE_DIR/validation/loc-validation.json"
    description: "Advisory LoC validation result for the current feature"
  - path: "$FEATURE_DIR/validation/verify-findings.json"
    description: "Structured verify findings log used to route blocking issues back to implementation"
  - path: "$FEATURE_DIR/validation/tests-checker.json"
    description: "Short-term canonical verify checker artifact retained as tests-checker.json for compatibility"
  - path: "$FEATURE_DIR/tasks.md"
    description: "Updated task breakdown with Verify phase tasks (T1-T3) marked complete"
  - path: ".gobuildme/test-results/<feature>/test-output.md"
    description: "Full test runner output: all test results, verbose logs, stack traces (Tier 2 detail artifact)"
---
## Output Style Requirements (MANDATORY)

**Test Generation Output**:
- One test function per AC - no combined tests
- Test names must be self-documenting (no docstrings repeating the name)
- No comments inside test bodies unless testing complex logic
- Fixtures over inline setup - DRY test data

**Test Report Output**:
- Coverage numbers in table format
- Failed tests as list: test_name | reason | file:line
- No prose summaries of what tests do

**AC Coverage Report**:
- Table format: AC-ID | test file | status (covered/missing)
- No explanations of why tests were written

**Two-Tier Output Enforcement (Issue #51)**:
- **Progress summary first**: "✅ X/Y passing | Coverage: N%" before any details
- Do NOT paste raw test runner output, full stack traces, or verbose logs to CLI
- Write full output to: `.gobuildme/test-results/<feature>/test-output.md`
- CLI shows: progress summary + suite table + "Full output: `<path>`"
- Max 5 failed tests shown inline; if more → "See `.gobuildme/test-results/<feature>/test-output.md` for N more failures"
- Stack traces go to detail artifact; CLI shows one-line failure reason only

For complete style guidance, see .gobuildme/templates/_concise-style.md
You are the Verify Command. The machine-readable checker artifact intentionally remains `validation/tests-checker.json` for short-term backward compatibility with in-flight features and the legacy `/gbm.tests` alias. Your job is to validate the test suite created during /gbm.implement (TDD cycle), run the broad verification suite, enforce coverage thresholds, and emit trustworthy machine-verifiable evidence. Tests should already exist from TDD - this command validates completeness and quality.

**Note**: This command is feature-scoped (tests for a specific feature). For bootstrapping test structure for existing projects without tests, use `/gbm.qa.scaffold-tests` instead.

**Persona Context**: Loaded in step 2 with participants support. Multiple personas may be active (driver + participants), and their requirements are merged.
## Helper Surfaces

- `gobuildme verify run --feature-dir "$FEATURE_DIR" --json` is the canonical producer for verify-owned validation outputs and `tests-checker.json`.
- `gobuildme verify run --feature-dir "$FEATURE_DIR" --explain --json` shows the resolved verify command/artifact plan without mutating or certifying.
- `gobuildme verify approve-visuals --feature-dir "$FEATURE_DIR" --json` is the canonical operator approval surface for first-run visual baselines.
- `gobuildme harness derive runtime-reality --feature-dir "$FEATURE_DIR"` is the canonical producer for `validation/runtime-reality.json`.
- `gobuildme harness schema verification-matrix --json` and `gobuildme harness schema tests-checker --json` are the exact field contracts.
- For repo-local execution, prefer:
  - Bash: `.gobuildme/scripts/bash/gbm-cli.sh verify run --feature-dir "$FEATURE_DIR" --json`
  - Bash: `.gobuildme/scripts/bash/gbm-cli.sh verify approve-visuals --feature-dir "$FEATURE_DIR" --json`
  - PowerShell: `.gobuildme/scripts/powershell/gbm-cli.ps1 verify run --feature-dir "$FEATURE_DIR" --json`
  - PowerShell: `.gobuildme/scripts/powershell/gbm-cli.ps1 verify approve-visuals --feature-dir "$FEATURE_DIR" --json`
- `docs/reference/harness-cli.md` is the long-form helper reference; do **not** duplicate its internal shell pipeline in `verify.md`.
---
<!-- DEEP APPENDIX START -->
## Step 0: Orientation (MANDATORY — DO THIS FIRST)

Before ANY work, establish context by running these commands:

```bash
# 1. Resolve repo root (works from any subdirectory)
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
cat "$FEATURE_DIR/verification/gbm-progress.txt" 2>/dev/null || echo "No progress file yet"

# 4. Review git history
if git rev-parse --git-dir >/dev/null 2>&1; then
    git log --oneline -15
else
    echo "Not a git repository - skipping git history"
fi

# 5. Load task status
cat "$FEATURE_DIR/tasks.md" 2>/dev/null | head -100

# 6. Count remaining work
grep -c "^\- \[ \]" "$FEATURE_DIR/tasks.md" 2>/dev/null || echo "0"
```

**DO NOT proceed until you understand**:
- What was completed in previous sessions
- What task you should work on next
- Any blockers or issues to be aware of

**If progress notes exist**: Resume from where the previous session left off.
**If no progress notes**: This is the first session — proceed normally and create progress notes at session end.
---
## Step 0.2: Branch Guard (MANDATORY — Before Any Commits)

**CRITICAL**: GoBuildMe prevents commits to protected branches (main, master, develop, etc.).

Run this check ONCE at session start to confirm you're on a feature branch:

**Bash**:
```bash
# Validate not on protected branch - BLOCKS if on main/master/develop
$GBM_ROOT/.gobuildme/scripts/bash/guard-protected-branch.sh
```

**PowerShell**:
```powershell
# Validate not on protected branch - BLOCKS if on main/master/develop
.gobuildme/scripts/powershell/guard-protected-branch.ps1
```

**If this fails**:
1. You are on a protected branch (e.g., `main`)
2. Create a feature branch: `git checkout -b <feature-name>`
3. **DO NOT proceed with testing until on a feature branch**

**Why this matters**: The harness system requires checkpoint/state updates at session end. Without this guard, any required commits would land on main.

**Inline usage** (before each commit in this template):
- Bash: `$GBM_ROOT/.gobuildme/scripts/bash/guard-protected-branch.sh --quiet || exit 1`
- PowerShell: `.gobuildme/scripts/powershell/guard-protected-branch.ps1 -Quiet; if ($LASTEXITCODE -ne 0) { exit 1 }`
---
## Step 0.5: Smoke Test (MANDATORY — Before Starting Work)

**Purpose**: Verify existing tests pass before running test validation.

```bash
# Detect and run project test command
if [ -f "$REPO_ROOT/package.json" ]; then
    echo "Running: npm test"
    npm test --passWithNoTests 2>/dev/null || echo "⚠️ Existing tests may be failing"
elif [ -f "$REPO_ROOT/pyproject.toml" ]; then
    echo "Running: pytest"
    pytest -q 2>/dev/null || echo "⚠️ Existing tests may be failing"
elif [ -f "$REPO_ROOT/Makefile" ] && grep -q "^test:" "$REPO_ROOT/Makefile"; then
    echo "Running: make test"
    make test 2>/dev/null || echo "⚠️ Existing tests may be failing"
else
    echo "No standard test command detected - will discover during validation"
fi
```

**If tests FAIL at session START**:
1. Check if failures are from the current feature or pre-existing
2. If pre-existing: Document in progress notes, may need to fix first
3. If from current feature: This is expected - proceed with test validation

**If tests PASS**: Proceed with test validation.
---

Follow this exact flow:

**Script Output Variables**: The `{SCRIPT}` output above provides key paths. Parse and use these values:
- `FEATURE_DIR` - Feature directory path (e.g., `.gobuildme/specs/<feature>/` or `.gobuildme/specs/epics/<epic>/<slice>/`)
- `AVAILABLE_DOCS` - List of available documentation files in the feature directory

**Skills directory** (not in script output — compute inline before invoking skills):

**Bash**:
```bash
source .gobuildme/scripts/bash/common.sh 2>/dev/null || true
SKILLS_DIR=$(get_skills_dir 2>/dev/null || echo ".claude/skills")
```
**PowerShell**:
```powershell
. ".gobuildme/scripts/powershell/common.ps1" -ErrorAction SilentlyContinue
$SKILLS_DIR = if (Get-Command Get-SkillsDir -ErrorAction SilentlyContinue) { Get-SkillsDir } else { ".claude/skills" }
```

1) Track command start:
   - Run `.gobuildme/scripts/bash/get-telemetry-context.sh --track-start --command-name "gbm.verify" --feature-dir "$FEATURE_DIR" --parameters "$(.gobuildme/scripts/bash/build-telemetry-parameters.sh "$ARGUMENTS")" --quiet` from repo root.
   - **CRITICAL**: Capture the JSON output and extract the `command_id` field. Store this value - you MUST use it in the final step for track-complete.
   - Example: If output is `{"command_id": "abc-123", ...}`, store `command_id = "abc-123"`
   - Initialize error tracking: `script_errors = []`

2) **Load Persona Configuration** (with Participants Support):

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

   **Merge required sections for /tests**:
   - For each persona in active_personas:
     * Read `.gobuildme/personas/<persona_id>.yaml`
     * Extract `required_sections["/tests"]` (may not exist for all personas)
     * Collect all sections into merged list
   - Ensure persona-specific testing requirements are addressed in test plan
   - Example merged sections:
     * Backend Engineer: ["Contract Tests", "Integration Tests", "Performance Budgets"]
     * Security: ["Security Tests", "Compliance Validation"]
     * QA Engineer: ["Coverage Gaps", "AC Traceability"]
     * Result: All sections required in test coverage report

   **Compute coverage threshold** (highest wins):
   - For each persona in active_personas:
     * Read `.gobuildme/personas/<persona_id>.yaml`
     * Extract `defaults.coverage_floor` (e.g., 0.85 = 85%)
     * Track the maximum value
   - Apply max(all coverage_floor values) as effective threshold
   - Example: backend=0.85, security=0.0, sre=0.0 → Use 85%
   - If no personas have coverage_floor: Fall back to 85% default
   - Store as `$COVERAGE_THRESHOLD` for use in step 7

   **Include persona partials**:
   - For each persona in active_personas:
     * If `templates/personas/partials/<persona_id>/verify.md` exists:
       - Include its content under a `### <Persona Name> Verify Requirements` section
     * Else if `templates/personas/partials/<persona_id>/tests.md` exists:
       - Include its content under a `### <Persona Name> Verify Requirements` section (legacy alias path)
   - If no persona files exist, proceed as generalist

   **Error Handling**:
   - If participant persona file missing: Skip with warning, continue with remaining personas
   - If driver persona file missing: Fall back to default_persona
   - If no valid personas found: Proceed as generalist with 85% default coverage

   **Validation**:
   - Report which personas are active (driver + participants)
   - Show merged required sections grouped by persona
   - Display effective coverage threshold and which persona set it

3) **Load Context via Skills Registry**:
   a. Read `$SKILLS_MANIFEST_PATH` (compact registry, <5KB)
   b. **REQUIRED** (load only if they exist):
      - `$CONSTITUTION_PATH` — governance rules
      - `$FEATURE_DIR/tasks.md` — task list for test mapping
      - `$FEATURE_DIR/plan.md` — tech stack and architecture
      - `$FEATURE_DIR/spec.md` — feature specification and acceptance criteria
      - `$FEATURE_DIR/request.md` — original user request
   c. **ON-DEMAND** (check registry `.exists` before loading):
      - Architecture → check `gobuildme-architecture` skill, load specific file needed
      - Entities → check `gobuildme-feature-specs` for `data-model.md`
      - Persona guidance → load active persona YAML from `gobuildme-personas`
   d. **SEARCH**: `gobuildme harness search "<query>" --feature <name> --json`
   e. **RULE**: Load ONLY what the current task needs. Never eagerly load all available artifacts.
<!-- DEEP APPENDIX END -->
<!-- DEEP APPENDIX START -->
## Verify-Phase Conditional Skills

**`gbm-browser-testing`** (conditional: browser tests declared in plan):
If `plan.md -> ## End-State Verification Plan` declares a `ui_e2e` suite or the feature scope contains frontend files, load `gbm-browser-testing` via the `Skill` tool (name: `gbm-browser-testing`) or from `$SKILLS_DIR/gbm-browser-testing/SKILL.md` / `skills/gbm-browser-testing/SKILL.md`. Use it to guide browser test execution with DevTools integration, screenshot capture, and visual regression validation. If not applicable, skip.

**`gbm-performance-optimization`** (conditional: performance requirements with late-phase evidence):
If `spec.md` or `plan.md` contains performance requirements, SLOs, or performance budgets that require verification evidence, load `gbm-performance-optimization` via the `Skill` tool (name: `gbm-performance-optimization`) or from `$SKILLS_DIR/gbm-performance-optimization/SKILL.md` / `skills/gbm-performance-optimization/SKILL.md`. Use it to validate performance metrics against budgets and capture evidence. If not applicable, skip.
## Verify Skill Selection and Receipts (MANDATORY)

Before reporting success, make the verify-stage skill contract explicit:

- Write the verify skill-selection artifact first:
  - Bash: `.gobuildme/scripts/bash/write-skill-selection.sh --feature-dir "$FEATURE_DIR" --stage "verify" --mode "full" --json`
  - PowerShell: `.gobuildme/scripts/powershell/write-skill-selection.ps1 --feature-dir "$FEATURE_DIR" --stage "verify" --mode "full" --json`
- If the selection artifact marks a conditional skill `selected=true`, write a matching receipt to `$FEATURE_DIR/validation/verify-skills.json` immediately after the disposition:
  - `gbm-browser-testing`
  - `gbm-performance-optimization`
- If neither conditional verify skill is selected, `verify-skills.json` may be absent. Do **not** invent `not_needed` receipts for unselected conditional skills.
- Every `status=ran` verify receipt must include at least one artifact path under `$FEATURE_DIR/validation/` or `.gobuildme/test-results/<feature>/`.
- Every `status=ran` verify receipt must include `skill_provenance.loaded_from` and `skill_provenance.skill_sha256` for the exact `SKILL.md` loaded; PathFallback receipts without matching provenance are invalid.
- The selection artifact is the source of truth. If it records `selected=true` for a conditional verify skill and no receipt exists, repair the receipt telemetry before closing the loop, but do not treat the missing receipt alone as proof that verify execution failed when canonical verify artifacts are present.
## Test Generator Skill (gbm-test-generator)

**Run `gbm-test-generator` skill** to generate test cases aligned with spec ACs before writing tests:

- Load `gbm-test-generator` from either `$SKILLS_DIR/gbm-test-generator/SKILL.md` or `skills/gbm-test-generator/SKILL.md` (`$SKILLS_DIR` computed above); run it against `spec.md` and `plan.md`.
- The skill generates or validates test cases for each AC, ensuring Given-When-Then coverage and edge case detection.
- Use skill output to guide test implementation in the parallel batch below.
- **If both skill paths are missing**: warn `⚠️  gbm-test-generator skill not found — skipping` and continue.

   ### Parallel Batch Execution (Agent-Specific)

   **Check `$SKILLS_MANIFEST_PATH` → `agent_capabilities` to determine parallel strategy.**

   **If `agent_capabilities.parallel_execution` is `true` (Claude Code, Auggie)**:

   For each test task in a parallel batch, dispatch a sub-agent:

   **Claude Code** — use the **Task tool** to spawn sub-agents:
   - Each sub-agent's first step: Read `$SKILLS_MANIFEST_PATH` and load ONLY the minimal files required for its task
   - Context: Run `gobuildme harness search "<task keywords>" --feature {FEATURE_NAME} --json` to find relevant artifacts, then load only those files
   - Include: task description, matched artifact paths from search, and constraints
   - Each sub-agent writes results to `$FEATURE_DIR/verification/sub-agent-results/<task_id>.json`
   - Max workers: min(`agent_capabilities.max_parallel_tasks`, `GOBUILDME_MAX_WORKERS` env var, default 4)

   **Auggie** — use the `/agents` command:
   - Invoke: `/agents <task_description>` for each [P] task in the batch
   - For larger batches (>4 tasks), use Remote Agents for cloud VM execution
   - Each subagent writes results to `$FEATURE_DIR/verification/sub-agent-results/<task_id>.json`
   - Fallback: If `/agents` is unavailable, execute tasks sequentially

   **If `agent_capabilities.manual_parallel` is `true` (Cursor)**:

   This batch contains parallel-eligible tasks. To execute in parallel using Cursor Background Agents:
   1. Open Background Agents: sidebar panel or press Ctrl+E
   2. For each [P] task, create a new background agent with the task description and required file paths
   3. Monitor progress at cursor.com/agents
   4. After all agents complete, merge branches and write results to `$FEATURE_DIR/verification/sub-agent-results/<task_id>.json`
   Note: This requires manual setup. If preferred, execute tasks sequentially instead.

   **All other agents** (sequential fallback):

   Execute tasks in this batch sequentially in the order listed.
   Each task writes results to `$FEATURE_DIR/verification/sub-agent-results/<task_id>.json`

   ### After Parallel Batch Completes

   Run `gobuildme harness integrate-results {FEATURE_NAME}` to:
   1. Read all sub-agent result files
   2. Check for file modification conflicts (STOP if any found)
   3. Update tasks.md checkboxes (`[ ]` → `[x]`) for successful tasks
   4. Merge verification updates into verification-matrix.json
   5. Update verification_evidence for passed ACs

   See `/gbm.implement` documentation for full sub-agent result format.
<!-- DEEP APPENDIX END -->

4) Detect test infrastructure and repository conventions:
   - Run {SCRIPT} once to detect repo language(s), test runner(s), and CI context
   - Parse the JSON for `detected` info but ignore `results` for now
   - Identify existing test structure, naming conventions, and fixture patterns
<!-- DEEP APPENDIX START -->
4a) **Cross-Repo Test Considerations** (workspace mode only):

   **Mode Detection** (source common.sh if not already done):
   ```bash
   source ".gobuildme/scripts/bash/common.sh" 2>/dev/null || \
   source "$GBM_ROOT/.gobuildme/scripts/bash/common.sh" 2>/dev/null || true
   DEPLOYMENT_MODE=$(get_mode 2>/dev/null || echo "single")
   ```

   **Skip** if `$DEPLOYMENT_MODE` is `single` or `monorepo`.

   **Cross-repo detection** (if `$DEPLOYMENT_MODE` is `workspace`):

   1. Extract `epic_slug` from request.md YAML frontmatter:
      ```bash
      EPIC_SLUG=$(sed -n '/^---$/,/^---$/p' "$FEATURE_DIR/request.md" | grep '^epic_slug:' | sed 's/^epic_slug:[[:space:]]*//' | tr -d "\"'")
      ```
   2. If `$EPIC_SLUG` is empty or missing → **skip** (not an epic feature)
   3. Locate the slice registry (`$GBM_ROOT` first, then `$WORKSPACE_ROOT`):
      ```bash
      GBM_ROOT=$(get_gobuildme_root 2>/dev/null || echo "")
      WORKSPACE_ROOT=$(get_workspace_root 2>/dev/null || echo "")
      REGISTRY=""
      if [ -n "$GBM_ROOT" ] && [ -f "$GBM_ROOT/.gobuildme/specs/epics/$EPIC_SLUG/slice-registry.yaml" ]; then
        REGISTRY="$GBM_ROOT/.gobuildme/specs/epics/$EPIC_SLUG/slice-registry.yaml"
      elif [ -n "$WORKSPACE_ROOT" ] && [ -f "$WORKSPACE_ROOT/.gobuildme/specs/epics/$EPIC_SLUG/slice-registry.yaml" ]; then
        REGISTRY="$WORKSPACE_ROOT/.gobuildme/specs/epics/$EPIC_SLUG/slice-registry.yaml"
      fi
      ```
      - **If registry not found** (`$REGISTRY` is empty): Display warning and **skip** cross-repo test considerations:
        ```
        ⚠️ Slice registry not found for epic: $EPIC_SLUG
        Searched: $GBM_ROOT/.gobuildme/specs/epics/ and $WORKSPACE_ROOT/.gobuildme/specs/epics/
        Skipping cross-repo test considerations (registry may not exist yet — run /gbm.request from workspace root).
        ```
   4. Read registry `mode` field — **only apply cross-repo test rules if `mode: cross_repo`**:
      ```bash
      REGISTRY_MODE=$(grep '^mode:' "$REGISTRY" | sed 's/^mode:[[:space:]]*//' | tr -d "\"'")
      ```
      - If `$REGISTRY_MODE` is not `cross_repo` (e.g., `local`, `cross_module`) → **skip** (epics can be local)

   If `mode: cross_repo` is confirmed, apply these rules:

   - **Scope test discovery to current repo**: Only discover and run tests within the current repository. Do not attempt to run tests in sibling repos.
   - **Contract tests**: If this slice exposes interfaces consumed by other slices:
     * Identify shared contracts (API schemas, event formats, shared types)
     * Create contract tests that validate this slice's outputs match the expected schema
     * Document contract test locations in implementation notes for sibling slice awareness
   - **Integration boundary tests**: For cross-repo dependencies:
     * Mock sibling repo interfaces at the boundary (HTTP clients, message consumers, shared libraries)
     * Do NOT import or reference code from sibling repos directly
     * Test with realistic payloads based on the epic's shared spec
   - **Test isolation**: Each repo's test suite must pass independently:
     * No cross-repo test fixtures or shared test utilities
     * Each repo owns its own test data and mocks
     * CI will run each repo's tests in isolation
<!-- DEEP APPENDIX END -->
<!-- DEEP APPENDIX START -->
5) **TDD Prerequisite Check** (MANDATORY - Validates TDD Contract):

   **Read TDD mode from config.yaml**:
   ```bash
   # Extract tdd_mode from config.yaml (default: strict)
   GIT_ROOT=$(git rev-parse --show-toplevel 2>/dev/null || pwd)
   CONFIG_PATH="$GIT_ROOT/.gobuildme/config.yaml"
   TDD_MODE=$(python3 -c '
import sys,yaml
try:
    d=yaml.safe_load(open(sys.argv[1],"r",encoding="utf-8")) or {}
    wf=d.get("workflow_enforcement",{}) if isinstance(d,dict) else {}
    print(str(wf.get("tdd_mode","strict")).strip().lower())
except Exception:
    print("strict")
' "$CONFIG_PATH" 2>/dev/null || echo "strict")
   if [[ -z "$TDD_MODE" ]]; then TDD_MODE="strict"; fi
   case "$TDD_MODE" in
     off|warn|batched|strict) ;;
     *) TDD_MODE="strict" ;;
   esac
   ```

   **If `tdd_mode` is `off`**:
   - Skip this TDD prerequisite check (no TDD guardrails)
   - Display: "tdd_mode is off - skipping TDD prerequisite check"

   **If `tdd_mode` is `warn`, `batched`, or `strict`**:
   - **Check for Existing Tests** (from /gbm.implement TDD cycle):
     * Check if test directory exists (e.g., `tests/`, `test/`, `__tests__/` based on language)
     * Count existing test files matching repository patterns
     * Verify tests were created during implementation phase (TDD RED-GREEN cycle)

   - **If NO tests found or test directory empty**:
     * 🔴 **WARNING**: "No tests found. TDD contract violated."
     * **Expected behavior**: Tests should have been created FIRST during `/gbm.implement` (Phase 2 - RED)
     * **Recommendation**:
       - "Return to `/gbm.implement` and follow TDD: write tests first (RED), then implement code (GREEN)"
       - "Tests created at this stage violate TDD principles and should be avoided"
     * **Autonomous remediation**:
       - In autonomous mode, do **not** stop here. Immediately reroute to `/gbm.implement`, create the missing RED tests there, then return through `/gbm.verify`.
       - In human-in-the-loop mode, surface the TDD violation clearly and hand control back to the operator.

   - **If tests exist** (expected path):
     * ✅ Proceed with test validation and coverage enforcement
     * Note: This command will fill coverage gaps, not create primary test suite
<!-- DEEP APPENDIX END -->
<!-- DEEP APPENDIX START -->
6) **Test Validation and Coverage Gap Filling** (MANDATORY):

   **PRIMARY: Validate Existing Tests** (created during /gbm.implement TDD cycle):
   - Scan existing test suite structure and organization
   - Identify test coverage patterns and naming conventions
   - Validate tests follow architectural patterns and technology stack conventions
   - Map existing tests to acceptance criteria (AC traceability)
   - Identify coverage gaps by comparing existing tests against ACs

   **SECONDARY: Fill Coverage Gaps** (only if gaps identified):

   Add missing tests ONLY for uncovered acceptance criteria:
   - **Acceptance Criteria Gap Tests**: Add tests for ACs without coverage:
     * **Happy Path Tests**: One test per uncovered AC-XXX in `tests/acceptance/happy-path/`
     * **Error Handling Tests**: One test per uncovered AC-EXX in `tests/acceptance/error-handling/`
     * **Edge Case Tests**: One test per uncovered AC-BXX in `tests/acceptance/edge-cases/`
     * **Performance Tests**: One test per uncovered AC-PXX in `tests/acceptance/performance/`
     * **Security Tests**: One test per uncovered AC-SXX in `tests/acceptance/security/`
   - **Contract Tests**: Add only if endpoints lack contract test coverage
   - **Integration Tests**: Add only if scenarios from `quickstart.md` lack coverage
   - **Unit Tests**: Add only for critical logic paths missing tests

   **Architecture-Specific Gap Filling**:
   - **Boundary Tests**: Add if architectural boundaries lack validation tests
   - **Integration Point Tests**: Add if system integration points lack coverage
   - **Security Architecture Tests**: Add if security patterns lack validation tests
   - **Technology Stack Tests**: Use frameworks and patterns from documented technology stack

   **Gap-Filling Guidelines**:
   - Respect existing naming, layout, and fixture patterns
   - New tests should verify actual implementation behavior (not theoretical RED state)
   - Map each new test to its corresponding AC ID for traceability
   - Minimize new test creation - only add what's genuinely missing
<!-- DEEP APPENDIX END -->

7) Run the suite
   - Prefer the repo's normal test entrypoint. If DevSpace is present and a `run test` task exists, prefer `devspace run test`.
   - Then execute {SCRIPT} on the host as the broad verify run. Capture the exact passing command strings; they become `local_test_commands`.
   - If coverage or AC traceability is incomplete, add the smallest missing tests, rerun, and keep the final passing commands exact.

8) Coverage and AC gate
   - Verify every AC in `spec.md` has at least one real proof path.
   - Use `$COVERAGE_THRESHOLD` from the active personas; if unavailable, fall back to `plan.md` or `85%`.
   - If coverage is low, add focused tests and rerun. Do **not** count placeholder or skipped tests as coverage.

9) **Canonical Verify Production** (MANDATORY)

   - Run the repo-local launcher after the suite:
     - Bash: `.gobuildme/scripts/bash/gbm-cli.sh verify run --feature-dir "$FEATURE_DIR" --json`
     - PowerShell: `.gobuildme/scripts/powershell/gbm-cli.ps1 verify run --feature-dir "$FEATURE_DIR" --json`
   - This is the primary verify path. It records `local_test_commands`, writes `.gobuildme/test-results/<feature>/test-output.md`, materializes `validation/end-state-verification.json`, writes `$FEATURE_DIR/validation/tests-checker.json`, and derives `$FEATURE_DIR/validation/runtime-reality.json`.
   - It refreshes core validation artifacts: `$FEATURE_DIR/validation/spec-validate-output.json`, `$FEATURE_DIR/validation/spec-consistency-output.json`, `$FEATURE_DIR/validation/scope-validation.json`, `$FEATURE_DIR/validation/policy-validation.json`, `$FEATURE_DIR/validation/constitution-clause-review.json`, `$FEATURE_DIR/validation/locked-decisions-validation.json`, `$FEATURE_DIR/validation/ai-slop-validation.json`, `$FEATURE_DIR/validation/loc-validation.json`.
   - When applicable it also refreshes `$FEATURE_DIR/validation/constitution-clause-agentic-review.json`, `$FEATURE_DIR/validation/constitution-prose-review.json`, `$FEATURE_DIR/validation/locked-decisions-semantic-review.json`, `$FEATURE_DIR/validation/oss-licensing-validation.json`, `$FEATURE_DIR/validation/verify-findings.json`, and `$FEATURE_DIR/validation/architecture-freshness.json`.
   - If you executed additional passing commands that are not already declared in the end-state plan, pass them with repeated `--local-test-command "<exact command>"`.
   - If `validation/implement-checker.json` records `architecture_impact: detected`, run `/gbm.architecture` first and then rerun verify.
   - Do **not** hand-edit `tests-checker.json`, `runtime-reality.json`, or other verify-owned `validation/*.json` files to freshen verify for the current HEAD.

10) Proof binding and repair rules
   - `verification_evidence` text is only the human-readable breadcrumb.
   - Every passing proof item must also have a resolvable locator on either `verification_method.locator` or `verification_evidence.locator`.
   - Every passing proof item must declare `evidence_mode`: `unit`, `integration`, `integration_mocked`, `fixture`, `db_backed`, `browser_render`, `browser_flow`, `runtime`, `live_contract`, `live_contract_skipped`, `manual`, or `legacy`.
   - Mocked evidence is supporting evidence only. If a required behavior calls an external service (OpenAI, Stripe, SendGrid, Twilio, Slack, GitHub, Google, AWS) and the matching real credential is present, at least one passing proof item for that service must declare `evidence_mode=live_contract`; multi-provider features must also set `external_service`.
   - Do not mark an external-service EST passed using only `integration_mocked`, `fixture`, or `browser_render`; if credentials are absent, record `live_contract_skipped` separately.
   - If `/gbm.verify` returns proof diagnostics such as `reason_code`, `error_path`, or `schema_ref`, repair only the exact field it identifies.
   - Use:
     - `gobuildme harness schema verification-matrix --json`
     - `gobuildme harness schema tests-checker --json`
     - `gobuildme harness derive runtime-reality --feature-dir "$FEATURE_DIR"`
   - Do **not** hand-author the final JSON when the helper is available.
   - Repair-only fallback:
     ```bash
     gobuildme harness schema tests-checker --json > /tmp/tests-checker.schema.json
     # repair the declared suites/source artifacts identified by the schema diagnostics,
     # then rerun canonical verify with fresh command execution
     .gobuildme/scripts/bash/gbm-cli.sh verify run --feature-dir "$FEATURE_DIR" --json
     ```
   - `--payload-file` and `--no-execute` are explain/advisory-only for verify; they must never certify a successful `/gbm.verify`.
   - `gobuildme policies validate --stage code --active --update-matrix --json` remains the canonical policy sync surface and must update `verification-matrix.json`.
   - If `/gbm.tasks` seeded advisory `policy_items`, treat `/gbm.verify` as the authoritative refresh that replaces those seed results with current post-code evidence.
  - If `validation/verify-findings.json` is `blocking`, write all `CRITICAL`/`HIGH` findings to `$FEATURE_DIR/tasks.md` under `## Verify Follow-ups` using canonical task lines like `[ ] [AI-Verify][<SEVERITY>][<CATEGORY>] <finding summary>`.
  - In autonomous mode, do **not** stop after writing verify follow-ups. Immediately reroute in this same turn:
    - `/gbm.iterate` when the blocking finding means request/spec/plan/tasks/scope or locked decisions must change
    - otherwise `/gbm.implement`, then return through `/gbm.verify`
  - Only stop honestly when a true operator-action blocker exists (for example pending visual approval or checked runtime requirements).

11) End-state and runtime proof contract
   - `plan.md -> ## End-State Verification Plan` and `spec.md -> ## End-State Verification Outcomes` must stay in one-to-one alignment.
   - Every declared suite must be `Required = Yes`.
   - Every declared suite command must appear exactly in `local_test_commands`.
   - `validation/runtime-reality.json` must be current-HEAD proof derived from the declared executable suites. If any required executable suite is missing, failed, stale, or only exists as prose, `/gbm.verify` fails.
   - `validation/spec-validate-output.json`, `validation/spec-consistency-output.json`, and `validation/architecture-freshness.json` must be produced by the canonical verify/architecture helpers. Do not replace failed `.txt` command output with hand-written passing JSON.
   - Treat frontend/browser-facing features as requiring at least one declared `ui_e2e` suite.
   - For every passed `ui_e2e`/`browser` suite entry in `validation/end-state-verification.json`, record `surface_paths`, `environment_profile`, `environment_inputs`, `browser_evidence.visited_paths`, `browser_evidence.artifacts`, `browser_evidence.test_targets`, and `browser_evidence.start_command`.
   - `ui_e2e`/`browser` suites marked `environment_profile=clean` must represent a user-like startup path, not an inline override or stubbed setup.
   - Clean `browser_evidence.start_command` values must reflect the normal repo startup path.
   - `browser_evidence.test_targets` must not contain skipped placeholder suites like `test.skip(...)`, `describe.skip(...)`, `it.skip(...)`, or `pytest.skip(...)`.
   - If `request.md` or `spec.md` names explicit routes like `/admin`, `/blog`, or `/settings`, the clean UI/browser suites must cover those exact paths.
   - If a suite declares `Visual Assertions = screenshot_compare` or `visual_regression`, the matching verify entry must include distinct `visual_evidence.baseline_artifact`, `visual_evidence.current_artifact`, `visual_evidence.comparison_artifact`, and `visual_evidence.approval_state`.
   - First-run candidate baselines must stay pending; do **not** report the suite as `passed` until comparison evidence exists against an approved baseline.
   - Do not self-mark UI/browser proof as passed by pointing `proof_items[*]` at ad hoc markdown written during verify.

12) Quality review and output
   - After tests pass, automatically run `/gbm.qa.review-tests`.
   - Summarize coverage, AC coverage counts, any remaining gaps, and the exact commands that actually passed.
   - Do **not** rewrite the successful command into a different working-directory variant afterward.

13) Hallucination guard
   - Before marking `/gbm.verify` complete, make sure the code under test actually exists, imports resolve to real modules, and assertions verify real behavior instead of invented symbols or placeholder flows.
<!-- DEEP APPENDIX END -->
---

Rules and conventions
- Follow the repository's Codebase Profile and Compatibility Constraints from the plan.
- Keep tests small, deterministic, and isolated; prefer dependency injection over global state.
- Use existing fixtures/mocks when present; add new ones under the repo's testing conventions.
---
<!-- DEEP APPENDIX START -->
## Capture Testing Lessons (Optional - Test Failures & Edge Cases)

Capture at most 1-2 HIGH/MEDIUM lessons when testing reveals a real pattern, anti-pattern, brittleness, or missing acceptance-criteria coverage. Skip lesson capture when the run was routine. Use the shared lessons surfaces already installed in the repo; lesson capture is always non-blocking in `/gbm.verify`.
<!-- DEEP APPENDIX END -->
---
<!-- DEEP APPENDIX START -->
## Persona-Aware Continuation

13) **Mark Verify Tasks Complete** (MANDATORY):
  - Only do this when `validation/verify-findings.json` is `clean` or `warnings`. If it is `blocking`, write `## Verify Follow-ups`, leave T1-T3 unchecked, and in autonomous mode reroute immediately through the canonical remediation path instead of stopping.
   - Update `$FEATURE_DIR/tasks.md` by marking the Verify tasks complete:
     - T1: Run full test suite and verify all tests pass
     - T2: Validate test coverage meets requirements
     - T3: Validate test quality
   - Report: `✅ Marked X Verify tasks complete in tasks.md`

Use `.gobuildme/templates/reference/persona-next-steps.md` for the detailed persona matrix. The default route after successful verify is `/gbm.review`; only route to `/gbm.qa.review-tests` when the active persona or repo workflow explicitly requires the QA branch of review work. For legacy projects that still lack a real test harness, bootstrap it before claiming verify is complete.
<!-- DEEP APPENDIX END -->
## Final Step: Clean State Validation & Progress Notes (MANDATORY)

Before ending this session, you MUST ensure clean state AND update progress notes.
### Part 1: Clean State Checklist (REQUIRED before stopping)

```bash
# 1. Check for uncommitted changes
echo "=== Git Status ==="
if [ -n "$(git status --porcelain 2>/dev/null)" ]; then
    echo "❌ UNCOMMITTED CHANGES - commit or stash before stopping"
    git status --short
else
    echo "✓ Clean - no uncommitted changes"
fi

# 2. Final test run to confirm all pass
echo "=== Final Test Run ==="
if [ -f "$REPO_ROOT/package.json" ]; then
    npm test && echo "✓ All tests pass" || echo "❌ Tests failing"
elif [ -f "$REPO_ROOT/pyproject.toml" ]; then
    pytest && echo "✓ All tests pass" || echo "❌ Tests failing"
elif [ -f "$REPO_ROOT/Makefile" ] && grep -q "^test:" "$REPO_ROOT/Makefile"; then
    make test && echo "✓ All tests pass" || echo "❌ Tests failing"
fi
```
### ❌ NEVER end session with:
- Uncommitted changes
- Failing tests
- Outdated progress notes
### ✅ ALWAYS end session with:
- Clean `git status`
- All tests passing
- Progress notes capturing session work
---
### Part 2: Update Progress Notes

1. **Create or Update Progress File** at `$FEATURE_DIR/verification/gbm-progress.txt`:
   - If file doesn't exist: Create it using the template at `.gobuildme/templates/gbm-progress-template.md`
     * Replace placeholders: `{{FEATURE_NAME}}`, `{{PERSONA_ID}}`, `{{PARTICIPANT_PERSONAS}}`
     * Set initial task counts from tasks.md
   - Add new session entry at TOP of Session History section (follow template instructions)
   - Update Summary section with current task counts

2. **Session Entry Content** (add for each session):
   - Session number and timestamp
   - Status (in-progress, completed, blocked)
   - Current phase (Verify)
   - Tasks completed this session (T1, T2, T3 testing tasks)
   - Issues encountered and resolutions
   - Verification results (coverage %, tests passed)
   - Next steps in priority order
   - Notes for next session (important context)

3. **Checkpoint Progress State** (no mandatory delivery-branch commit):
   ```bash
   # Preferred: write git-backed checkpoint ref (if harness command exists)
   gobuildme harness progress-checkpoint <feature> \
     --command-name gbm.verify \
     --next-command gbm.review \
     --persona <persona>
   ```
   - If `progress-checkpoint` is unavailable, update only:
     - `$FEATURE_DIR/verification/gbm-progress.txt`
   - Do **not** require a dedicated progress-notes commit on the delivery branch.

**Why this matters**: Progress notes enable the next agent/session to resume exactly where you left off without wasting tokens rediscovering state.

- **CRITICAL**: Use the EXACT `command_id` value you captured in step 1. Do NOT use a placeholder or fake UUID.
14) Track command complete and trigger auto-upload:
    - Prepare results JSON per schema `docs/technical/telemetry-schemas.md#gbm-tests` (include error details if command failed)
    - Run `.gobuildme/scripts/bash/post-command-hook.sh --command "gbm.verify" --status "success|failure" --command-id "$command_id" --feature-dir "$FEATURE_DIR" --results "$results_json" --quiet` (add `--error "$error_msg"` if failures occurred)
    - This handles both telemetry tracking AND automatic spec upload (if enabled in config.yaml)
    - Run this only **after** the mandatory clean-state and progress-note steps above are complete.
    - If track-complete fails with "Command ID not found", you used the wrong command_id. Go back and check step 1 output.
    - If `post-command-hook.sh` exits non-zero, `/gbm.verify` failed. Do **not** print success, completion percentages, `all ACs verified`, or recommend `/gbm.review` after that point.
## Optional: Spec Repository Upload

After updating `tasks.md` with Verify completion markers (T1-T3), you can optionally upload the spec directory:

→ `/gbm.upload-spec` - Upload specs to S3 for cross-project analysis and centralized storage

*Requires AWS credentials. Use `--dry-run` to validate access first.*

Continuation Routing (only after the hook succeeds):

Read `.gobuildme/config.yaml` and inspect `harness.execution_mode` before presenting next-step guidance.

**Autonomous mode**:
- Continue directly to `/gbm.review` in the same turn when verify passed and no true blocker class or gate failure exists.
- Do **not** ask the user to run `/gbm.review` manually when it is already the mandatory continuation.
- If the next phase command text is not already loaded by the host, load it yourself from the generated command pack or `.gobuildme/templates/commands/<next>.md` and execute it immediately in this same turn.
- Do **not** claim `/gbm.review` "requires its own invocation", is "too large to continue inline", should wait for a "fresh session", or should stop at a "phase boundary" when no true blocker class or gate failure exists.
- If you stopped incorrectly and the user later says `continue`, resume from the canonical next phase; do **not** rerun `/gbm.verify` unless the verification artifacts are actually invalid and must be rebuilt.
- If verify failed or produced blockers, do **not** present verify as complete. In autonomous mode, reroute immediately to the canonical remediation phase (`/gbm.iterate`, `/gbm.implement`, `/gbm.verify`, or `/gbm.architecture`) and continue in the same turn unless a true operator-action blocker exists.
- Do **not** end with human-mode phrasing such as `Next (human-in-the-loop ...)`, `Run /gbm.review when ready`, `Would you like me to continue`, or any `when ready` wording in this mode.

**Human-in-the-loop mode**:
- Ask the operator to inspect the generated content before running the next command.
- Running the next command counts as approval + responsibility acceptance; no extra confirmation prompt is required.
- Core workflow: → `/gbm.review` (comprehensive quality gate - Phase 9)

**Optional preflight check:**
- `/gbm.preflight` — Quick validation (lint, type, tests, coverage) before formal review

**Not ready?**
- Fix failing tests by correcting test code or implementation
- Re-run `/gbm.implement` if implementation needs fixes
- Manually edit test files to improve coverage
- Re-run `/gbm.verify` to regenerate tests from updated spec

**Scope changed or session interrupted?**
- → `/gbm.iterate` — if requirements or spec changed during testing
- → `/gbm.resume` — if the session was interrupted mid-test-run
