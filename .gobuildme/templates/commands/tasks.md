---
description: Generate an actionable, dependency-ordered tasks.md for the feature based on available design artifacts.
skills:
  - name: "gbm-vertical-slicing"
    mode_policy: { full: "required", lite: "off", quickfix: "off" }
scripts:
  sh: scripts/bash/check-prerequisites.sh --json --require-design-quality --require-plan-quality
  ps: scripts/powershell/check-prerequisites.ps1 -Json -RequireDesignQuality -RequirePlanQuality
artifacts:
  - path: "$FEATURE_DIR/tasks.md"
    description: "Dependency-ordered task breakdown with specific file paths and parallel execution guidance. Metadata is automatically recorded for audit trail (created timestamp, author, artifact path)."
  - path: "$FEATURE_DIR/scope.json"
    description: "Scope manifest derived from tasks.md (allowed files/patterns + rationale for each change)."
  - path: "$FEATURE_DIR/verification/verification-matrix.json"
    description: "Verification matrix for acceptance criteria tracking and proof-of-truth evidence in full mode"
  - path: "$FEATURE_DIR/verification/verification-matrix.lock.json"
    description: "Tamper-evident lock file for the verification matrix acceptance-criteria baseline."
---

## Output Style Requirements (MANDATORY)

**Task Descriptions**:
- One-line task descriptions (action + target + file path)
- No explanations of "why" - that's in plan.md
- File paths inline with task, not in separate notes
- Subtask descriptions: 10 words max

**Task Structure**:
- Hierarchical numbering only (1, 1-1, 1-1-1)
- No prose between task groups - use headers
- Parallel markers [P] at end of line, not explained
- Dependencies shown by ordering, not prose explanations

**Phase Headers**:
- Phase name + one-sentence purpose
- No multi-paragraph phase introductions
- No restating TDD principles in each phase
For complete style guidance, see .gobuildme/templates/_concise-style.md

## Non-Code Artifact Safety (MANDATORY)

- When writing `tasks.md`, `scope.json` companion notes, verification planning notes, or other non-code markdown artifacts, avoid verbatim unsafe call signatures or exploit payload strings.
- Some repos run write-time security hooks on docs as well as code. Describe risks semantically instead, using phrasing like "dynamic code evaluation", "shell-string command execution", "unsanitized HTML rendering", or "unsafe deserialization".
- Do not include literal risky code snippets in these artifacts unless the user explicitly asks for exact tokens.

## Branch Handoff (MANDATORY)

- `/gbm.tasks` still belongs to the pre-implementation planning path. It may run on the current branch, including a protected branch, using the request-time feature directory.
- Do **not** create or switch to a feature branch just to generate `tasks.md` or `scope.json`. Branch enforcement starts at `/gbm.implement`.

The user input to you can be provided directly by the agent or as a command argument - you **MUST** consider it before proceeding with the prompt (if not empty).

User input:

$ARGUMENTS

**Script Output Variables**: The `{SCRIPT}` output above provides key paths. Parse and use these values:
- `FEATURE_DIR` - Feature directory path (e.g., `.gobuildme/specs/<feature>/` or `.gobuildme/specs/epics/<epic>/<slice>/`)
- `AVAILABLE_DOCS` - List of available documentation files in the feature directory
- `SKILLS_DIR` - Agent-specific skills directory (e.g., `.claude/skills` for Claude, `.augment/skills` for Auggie)

1. Track command start:
   - Run `.gobuildme/scripts/bash/get-telemetry-context.sh --track-start --command-name "gbm.tasks" --feature-dir "$FEATURE_DIR" --parameters "$(.gobuildme/scripts/bash/build-telemetry-parameters.sh "$ARGUMENTS")" --quiet` from repo root.
   - **CRITICAL**: Capture the JSON output and extract the `command_id` field. Store this value - you MUST use it in the final step for track-complete.
   - Example: If output is `{"command_id": "abc-123", ...}`, store `command_id = "abc-123"`
   - Initialize error tracking: `script_errors = []`

2. Run `{SCRIPT}` from repo root and parse FEATURE_DIR and AVAILABLE_DOCS list. All paths must be absolute.
   - For single quotes in args like "I'm Groot", use escape syntax: e.g 'I'\''m Groot' (or double-quote if possible: "I'm Groot").

3. **Load Context via Skills Registry**:
   a. Read `$SKILLS_MANIFEST_PATH` (compact registry, <5KB)
   b. **REQUIRED** (load only if they exist):
      - `$CONSTITUTION_PATH` — governance rules
      - `$FEATURE_DIR/plan.md` — implementation plan (REQUIRED)
      - `$FEATURE_DIR/spec.md` — feature specification (REQUIRED). After loading, check YAML frontmatter:
        * **artifact_type check**:
          - If `artifact_type: spec` → minimal prospective spec. **BLOCK**: `❌ spec.md is still a minimal prospective artifact (artifact_type: spec). Run /gbm.specify first.`
          - If `artifact_type` missing → legacy spec, proceed normally
          - If `artifact_type: specify` → continue to workflow_mode check below
        * **workflow_mode check** (only when `artifact_type: specify`):
          - If `workflow_mode: lite` or `workflow_mode: quickfix` → compact spec from escalated workflow. **BLOCK**: `❌ spec.md was created in lite/quickfix mode and lacks full specification structure. Run /gbm.specify to expand it before generating tasks.`
          - If `workflow_mode: full` or `workflow_mode` missing → proceed normally
      - `$FEATURE_DIR/request.md` — original user request
   c. **ON-DEMAND** (check registry `.exists` before loading):
      - Architecture → check `gobuildme-architecture` skill, load specific file needed
      - Entities → check `gobuildme-feature-specs` for `data-model.md`
      - Persona guidance → load active persona YAML from `gobuildme-personas`
      - Contracts → `$FEATURE_DIR/contracts/` (if exists)
      - Research → `$FEATURE_DIR/research.md` (if exists)
      - Quickstart → `$FEATURE_DIR/quickstart.md` (if exists)
      - External references → `$FEATURE_DIR/docs/references/` (if exists, non-blocking)

      **Note**: Not all projects have all documents (CLI tools might not have contracts/, simple libraries might not need data-model.md). Generate tasks based on what's available.

      **Architecture** (when needed for this command):
      - Check `gobuildme-architecture` skill exists in registry
      - If exists: load needed files via `gobuildme harness search "architecture" --json`
      - **BLOCKING**: If codebase exists but no architecture files found → Stop and display: "❌ Architecture required. Run `/gbm.architecture` first."

   d. **SEARCH**: `gobuildme harness search "<query>" --feature <name> --json`
   e. **RULE**: Load ONLY what the current task needs. Never eagerly load all available artifacts.

3.5. **Vertical Slicing Discipline** (MANDATORY — `gbm-vertical-slicing`):

Before generating tasks, load `gbm-vertical-slicing` via the `Skill` tool (name: `gbm-vertical-slicing`) or from `$SKILLS_DIR/gbm-vertical-slicing/SKILL.md` / `skills/gbm-vertical-slicing/SKILL.md`. This skill enforces vertical over horizontal decomposition — each task should deliver a thin, end-to-end slice of functionality rather than a horizontal layer (e.g., "all models first, then all routes, then all tests").

- **Always active** in full mode. The skill is required.
- Apply vertical slicing to every task group: each top-level task should touch all layers needed for that slice (model + route + test + UI if applicable).
- Write receipt immediately after disposition:
  - Bash: `$GBM_ROOT/.gobuildme/scripts/bash/write-skill-receipt.sh --feature-dir "$FEATURE_DIR" --command "gbm.tasks" --phase "phase1" --skill "gbm-vertical-slicing" --required true --mode-policy "required" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|missing|failed>" --summary "<one-line outcome>" --artifact "$FEATURE_DIR/tasks.md" --json`
  - PowerShell: `$GBM_ROOT/.gobuildme/scripts/powershell/write-skill-receipt.ps1 --feature-dir "$FEATURE_DIR" --command "gbm.tasks" --phase "phase1" --skill "gbm-vertical-slicing" --required true --mode-policy "required" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|missing|failed>" --summary "<one-line outcome>" --artifact "$FEATURE_DIR/tasks.md" --json`
- **If both skill paths are missing**: block with `❌ gbm-vertical-slicing skill is required in full mode. Install/create the skill and re-run /gbm.tasks.`

4. Generate tasks following the template:
   - Use `.gobuildme/templates/tasks-template.md` as the structural guide
   - Replace ALL placeholder descriptions `{TASK_DESCRIPTION}`, `{SUBTASK_DESCRIPTION}`, `{SUB_SUBTASK_DESCRIPTION}` with actual implementation-specific tasks
   - **CRITICAL**: Agent must determine ALL specific task details based on the feature request:
     * **What** needs to be implemented (specific components, files, functions)
     * **Where** implementation should go (exact file paths and locations)
     * **How** tasks should be broken down (appropriate detail level for complexity)
     * **Dependencies** between tasks and subtasks

5. **Multi-Level Task Breakdown** (CRITICAL):
   - **Numbered tasks using hierarchical IDs**: use markdown checkboxes with hierarchical IDs such as `- [ ] 1`, `- [ ] 1-1`, `- [ ] 1-1-1`, `- [ ] 1-2`, `- [ ] 2`, etc.
   - **Break down complex tasks**: If a task involves multiple steps or components, create subtasks
   - **Add detail levels as needed**: Use 3-4 levels deep when complexity requires it
   - **Group related subtasks**: Keep related implementation steps under the same parent task
   - **Include file paths**: Specify exact file paths for each subtask when applicable
   - **Agent determines specificity**: Replace ALL generic placeholders with actual implementation details

6. **Architecture-Aware Task Generation** (MANDATORY):
   - **Follow architectural patterns**: Generate tasks that implement established architectural patterns
   - **Respect technology stack**: Use technologies and frameworks from documented technology stack
   - **Include integration tasks**: Add tasks for integration with existing system components
   - **Security implementation tasks**: Include security tasks based on security architecture patterns
   - **Architectural compliance tasks**: Add tasks to validate architectural boundary compliance

   **Standard Task Rules**:
   - Each contract file → contract test task marked [P]
   - Each entity in data-model → model creation task marked [P]
   - Each endpoint → implementation task (not parallel if shared files)
   - Each user story → integration test marked [P]
   - Different files = can be parallel [P]
   - Same file = sequential (no [P])

   **Architecture-Specific Task Rules**:
   - Integration points → integration implementation and testing tasks
   - Security requirements → authentication/authorization implementation tasks
   - New architectural patterns → pattern implementation and validation tasks
   - External service integrations → integration setup and testing tasks

   **Documentation Task Rules** (MANDATORY):
   - ALWAYS include implementation documentation task as final task in Polish phase
   - Task description: "Create complete implementation documentation in .docs/implementations/<feature>/implementation-summary.md"
   - Dependencies: All implementation tasks must complete before documentation task
   - NOT parallel [P] - must run after everything else is complete
   - File path: .docs/implementations/<feature>/implementation-summary.md
   - Cross-reference: Must link to planning documents in $FEATURE_DIR/ for context

   **End-State Verification Task Rules** (MANDATORY):
   - Read `plan.md -> ## End-State Verification Plan` and create explicit tasks for every declared suite.
   - Required suites belong in the TDD phase first (create them red) and in the Verify phase again (run them green).
   - The Verify phase must include a task to write `validation/end-state-verification.json`.
   - If any declared suite proves screenshot-comparison visual regression, include explicit Verify work to produce the machine-readable `visual_evidence` payload: `baseline_artifact`, `current_artifact`, `comparison_artifact`, and `approval_state`.
   - The planned visual proof must use three distinct files: approved baseline, current run capture, and diff/report artifact. Do not plan a single screenshot path to satisfy all three fields.
   - First-run visual suites may create candidate baselines, but they must be planned as `pending_manual` until approved comparison evidence exists; do not treat candidate capture as a passing final state.
   - Every declared end-state suite is required. Do not defer any suite silently; if one cannot pass in this slice, the plan is wrong and must be corrected before tasks are finalized.

   **Definition of Done Mapping Rules** (MANDATORY):
   - If `request.md`, `spec.md`, or resolved docs under `$FEATURE_DIR/docs/references/` contain `## Definition of Done` or `## DoD`, add a `## Definition of Done Mapping` section to `tasks.md`.
   - Use the exact table columns from the template: `DoD Item | Covered By Task IDs | Planned Proof / Evidence`.
   - Map every explicit source DoD item to concrete task IDs plus the proof artifact, suite, or document that will demonstrate completion.
   - Do not collapse multiple explicit source DoD items into a single generic row.
   - If no explicit source DoD exists beyond the acceptance criteria, keep the section and replace the placeholder with a single row stating that there are no additional DoD items.

7. **Order tasks by dependencies**:

   **Read `tdd_mode`**: Check `.gobuildme/config.yaml` under `workflow_enforcement` for `tdd_mode`. Default to `strict` if the key is missing. Values: `off`, `warn`, `batched`, `strict`. **Print the resolved value**: `ℹ️  tdd_mode: <resolved_value> (from config)` — so misconfiguration is immediately visible.

<!-- DEEP APPENDIX START -->
   Use deterministic parsing (strip quotes/comments, validate enum):
   ```bash
   # Resolve tdd_mode from config.yaml workflow_enforcement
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
   echo "ℹ️  tdd_mode: $TDD_MODE (from config)"
   ```

   **If `tdd_mode` is `warn`, `batched`, or `strict`** — use TDD-first ordering:
   - `batched` is for greenfield/bootstrap slices where RED/GREEN/REFACTOR evidence is slice-bound rather than task-bound. It still requires `validation/tdd-events.jsonl` with command evidence and a `tradeoff_justification`; it is not an excuse to skip TDD evidence.
   1. **Setup Phase** - Initialize project structure and dependencies first
   2. **Test Files Phase** (RED) - Create test files with all test cases from spec.md
      - Create test file structure (directory layout)
      - Write all unit test cases (red - they fail)
      - Write all integration test cases (red - they fail)
      - Write all contract test cases (red - they fail)
      - Do NOT implement code yet - tests should FAIL at this point
   3. **Implementation Phase** (GREEN) - Write code to pass tests
      - Create models/entities (to pass unit tests)
      - Create services (to pass integration tests)
      - Create endpoints/APIs (to pass contract tests)
      - Run tests after each component - watch RED → GREEN
   4. **Refactoring Phase** - Improve code while keeping tests passing
      - Extract common patterns
      - Optimize performance
      - Improve readability
      - Verify all tests still pass after refactoring
   5. **Integration Phase** - Cross-component integration
      - Connect components together
      - Add integration tests
      - Test full workflows
   6. **Polish Phase** - Final quality checks
      - Performance optimization
      - Security review
      - Logging and monitoring
   7. **Documentation Phase** - Implementation documentation
      - Document implementation decisions
      - Reference planning documents
      - Create architecture diagrams if needed

   **Key Principle (TDD)**: Tests are CREATED BEFORE implementation code, not after
   - Models before services (both have tests first)
   - Services before endpoints (both have tests first)
   - Core before integration (both have tests first)

   **If `tdd_mode` is `off`** — use dependency-first ordering (no tests-before-code requirement):
   1. **Setup Phase** - Initialize project structure and dependencies first
   2. **Implementation Phase** - Write code in dependency order (models → services → endpoints/APIs)
   3. **Test Phase** - Write tests alongside or after implementation (co-located with code, not a separate phase)
   4. **Integration Phase** - Cross-component integration and integration tests
   5. **Polish Phase** - Final quality checks (performance, security, logging)
   6. **Documentation Phase** - Implementation documentation

   Tasks still include tests — they are just co-located with implementation tasks, not a separate RED phase before implementation.

   **Slice-Aware Test Scheduling (Multi-PR Epics)**

   When an epic spans multiple PRs/slices, tests MUST be scheduled in the slice where the feature is implemented:

   **Rule**: Only create tests that CAN PASS in the current slice.

   | Slice | Implementation | Tests to Create |
   |-------|----------------|-----------------|
   | Slice 1 | User model | User model unit tests |
   | Slice 2 | User service | User service tests (can now test model + service) |
   | Slice 3 | User API | API integration tests (can now test full stack) |

   **DO NOT**:
   - Create tests for Slice 3 features in Slice 1 (they will fail)
   - Merge PRs with intentionally failing tests
   - Use `@skip` or `xit` for tests that should pass in this slice

   **Test Plan by Slice** (add this subsection to tasks.md when in sliced epic):
   ```markdown
   ## Test Plan by Slice

   ### This Slice (tests that WILL pass)
   - [ ] Test A - tests feature X implemented in this slice
   - [ ] Test B - tests feature Y implemented in this slice

   ### Deferred to Future Slices
   - Slice 2: Tests for feature Z (not yet implemented)
   - Slice 3: Integration tests (requires all components)
   ```

   **Note**: This applies to **full workflow only**. Lite and quickfix workflows are silent.
<!-- DEEP APPENDIX END -->

8. Include parallel execution examples:
   - Group [P] tasks that can run together
   - Show actual Task agent commands

9. **Architecture Boundary Validation**:
   - Ensure tasks respect architectural layering (e.g., no services→api dependencies)
   - Validate that implementation tasks don't violate forbidden couplings
   - Check that data model changes include proper migration tasks
   - Verify that integration tasks respect service boundaries
   - Flag any tasks that might require architectural changes or constitutional amendments

8a. Run validation (non-destructive):
    - Execute `scripts/bash/validate-architecture.sh` (or PowerShell twin) from repo root.
    - If validation fails, revise the task plan (or the design) to eliminate boundary violations before proceeding.

8b. **Load Persona-Specific Task Guidance** (if configured):
    - Check if persona is configured: `$GBM_ROOT/.gobuildme/config.yaml` for `personas.default_persona` (repo-level first), then `$WORKSPACE_ROOT/.gobuildme/config.yaml` (workspace fallback)
    - If persona is set: Read corresponding task partial from `.gobuildme/templates/personas/partials/<persona>/tasks.md`
    - Available personas: backend_engineer, frontend_engineer, fullstack_engineer, qa_engineer, data_engineer, data_scientist, ml_engineer, sre, security_compliance, architect, product_manager, maintainer
    - Apply persona-specific task breakdown guidance when generating tasks
    - If no persona configured: Use general task generation approach

10. **Add Metadata Frontmatter** (MANDATORY):
   - When creating tasks.md, ADD this YAML frontmatter structure at the top:

   ```markdown
   ---
   description: "[One-line summary of task breakdown for implementation]"
   metadata:
     feature_name: "[BRANCH_NAME from plan, without special chars]"
     artifact_type: tasks
     created_timestamp: "[GENERATE: Current date/time in ISO 8601 format YYYY-MM-DDTHH:MM:SSZ]"
     created_by_git_user: "[Run: git config user.name - extract the result here]"
     input_summary:
       - "[Task phase 1 or category 1]"
       - "[Task phase 2 or category 2]"
       - "[Task phase 3 or category 3]"
       - "[Continue with 5-10 total task phases/categories]"
   ---

   # [Feature Name] Tasks

   [Rest of tasks content...]
   ```

   **Metadata Field Details:**
   - `feature_name`: Extract from BRANCH_NAME (must match request.md, specify.md, and plan.md)
   - `created_timestamp`: Generate current timestamp in ISO 8601 format with Z suffix
   - `created_by_git_user`: Get from `git config user.name` - use the git username
   - `input_summary`: **CRITICAL - Extract 5-10 key points ONLY from the USER INPUT (not from tasks content):**
     * Review the user input provided when `/gbm.tasks` was invoked (or load from request.md/spec.md/plan.md)
     * Extract the main task breakdown preferences/constraints the user specified
     * Example: If user requested "prioritize unit tests first" → extract "Unit tests must be written before implementation"
     * Example: If user said "parallel tasks for independent components" → extract "Enable parallel execution for independent tasks"
     * **IF user provided NO input to tasks**: Set `input_summary: []` (empty array) or reference plan.md input_summary
     * DO NOT extract from the task phases/categories you created - those are generated content
     * Extract ONLY what the user explicitly asked for in their tasks request
     * Match user requirements, not task structure or breakdown you created

11. Create FEATURE_DIR/tasks.md with:
   - A `## Task Scope (PR Slice Only)` section at the top:
     * Epic Link/Name (optional)
     * PR Slice (`standalone` or `N/M`)
     * “This PR Delivers (In-Scope)” bullets
     * “Deferred to Future PRs (Do Not Implement Here)” bullets
   - **Rule**: tasks.md MUST be slice-scoped so `/gbm.review` can pass honestly for this PR.
   - Correct feature name from implementation plan
   - Markdown checkbox tasks using hierarchical IDs (`- [ ] 1`, `- [ ] 1-1`, `- [ ] 1-1-1`, etc.)
   - Clear file paths for each task
   - Dependency notes
   - Parallel execution guidance

12. Create/Update FEATURE_DIR/scope.json (MANDATORY) derived from tasks.md:
   - **Purpose**: Single source of truth for allowed files/patterns during implementation.
   - **Rule**: Only include paths/patterns explicitly referenced in tasks.md.
   - Do NOT include backups, baselines, or "nice-to-have" cleanup.
   - **Pattern syntax**: Use Python `Path.match` glob syntax. `*` matches within a directory; `**` matches across directories.

<!-- DEEP APPENDIX START -->
   **Step A: Check for existing scope.json** (from /gbm.plan):
   - If `$FEATURE_DIR/scope.json` exists:
     * Load existing scope.json
     * Preserve: `slice_name`, `epic_slug`, `registry_mode`, `module_path`, `repo_path`, `scope_precision`
     * MERGE task-derived files into `allowed_files` and `allowed_patterns`
     * Update `updated_at` timestamp
     * Set `scope_source: "tasks"` (tasks refines further from plan)
   - If scope.json does NOT exist:
     * Create new scope.json with full schema below
     * Load epic metadata from `$FEATURE_DIR/request.md` frontmatter if available

   **Step B: Extract epic/slice metadata** (for new scope.json):
   - Read `$FEATURE_DIR/request.md` frontmatter for `epic_slug` and `slice_name`
   - If this is an epic slice:
     * **Locate registry** (search both locations for cross-repo support):
       - First: `$GBM_ROOT/.gobuildme/specs/epics/<epic_slug>/slice-registry.yaml`
       - If not found and `$WORKSPACE_ROOT != $GBM_ROOT`: also check `$WORKSPACE_ROOT/.gobuildme/specs/epics/<epic_slug>/slice-registry.yaml`
       - Set `$REGISTRY_ROOT` to whichever location has the registry
     * Read registry at `$REGISTRY_ROOT/.gobuildme/specs/epics/<epic_slug>/slice-registry.yaml`
     * Extract `mode` → `registry_mode`
     * Extract current slice's `module_path` or `repo_path`
   - If standalone feature: Set `registry_mode: "local"`, `slice_name: null`, `epic_slug: null`

   **Step C: Determine path format** (based on registry_mode):
   - `local`: Repo-relative paths (e.g., `src/auth/handler.py`)
   - `cross_module`: Module-relative paths (e.g., `src/handler.py` within module)
   - `cross_repo`: Workspace-relative paths (e.g., `api-repo/src/handler.py`)

   **Use json-update.sh** (prevents AI edit loops):
   - For optional fields with no value, use bare JSON `null` via `--set "field=null"`. Never write the string `"null"` and never leave placeholder text like `"<slice_name or null>"` in the saved JSON.
   - `json-update.sh` deduplicates repeated `--append` entries. Do not hand-edit duplicates back into the file.
   - Prefer one consolidated `json-update.sh` invocation per `scope.json` update transaction. Do not call it once per file/pattern unless you are intentionally doing a later refinement.

   ```bash
   SCOPE_JSON="$FEATURE_DIR/scope.json"

   # If scope.json exists, update it; otherwise create new
   if [ -f "$SCOPE_JSON" ]; then
     # Update existing scope.json (preserves existing fields) in one batched write
     $GBM_ROOT/.gobuildme/scripts/bash/json-update.sh "$SCOPE_JSON" \
       --set "scope_source=tasks" \
       --append "allowed_files=path/to/file.ext" \
       --append "allowed_patterns=path/to/dir/**" \
       --append "excludes=**/*.lock" \
       --append "excludes=**/.env" \
       --append "excludes=**/.env.local" \
       --append "excludes=**/.env.*.local" \
       --append "excludes=**/secrets/**" \
       --set "rationale._allowed_files=Product code changed by the planned tasks" \
       --set "rationale._allowed_patterns=Supporting tests and helpers touched by the planned tasks" \
       --set "rationale.path/to/file.ext=Optional file-specific override"
   else
     # Create new scope.json with base fields and batched scope entries
     $GBM_ROOT/.gobuildme/scripts/bash/json-update.sh "$SCOPE_JSON" --init \
       --set "feature=<feature-name>" \
       --set "scope_source=tasks" \
       --set "scope_precision=refined" \
       --set "slice_name=null" \
       --set "epic_slug=null" \
       --set "registry_mode=<local|cross_module|cross_repo>" \
       --append "allowed_files=path/to/file.ext" \
       --append "allowed_patterns=path/to/dir/**" \
       --append "excludes=**/*.lock" \
       --append "excludes=**/.env" \
       --append "excludes=**/.env.local" \
       --append "excludes=**/.env.*.local" \
       --append "excludes=**/secrets/**" \
       --set "rationale._allowed_files=Product code changed by the planned tasks" \
       --set "rationale._allowed_patterns=Supporting tests and helpers touched by the planned tasks" \
       --set "rationale.path/to/file.ext=Optional file-specific override"
   fi
   ```

   **Expected schema** (for reference):
   ```json
   {
     "feature": "<feature-name>",
     "created_at": "<ISO-8601 timestamp>",
     "updated_at": "<ISO-8601 timestamp>",
     "allowed_files": ["path/to/existing-file.ext", "path/to/new-file.ext"],
     "allowed_patterns": ["path/to/dir/**", "path/to/*.ext"],
     "excludes": ["**/*.lock", "**/.env", "**/.env.local", "**/.env.*.local", "**/secrets/**"],
     "touched_files": [],
     "scope_source": "tasks",
     "scope_precision": "refined",
     "slice_name": null,
     "epic_slug": null,
     "registry_mode": "<local|cross_module|cross_repo>",
     "module_path": null,
     "repo_path": null,
     "rationale": {
       "_allowed_files": "Default rationale for every allowed_files entry",
       "_allowed_patterns": "Default rationale for every allowed_patterns entry",
       "path/to/file.ext": "Optional file-specific override"
     },
     "violations": [],
     "last_validated": null
   }
   ```

   > **Note**: The `violations` and `last_validated` fields are **owned by the validator** (`validate-slice-consistency.sh`). Do not manually populate these fields.
<!-- DEEP APPENDIX END -->

   **Step D: Populate scope from tasks**:
   - If a task mentions a directory, use `--append "allowed_patterns=src/foo/**"`.
   - If a task mentions a specific file, use `--append "allowed_files=path/to/file.ext"`.
   - Add rationales using per-entry keys like `--set "rationale.path/to/file=reason"` when a path needs a custom explanation.
   - For grouped rationale, prefer `rationale._allowed_files`, `rationale._allowed_patterns`, or `rationale._all` instead of boilerplate one-line repeats.

   **Step E: Add standard excludes**:
   - `**/*.lock` (lock files)
   - `**/.env`, `**/.env.local`, `**/.env.*.local` (real environment files; do not exclude `.env.example`)
   - `**/secrets/**` (secrets directories)

   **Validation** (required after generation):
   - Every file path in tasks.md appears in `allowed_files` or matches `allowed_patterns`.
   - No entries exist in scope.json that are not referenced in tasks.md (except excludes).
   - Every `allowed_files`/`allowed_patterns` entry is covered by either a per-entry rationale, `rationale._allowed_files`, `rationale._allowed_patterns`, or `rationale._all`.
   - `slice_name`, `epic_slug`, `module_path`, and `repo_path` use JSON `null` when absent, never the string `"null"`.
   - `allowed_files`, `allowed_patterns`, and `excludes` contain no blank or duplicate entries.
   - **When tasks.md changes, scope.json must be regenerated.**

Context for task generation: {ARGS}

The tasks.md should be immediately executable - each task must be specific enough that an LLM can complete it without additional context.

<!-- DEEP APPENDIX START -->
13. **Generate Verification Matrix** (MANDATORY in full mode):

   **Purpose**: Create the proof-of-truth matrix for acceptance criteria tracking, evidence capture, and scope drift detection.

   **Always generate it in the full workflow**:
   - Full mode depends on this artifact for `/gbm.verify`, `/gbm.review`, and `/gbm.push`
   - If `spec.md` lacks concrete acceptance criteria, stop and repair the spec before continuing

   a. **Create verification matrix** using json-update.sh (prevents AI edit loops):

      ```bash
      MATRIX="$FEATURE_DIR/verification/verification-matrix.json"
      mkdir -p "$FEATURE_DIR/verification"

      # Initialize matrix with base fields
      $GBM_ROOT/.gobuildme/scripts/bash/json-update.sh "$MATRIX" --init \
        --set "schema_version=2" \
        --set "feature=<feature-name>" \
        --set "pr_slice=PR-1: <description from request.md>" \
        --set "epic=null" \
        --set "persona=<driver persona from persona.yaml>"

      # Add proof items (one per AC)
      # Note: For complex nested objects like proof_items, you may need to
      # initialize the array first, then update individual items
      $GBM_ROOT/.gobuildme/scripts/bash/json-update.sh "$MATRIX" \
        --set "proof_items[0].id=V1" \
        --set "proof_items[0].type=acceptance_criteria" \
        --set "proof_items[0].description=<AC description from spec.md>" \
        --set "proof_items[0].verification_method.type=manual" \
        --set "proof_items[0].verification_method.manual_steps=<steps to verify>" \
        --set "proof_items[0].passes=false"
      ```

      **Expected schema** (for reference):
      ```json
      {
        "schema_version": 2,
        "feature": "<feature-name>",
        "pr_slice": "PR-1: <description>",
        "epic": null,
        "persona": "<driver persona>",
        "created_at": "<ISO timestamp>",
        "proof_items": [{"id": "V1", "type": "acceptance_criteria", "description": "...", "passes": false}],
        "policy_items": [],
        "verification_items": [{"id": "V1", "type": "acceptance_criteria", "description": "...", "passes": false}],
        "summary": {
          "proof_counts": {"total": 1, "passing": 0, "failing": 1},
          "policy_counts": {"total": 0, "passing": 0, "failing": 0}
        }
      }
      ```

   b. **Extract acceptance criteria**:
      - Read `$FEATURE_DIR/spec.md`
      - Find all ACs (AC-001, AC-002, etc.)
      - Create one `proof_items[]` entry per AC
      - Set `type: "acceptance_criteria"` for each

   c. **Set verification methods**:
      - `type: "manual"` — For ACs requiring human verification
      - `type: "builtin"` with `ref: "run_tests"` — For testable ACs
      - `type: "script"` with `ref: ".gobuildme/scripts/bash/..."` — For custom validation

   d. **Report creation**:
      ```
      ✅ Verification matrix created: $FEATURE_DIR/verification/verification-matrix.json
      📊 Verification items: X acceptance criteria tracked
      ```

   d2. **Promote relevant lesson proof obligations**:
      - If `$FEATURE_DIR/validation/relevant-context.json` exists, read it before freezing the matrix.
      - For every shortlisted lesson with `verification_candidate=true` and a concrete `proof_shape`, promote it into the verification matrix using the shared helper:
        - Bash:
          `"$GBM_ROOT/.gobuildme/scripts/bash/relevant-context.sh" promote --feature-dir "$FEATURE_DIR" --matrix-file "$FEATURE_DIR/verification/verification-matrix.json" --json`
        - PowerShell:
          `& "$GBM_ROOT/.gobuildme/scripts/powershell/relevant-context.ps1" promote --feature-dir "$FEATURE_DIR" --matrix-file "$FEATURE_DIR/verification/verification-matrix.json" --json`
      - This helper adds proof items with `source: "lesson:<id>"`. Do not hand-edit those rows or duplicate them manually.
      - If no lessons qualify, the helper should leave the matrix unchanged.

   e. **Create the tamper-evident lock file**:
      - Write `$FEATURE_DIR/verification/verification-matrix.lock.json`
      - Include at minimum:
        - `lock_version`
        - `created_at`
        - a deterministic SHA256 map for the agreed AC / proof-item entries in `verification-matrix.json`
      - The lock file freezes the AC baseline used by later verify/review/push checks. If the matrix changes later, the lock must be regenerated by the owning phase rather than silently omitted.

   **Do not skip these artifacts in full mode.** If the matrix or lock cannot be generated, `/gbm.tasks` failed and later phases must not proceed.
   `proof_items` is the proof-of-truth surface for AC completion. `policy_items` must already exist here as an empty array so later policy sync has a stable target surface.

   d3. **Seed policy items early (advisory, non-blocking)**:
      - Before leaving `/gbm.tasks`, seed the policy half of the matrix once so review-time policy surprises do not appear for the first time in `/gbm.review`.
      - Run the canonical sync surface and keep the matrix update even if the verdict is not yet compliant:
        - Bash:
          `set +e; gobuildme policies validate --stage code --active --update-matrix --json > "$FEATURE_DIR/validation/policy-seed.json"; policy_seed_exit=$?; set -e`
        - PowerShell:
          `$LASTEXITCODE = 0; gobuildme policies validate --stage code --active --update-matrix --json | Out-File "$FEATURE_DIR/validation/policy-seed.json" -Encoding utf8; $policySeedExit = $LASTEXITCODE`
      - Treat this run as advisory during `/gbm.tasks`: the goal is to seed `policy_items` and expose missing evidence early, not to block task generation before implementation exists.
      - `/gbm.verify` must rerun the same command as the authoritative post-code refresh.

- **CRITICAL**: Use the EXACT `command_id` value you captured in step 1. Do NOT use a placeholder or fake UUID.
14. Track command complete and trigger auto-upload:
    - Prepare results JSON per schema `docs/technical/telemetry-schemas.md#gbm-tasks` (include error details if command failed)
    - Run `.gobuildme/scripts/bash/post-command-hook.sh --command "gbm.tasks" --status "success|failure" --command-id "$command_id" --feature-dir "$SPEC_DIR" --results "$results_json" --quiet` (add `--error "$error_msg"` if failures occurred)
    - This handles both telemetry tracking AND automatic spec upload (if enabled in config.yaml)
    - If track-complete fails with "Command ID not found", you used the wrong command_id. Go back and check step 1 output.

<!-- DEEP APPENDIX END -->

<!-- DEEP APPENDIX START -->
## Delta-Based Verification Matrix (Spec Semantics)

Build verification matrix items from delta requirements. Read each delta spec under `$FEATURE_DIR/<delta_dir_name>/<capability>/spec.md` (the `<delta_dir_name>` subdirectory name comes from `spec_semantics.delta_dir_name` in config.yaml; default: `delta-specs`), extract ADDED/MODIFIED requirements, and create one verification item per requirement+scenario pair.
- Optionally validate delta format first: `gobuildme harness spec-validate <feature>` (reports format issues but does not generate matrix items).
- Each AC traces to a specific requirement and scenario via `requirement_ref` and `scenario_ref` fields.
- Add `delta_operation` field (ADDED or MODIFIED) to each verification item for traceability. REMOVED requirements do not generate verification items.
- Example verification matrix entry:
  ```json
  {
    "id": "AC-001",
    "requirement_ref": "auth/User Authentication",
    "scenario_ref": "Successful login",
    "delta_operation": "ADDED"
  }
  ```

## Task Decomposition Validator (gbm-task-validator skill)

**After generating `tasks.md`**, run the `gbm-task-validator` skill to check task quality before advancing to `/gbm.analyze`.

**Checker loop** (max_iterations=2):
- Mode policy for `gbm-task-validator`:
  - `full`: **required**
  - `lite`: recommended
  - `quickfix`: off (skip)
- Load `gbm-task-validator` from either `$SKILLS_DIR/gbm-task-validator/SKILL.md` or `skills/gbm-task-validator/SKILL.md` if present; run it against the generated `tasks.md`.
- The skill is analysis-only in this command: it MUST NOT create, update, or delete files.
- If the skill returns `TASKS_NEED_REVISION` (e.g., missing AC coverage, ambiguous scope, unverifiable or non-atomic tasks), revise `tasks.md` and re-check.
- **Convergence**: tasks accepted only when the skill returns `TASKS_APPROVED`.
- **If status remains `TASKS_NEED_REVISION` after max iterations**: stop and display `❌ Task validation remains TASKS_NEED_REVISION after 2 iterations. Resolve validation findings in tasks.md and re-run /gbm.tasks.`
- **Failure contract**: if convergence fails, emit before proceeding:
  ```
  TASKS_QUALITY: NEEDS_REVISION
  reason: <what failed validation>
  action: revise tasks.md before running /gbm.analyze
  ```
- **If both `$SKILLS_DIR/gbm-task-validator/SKILL.md` and `skills/gbm-task-validator/SKILL.md` are missing**:
  - `full`: block with `TASKS_QUALITY: NEEDS_REVISION` + `reason: missing_required_skill gbm-task-validator`
  - `lite`: warn and continue
  - `quickfix`: skip silently

<!-- DEEP APPENDIX END -->

## Phase Boundary Contract

`/gbm.tasks` owns task decomposition only.

**Always**:
- Do **not** write source code, test files, or implementation artifacts during `/gbm.tasks`.
- Finish the validation and verification-matrix steps below before reporting success.

**Human-in-the-loop mode**:
- Stop after `/gbm.tasks` completes and wait for the user's explicit next command.

**Autonomous mode**:
- Do **not** stop here just because `tasks.md` was generated.
- Do **not** stop because `/gbm.implement` will create or modify source files, tests, migrations, Docker/Makefile, or other repo code. In autonomous mode, implementation consent is already covered by the user's requested workflow; the branch/scope/runtime gates inside `/gbm.implement` are responsible for blocking unsafe source edits.
- After the required validation/checkpoint steps below succeed, continue directly to `/gbm.analyze` in the same turn when no true blocker class or gate failure exists.

---

## Early Artifact Validation (MANDATORY)

**After tasks.md is generated**, run the deterministic structural validator:
```bash
.gobuildme/scripts/bash/validate-early-artifacts.sh --phase tasks --feature-dir "$FEATURE_DIR"
# PowerShell: .gobuildme/scripts/powershell/validate-early-artifacts.ps1 -Phase tasks -FeatureDir "$FEATURE_DIR"
```
Checks: orphan requirements (every AC-ID in spec.md must appear in tasks.md). Honors `plan_quality_gate` config (off/warn/block).

---

<!-- DEEP APPENDIX START -->
## Persona-Aware Continuation

**Detecting Persona** (always do this):
1. Read: `$GBM_ROOT/.gobuildme/config.yaml` → check `personas.default_persona` field (repo-level first)
2. If not found, read: `$WORKSPACE_ROOT/.gobuildme/config.yaml` → check `personas.default_persona` field (workspace fallback)
3. Store the value in variable: `$CURRENT_PERSONA`
4. If neither file exists or field not set → `$CURRENT_PERSONA = null`

**Next Command**: `/gbm.analyze` (all personas)

**Focus varies by persona** - See `.gobuildme/templates/reference/persona-next-steps.md` for detailed guidance:
- Engineers: Cross-artifact consistency, API/component/pipeline coverage
- QA: Test coverage analysis, AC traceability
- Architect/PM/Maintainer: Architectural decisions, feature completeness, quality gates

### If $CURRENT_PERSONA = null (no persona set)
**Suggested Action**: Run `/gbm.persona` first to set your role and get personalized guidance

**Generic Next Step**: `/gbm.analyze` to validate task breakdown before implementation

<!-- DEEP APPENDIX END -->

## Optional: Spec Repository Upload

After generating `tasks.md`, you can optionally upload the spec directory:

→ `/gbm.upload-spec` - Upload specs to S3 for cross-project analysis and centralized storage

*Requires AWS credentials. Use `--dry-run` to validate access first.*

Continuation Routing (always print at the end):

Read `.gobuildme/config.yaml` and inspect `harness.execution_mode` before presenting final routing guidance.

**Autonomous mode**:
- Continue directly into `/gbm.analyze` in the same turn when task decomposition passed and no true blocker class or gate failure exists.
- Do **not** treat a reminder to review `tasks.md` as an approval boundary in this mode.
- If the next phase command text is not already loaded by the host, load it yourself from the generated command pack or `.gobuildme/templates/commands/<next>.md` and execute it immediately in this same turn.
- Do **not** claim `/gbm.analyze` "requires its own invocation", is "too large to continue inline", should wait for a "fresh session", or should stop at a "phase boundary" when no true blocker class or gate failure exists.
- Do **not** invent a "natural checkpoint", "ready-to-implement checkpoint", or "confirm before source code starts landing" pause after `/gbm.tasks`. Continue to `/gbm.analyze`; after analyze passes, `/gbm.implement` owns the first source-edit gate.
- If you stopped incorrectly and the user later says `continue`, resume from the canonical next phase; do **not** rerun `/gbm.tasks` unless the task artifacts are actually invalid and must be rebuilt.

**Human-in-the-loop mode**:
- Review the generated task breakdown for alignment, completeness, and correctness before running the next command.
- Running the next command counts as approval + responsibility acceptance; no extra confirmation prompt is required.

**Not ready?**
- Manually edit `$FEATURE_DIR/tasks.md` to adjust task breakdown
- Re-run `/gbm.plan` if technical approach needs revision
- Run `/gbm.analyze` to identify specific issues first
