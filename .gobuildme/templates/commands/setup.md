---
description: "Validate, repair, or refresh local project bootstrap after gobuildme init."
skills:
  - name: "gbm-context-engineering"
    mode_policy: { full: "reference", lite: "reference", quickfix: "off" }
scripts:
  sh: .gobuildme/scripts/bash/check-architecture-freshness.sh
  ps: .gobuildme/scripts/powershell/check-architecture-freshness.ps1
artifacts:
  - path: "$GBM_ROOT/.gobuildme/policies/constitution.md"
    description: "Effective constitution (generated from policy layers via merge)"
  - path: "$GBM_ROOT/.gobuildme/docs/technical/architecture/"
    description: "Architecture documentation (system-analysis.md, technology-stack.md, etc.)"
  - path: "$GBM_ROOT/.gobuildme/docs/technical/architecture/architecture-summary.md"
    description: "Compact architecture summary for lite/quickfix workflows"
  - path: "$WORKSPACE_ROOT/.gobuildme/config.yaml"
    description: "Persona configuration with selected default persona (workspace-level)"
  - path: "(console output)"
    description: "Project readiness report with status of all components"
---

## Output Style Requirements (MANDATORY)

- Status updates as work progresses (e.g., "Creating constitution...", "Generating architecture...")
- Final status table with checkmarks for each component
- Workflow tier recommendations based on task size
- No verbose explanations - bullets and tables only

You are the GoBuildMe setup command. `gobuildme init --here` now owns first-time local bootstrap. Your job is to validate, repair, or refresh bootstrap artifacts when a repo is older, incomplete, or intentionally needs a bootstrap refresh.

**This command REPLACES** (for initial setup):
- `/gbm.constitution` - Creates project constitution
- `/gbm.persona` - Sets default persona
- `/gbm.architecture` - Generates **global** architecture docs (system-analysis, technology-stack, etc.)

**Note**: `/gbm.architecture` is still useful for **feature-level context** (feature-context.md, impact-analysis.md, ADRs) when working on specific features. Setup handles global architecture only.

## User Input

**Arguments**: $ARGUMENTS

- If arguments contain `--ci`, run in strict mode (fail on any issues, no interactive prompts)
- If arguments contain `--force`, regenerate all artifacts even if they exist
- Other arguments are passed as context for constitution/architecture generation

## AskUserQuestion Elicitation Protocol

**Phase budget**: Minimum 1 turn; no upper limit. Never proceed with unconfirmed blockers.

- **Context-first**: Answer from artifacts before asking user. Mark questions `context_answerable` or `user_required`.
- **Quality**: Max 4 options per question. Don't re-ask answered choices. Checkpoint type: `human-verify | decision | human-action`.
- **Interaction rule**: Use the `AskUserQuestion` tool for setup choices. Do **not** dump manual numbered menus into chat and do **not** ask the user to reply with multiple selections in one free-form message.
- **Batching rule**: Ask one setup checkpoint at a time. TDD mode remains always-on; execution mode is only re-asked when absent, forced, invalid, or explicitly being changed. Additional questions are allowed only when ownership bootstrap is still unresolved after artifact inference, when Codex review has not yet been explicitly reconciled by `/gbm.setup`, or when the user explicitly chooses to change Codex review settings.
- **Schema** (persist to decisions log):
```yaml
decision: <selected option>
rationale: <why>
owner: user|agent
supersedes: <earlier decision title or locked_at timestamp when this replaces a prior choice>
options_considered: <short list of viable options considered>
evidence: <artifacts, repo facts, or user instruction that grounded the choice>
confidence: high|medium|low
follow_up: <next action if applicable>
revisit_when: <trigger that would reopen the choice>
```

## Your Task

Execute these steps in order. For a fresh project, you will CREATE all artifacts. For an existing project, you will CHECK and UPDATE as needed.

---

### Step 0: Track Command Start

```bash
# Track telemetry for this command execution
command_id_json=$(.gobuildme/scripts/bash/get-telemetry-context.sh \
  --track-start \
  --command-name "gbm.setup" \
  --parameters "{\"arguments\": \"$ARGUMENTS\"}" \
  --quiet 2>/dev/null) || command_id_json="{}"

# Extract command_id for track-complete (non-blocking if telemetry fails)
command_id=$(echo "$command_id_json" | jq -r '.command_id // "unknown"' 2>/dev/null) || command_id="unknown"
```

**Note**: Telemetry tracking is non-blocking. If it fails, setup continues normally.

---

### Step 1: Resolve Workspace Paths

```bash
# Source common.sh for helper functions
source .gobuildme/scripts/bash/common.sh

# Resolve paths
WORKSPACE_ROOT=$(get_workspace_root)
GBM_ROOT=$(get_gobuildme_root)
CONSTITUTION_PATH="$GBM_ROOT/.gobuildme/policies/constitution.md"
PERSONAS_PATH="$WORKSPACE_ROOT/.gobuildme/config.yaml"  # Workspace-level for sharing
ARCH_DIR="$GBM_ROOT/.gobuildme/docs/technical/architecture"
```

Parse `--ci` and `--force` flags from `$ARGUMENTS`:
```bash
CI_MODE=false
FORCE_MODE=false
if [[ "$ARGUMENTS" == *"--ci"* ]]; then CI_MODE=true; fi
if [[ "$ARGUMENTS" == *"--force"* ]]; then FORCE_MODE=true; fi
```

---

### Step 1b: Project Context Bootstrap (MANDATORY)

Establish the project's organizational and governance context before any feature request begins.

**Context-engineering reference**: Load `gbm-context-engineering` skill via the `Skill` tool (name: `gbm-context-engineering`) or from `$SKILLS_DIR/gbm-context-engineering/SKILL.md` / `skills/gbm-context-engineering/SKILL.md` as stage-loaded guidance for how context should be structured and managed throughout the workflow. This is a reference skill — it informs setup behavior but does not produce artifacts directly.

**What setup resolves**:

| Concern | Existing codebase | Greenfield | Why it belongs in setup |
|---|---|---|---|
| Project mode | Infer existing vs greenfield from repo contents and setup signals | Explicit greenfield selection or inferred empty-repo state | Determines whether codebase/architecture probes are meaningful |
| Owning scope | Infer org/tribe/squad/project from repo signals first, then ask if ambiguous | Ask explicitly | Needed for policy layers, governed memory, lessons, and future retrieval |
| Org policies | Load when an org/team ownership scope is resolved | Do not load for confirmed personal/solo projects with empty org/tribe/squad | Company-wide constraints apply to company-owned work; personal/solo projects use project policy only unless explicitly linked to an org |
| Tribe / squad / project layers | Load tribe/squad when resolved, always load project | For personal/solo, load project only | Team-specific rules and best practices must be available before feature work without inventing shared ownership |
| Memory / lessons retrieval scope | Derive from resolved ownership scope | Derive from provided ownership scope | Later request/specify phases need a stable retrieval namespace |
| Existing architecture context | Locate current docs / retrieval corpus / ownership hints | Initialize empty baseline | Determines what architectural context is available before feature planning |

**Resolution steps**:
1. Detect project mode (existing codebase vs greenfield) using the greenfield signals in Step 4a.
2. Resolve owning scope: check for `.gobuildme/config/ownership.yaml`, `.gobuildme/policies/policies-manifest.yaml`, or infer from repo signals (CI config, package names, existing policy layers). If ambiguity remains, ask explicit ownership questions one checkpoint at a time until `org`, `tribe`, `squad`, and `project` are resolved enough to persist.
   - Ask this checkpoint first when ownership is not already explicit: `Is this a personal/solo project or an org/team-owned project?`
   - If the answer is personal/solo: persist `org=""`, `tribe=""`, `squad=""`, keep only the project/repo/path scope, and stop asking hierarchy questions.
   - If the answer is org/team-owned: ask `org`, then `tribe/division`, then `squad/team` explicitly unless already resolved from artifacts.
   - Existing org policy text, prior-session notes, or previously inferred ownership values are hints only. They may be shown back as suggestions, but they are not setup-confirmed ownership on their own.
   - If setup is being re-run without a valid prior `/gbm.setup` ownership confirmation, do **not** collapse `org`, `tribe`, and `squad` into one combined confirmation prompt. Ask them as separate checkpoints for org/team-owned projects.
3. Load applicable policy layers from `$GBM_ROOT/.gobuildme/policies/layers/`: for confirmed personal/solo projects with empty `org`, `tribe`, and `squad`, the active policy layer list is `["project"]`; for org/team-owned projects, include only the resolved shared layers plus `project`.
4. Establish memory/lessons retrieval scope based on resolved ownership — this scope is used by `memex` and `gbm-lesson-retrieval` in downstream phases.
5. Detect existing architecture baseline: check `$ARCH_DIR` for existing docs and `.architecture-meta.yaml` freshness.
6. Persist the bootstrap result in all three places:
   - `.gobuildme/config.yaml` → `project.context`
   - `.gobuildme/policies/policies-manifest.yaml` → `identity`
   - `.gobuildme/memory/project-context.md` → human-readable bootstrap summary
7. Display a visible bootstrap summary covering project mode, ownership scope, resolution source, policy layers, memory namespaces, lessons namespaces, and architecture baseline.

**Ownership bootstrap rules**:
- Greenfield projects are **not exempt**. If setup cannot resolve `org`, `tribe`, `squad`, or `project` from artifacts, ask the user explicitly.
- Use `AskUserQuestion` checkpoints for unresolved ownership values. Do **not** bury these questions in free-form prose and do not guess silently.
- Prior-session hints or org-layer strings are suggestions, not authority. If `/gbm.setup` has not already confirmed ownership, ask the user explicitly instead of reusing inferred values as settled truth.
- User-confirmed ownership is authoritative. If the operator says this is a personal/solo project, persist that and do **not** broaden it later based on memory, package names, org strings in docs, or downstream feature work.
- Do **not** claim setup performed a full governed-memory fetch. Setup establishes and surfaces the retrieval scope plus any existing bootstrap baselines; full internal research still belongs to `/gbm.specify` or `/gbm.lite.plan`.
- `/gbm.setup` does **not** fetch governed-memory entries. It only establishes the retrieval namespaces that downstream commands may use.
- During setup, do **not** probe governed memory via raw `docker`, `psql`, `curl`, or ad-hoc service inspection. If ownership is ambiguous, ask the user instead of trying to discover it from the memory service.
- Downstream commands consume the persisted retrieval scope; they must not rewrite setup-owned ownership answers just because governed memory returns a broader org/tribe/squad context.
- In large enterprise environments, do **not** mirror thousands of org/tribe/squad rules into `project-context.md` or the project layer. Persist only the ownership/retrieval bootstrap and keep any human-readable summary extremely short.
- Shared rules stay in shared policy layers and governed memory. Downstream phases must retrieve only the applicable subset and summarize it briefly inside feature artifacts instead of copying the whole corpus.

The resolved ownership and retrieval scope are persisted in `.gobuildme/config.yaml` under `project.context`, mirrored into `.gobuildme/policies/policies-manifest.yaml` identity fields, and summarized in `.gobuildme/memory/project-context.md` for downstream commands and operators.

**Persistence is mandatory, not narrative**. Before setup can succeed:
- update `.gobuildme/config.yaml` so `project.context.project_mode`, `project.context.ownership_scope`, and `project.context.retrieval_scope` are all populated with the resolved values
- update `.gobuildme/policies/policies-manifest.yaml` so `identity.org|tribe|squad|project` matches the resolved ownership scope
- write `.gobuildme/memory/project-context.md` with the same ownership scope, retrieval namespaces, and architecture-baseline summary shown to the operator

Use concrete file writes, not prose-only acknowledgements. A compliant setup run leaves these surfaces readable on disk before the final status table is printed.

---

### Step 2: Constitution Setup

**Check if constitution exists and is configured:**
```bash
if [[ -f "$CONSTITUTION_PATH" ]]; then
  # Check if it's still a template - matches multiple placeholder patterns:
  # - [UPPERCASE_PLACEHOLDER] - most common (e.g., [PROJECT_NAME], [DEV_SERVER_COMMAND])
  # - [principle-N-id] or [principle-#-id] - kebab-case for principle IDs
  # - [Date] - mixed case
  # - [Choose: ...] - selection prompts
  # NOTE: Documentation examples like [PR-1 URL or branch name] are NOT placeholders
  if grep -qE '\[[A-Z][A-Z0-9_]+\]|\[principle-[0-9N]+-id\]|\[Date\]|\[Choose:' "$CONSTITUTION_PATH"; then
    CONSTITUTION_STATUS="template"
  elif ! grep -q '<!-- PRINCIPLE:' "$CONSTITUTION_PATH"; then
    CONSTITUTION_STATUS="invalid"
  elif [[ ! -f "$GBM_ROOT/.gobuildme/policies/policies-manifest.yaml" ]] || \
       ! grep -q '^layers:' "$GBM_ROOT/.gobuildme/policies/policies-manifest.yaml" || \
       ! grep -q '^effective:' "$GBM_ROOT/.gobuildme/policies/policies-manifest.yaml"; then
    CONSTITUTION_STATUS="invalid"
  else
    CONSTITUTION_STATUS="configured"
  fi
else
  CONSTITUTION_STATUS="missing"
fi
```

**⚠️ CRITICAL DECISION POINT - Read carefully:**

| Status | `--force` | Action |
|--------|-----------|--------|
| `configured` | NO | **SKIP ENTIRELY** → Display "✅ Constitution: Already configured" → Go to Step 3 |
| `configured` | YES | Create/overwrite constitution (proceed below) |
| `invalid` | any | Repair constitution surface and re-merge (proceed below) |
| `template` | any | Create constitution (proceed below) |
| `missing` | any | Create constitution (proceed below) |

**If `CONSTITUTION_STATUS == "configured"` AND `--force` was NOT passed:**
```
✅ Constitution: Already configured
```
**→ Proceed directly to Step 3: Persona Setup now. DO NOT display "Creating Project Constitution" or run any creation steps below.**

---

**ONLY if constitution needs creation or repair** (status is `missing`, `template`, `invalid`, OR `--force` was passed):

<!-- DEEP APPENDIX START -->

Display:
```
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
📜 Creating Project Constitution
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
```

**Execute constitution creation inline:**

1. **Seed the policies structure** (fallback chain):
   - Create directory `$WORKSPACE_ROOT/.gobuildme/policies/layers/` if missing
   - If `$CONSTITUTION_PATH` is missing or invalid, check for policy layers:
     1. If `policies/layers/project.md` exists: ensure `policies-manifest.yaml` still contains `layers:` and `effective:` blocks, then run `gobuildme policies merge` to generate effective constitution
     2. If no layers exist: copy from templates (installed `templates/policies/layers/` or legacy `templates/memory/constitution.md`)
     3. After seeding or healing, run merge to generate `policies/constitution.md`
   - If ALL template sources missing, create minimal constitution structure

2. **Analyze the project** to derive values:
   - `PROJECT_NAME`: From package.json, pyproject.toml, go.mod, or directory name
   - `RATIFICATION_DATE`: Today's date
   - `CONSTITUTION_VERSION`: 1.0.0 for new constitutions

3. **Derive principles** from project context:
   - Detect testing framework → set TDD/testing principles
   - Detect language/framework → set coding standards
   - Detect CI/CD → set deployment principles

4. **Replace ALL placeholder tokens** — derive values from project analysis:

   | Category | Placeholders | Source |
   |----------|-------------|--------|
   | Identity | `[PROJECT_NAME]`, `[CONSTITUTION_VERSION]` (→ "1.0.0"), `[RATIFICATION_DATE]`, `[LAST_AMENDED_DATE]` (→ today) | package.json / pyproject.toml / go.mod / dirname |
   | Principles | `[principle-N-id]`, `[PRINCIPLE_N_NAME]`, `[PRINCIPLE_N_DESCRIPTION]` | Testing framework, language, CI/CD detection |
   | Architecture | `[MICROSERVICES_POLICY]`, `[DATA_ARCHITECTURE_RULES]`, `[INTEGRATION_CONSTRAINTS]`, `[AUTH_ARCHITECTURE]`, `[NETWORK_SECURITY_RULES]`, `[DATA_PROTECTION_ARCH]`, `[SCALABILITY_RULES]`, `[CACHING_ARCHITECTURE]`, `[PERFORMANCE_REQUIREMENTS]` | Codebase scan |
   | Tech Stack | `[APP_LANGS]`, `[APP_FRAMEWORKS]`, `[DATABASE_STACK]` | Dependencies |
   | Dev Env | `[DEV_SERVER_COMMAND]`, `[TEST_COMMAND]`, `[BUILD_COMMAND]`, `[LINT_COMMAND]`, `[RUNTIME_VERSION]`, `[PACKAGE_MANAGER]`, `[INSTALL_COMMAND]`, `[ENV_SETUP_COMMAND]`, `[START_COMMAND]` | package.json / Makefile |
   | System Arch | `[SERVICE_ARCHITECTURE]`, `[LAYERS_RULES]`, `[FORBIDDEN_COUPLINGS]`, `[DATA_MESSAGING]` | Codebase patterns |
   | Infra | `[DEPLOY_RUNTIME]`, `[OBSERVABILITY]`, `[PERF_SLOS]`, `[COMPAT_POLICY]` | Config files (remove if N/A) |
   | Custom | `[SECTION_2_NAME]`/`[SECTION_2_CONTENT]`, `[SECTION_3_NAME]`/`[SECTION_3_CONTENT]`, `[GOVERNANCE_RULES]`, `[GUIDANCE_FILE]`, `[DESIGN_SYSTEM_OR_UI_GUIDANCE]` | Remove if N/A |
   | Research | `[Date]` (→ today), `[Choose: APA/IEEE/Chicago/Custom]`, `[Choose: Required/Recommended/Optional]` | User preference |

   **CRITICAL**: Remove OPTIONAL fields if N/A (don't leave placeholders). Verify:
   ```bash
   grep -E '\[[A-Z][A-Z0-9_]+\]|\[principle-[0-9N]+-id\]|\[Date\]|\[Choose:' "$CONSTITUTION_PATH" && echo "⚠️ Placeholders remain!" || echo "✅ All placeholders replaced"
   ```

5. **Keep the project layer as plain markdown**:
   - Do **NOT** add YAML frontmatter to `$GBM_ROOT/.gobuildme/policies/layers/project.md`
   - `layers/project.md` is a user-editable policy layer, not a metadata-frontmatter artifact like request/spec/plan/tasks
   - If you need metadata for workflow artifacts later, that applies to those artifacts, not to the policy layer

6. **Write the completed project layer** to `$GBM_ROOT/.gobuildme/policies/layers/project.md` (NOT the effective constitution directly). Then run `gobuildme policies merge` to regenerate the effective constitution from all layers.
   - Merge writes the effective constitution to `$GBM_ROOT/.gobuildme/policies/constitution.md`
   - Do **not** instruct a dual-write to `.gobuildme/memory/constitution.md`; that legacy file is a fallback only and is not automatically refreshed for new setups
   - A repaired or newly generated effective constitution is only valid when it contains at least one `<!-- PRINCIPLE: ... -->` marker and no unresolved placeholder tokens
7. Display: "✅ Constitution created: `$CONSTITUTION_PATH`"
<!-- DEEP APPENDIX END -->

**CI Mode (only when constitution needs creation)**: If `--ci` flag was passed and constitution is `missing` or `template`, fail immediately instead of creating:
```
ERROR: Constitution not configured. Run `gobuildme init --here` to bootstrap the repo, or rerun `/gbm.setup` interactively for compatibility repair.
```
Exit with code 1. Do not proceed to Step 2b.

---

### Step 2b: TDD Mode Selection

**Only run this step if constitution was just created/updated in Step 2** (not if it was already configured and skipped).

**If CI_MODE is true:** Skip this step, use default `strict` mode.

<!-- DEEP APPENDIX START -->
Use `AskUserQuestion` to present one single-choice `decision` checkpoint for TDD mode:
- Prompt: `Which TDD enforcement mode should this project use?`
- Default selection: `strict`
- Options:
  - `strict` — Block until spec/contract change justifies it; lite preserves the same strictness. Recommended.
  - `batched` — Allow slice-bound RED/GREEN/REFACTOR evidence for greenfield/bootstrap work; still requires command evidence and `tradeoff_justification`.
  - `warn` — Advisory warnings only; never blocks.
  - `off` — Disable TDD guardrails.
- Do **not** ask the user to reply with a raw number.
- After the `AskUserQuestion` call, STOP and wait for the user response before modifying `.gobuildme/config.yaml`.

**When the user answers:**
1. Normalize the answer to one of: `off`, `warn`, `batched`, `strict` (default to `strict` only if the tool returns no explicit selection).
2. **Update `workflow_enforcement.tdd_mode` in `.gobuildme/config.yaml`** while preserving all other existing fields.
3. Display: "✅ TDD mode set to: `$TDD_MODE`"

**If the tool yields no explicit answer:** Keep default `strict`, display "✅ TDD mode: strict (default — blocking in full and lite, advisory only in quickfix)"

**Mode explanations for reference:**
- **off**: No checks at all - agents can freely modify tests
- **warn**: Detects suspicious test modifications, shows warning, allows proceed (advisory in all modes)
- **strict** (default): Blocks in full and lite until spec/contract change justifies it; quickfix remains advisory

**Note**: To change TDD mode later, edit `.gobuildme/config.yaml` under `workflow_enforcement` (or run `gobuildme config enforcement --tdd-mode <off|warn|batched|strict>`).
<!-- DEEP APPENDIX END -->

---

### Step 2c: Execution Mode Selection

**Run this step only when execution mode is absent, invalid, `--force` was passed, or the user explicitly wants to change it.** Otherwise, keep the persisted config value and report it without re-prompting.

**If CI_MODE is true:** Skip the prompt and keep the existing config value, defaulting to `human_in_the_loop` when unset.

<!-- DEEP APPENDIX START -->
When prompting is required, use `AskUserQuestion` to present one single-choice `decision` checkpoint for execution mode:
- Prompt: `After feature work starts, should GoBuildMe stop at each phase boundary or continue automatically when prerequisites pass?`
- Default selection: `human_in_the_loop`
- Options:
  - `human_in_the_loop` — Stop after the current command and wait for the user's explicit next `/gbm.*` command. Recommended.
  - `autonomous` — After explicit feature entry, immediately invoke the next required `/gbm.*` phase in the same turn when prerequisites pass and no true blocker class or gate failure exists.
- Include this note in the prompt context: `This does not apply to /gbm.setup itself; setup must always finish and stop.`
- Do **not** ask the user to reply with a raw number.
- After the `AskUserQuestion` call, STOP and wait for the user response before modifying `.gobuildme/config.yaml`.

**When the user answers:**
1. Normalize the answer to one of: `human_in_the_loop` or `autonomous` (default to `human_in_the_loop` only if the tool returns no explicit selection).
2. **Update `harness.execution_mode` in `.gobuildme/config.yaml`** while preserving all other existing fields.
3. Display: "✅ Execution mode set to: `$EXECUTION_MODE`"

**If the tool yields no explicit answer:** Keep default `human_in_the_loop`, display "✅ Execution mode: human_in_the_loop (default — stop after the current phase and wait for the next explicit command)"

**Mode explanations for reference:**
- **human_in_the_loop** (default): Finish the current `/gbm.*` command, then stop and wait for the next explicit user invocation
- **autonomous**: After explicit feature entry, must immediately invoke the next required `/gbm.*` phase in the same turn when prerequisites pass and no true blocker class or gate failure exists. Optional request-time discovery does not change this; it only adds upfront research before the same-turn continuation. Do not ask the user to confirm an already-required next phase.

**Hard rule**: `/gbm.setup` never auto-starts `/gbm.request`, `/gbm.lite.request`, or `/gbm.quickfix`, regardless of execution mode.

**Note**: To change execution mode later, edit `.gobuildme/config.yaml` under `harness` (or run `gobuildme config harness --execution-mode <human_in_the_loop|autonomous>`).
<!-- DEEP APPENDIX END -->

---

### Step 2d: Cross-Model Review Configuration

**Run this step after execution-mode selection.** This config is repo policy, not a per-session convenience toggle.

**If CI_MODE is true:** Skip interactive questions and preserve the existing config value, defaulting to `off` when unset.

<!-- DEEP APPENDIX START -->
1. Read the current top-level `codex_review` section from `.gobuildme/config.yaml` **and** read `.gobuildme/config/setup.done` if it exists.
   - Treat the init-time config default (`cross_model_review=off`, `codex_driven_planning=false`) as a **bootstrap default**, not as an already-confirmed operator decision.
   - If `.gobuildme/config/setup.done` is missing, unreadable, or does not record `codex_review=present`, this is an initial or incomplete setup run. Ask the user the Codex review question even if config currently says `off`.
   - Only skip the question by default on reruns when both of these are true:
     - `cross_model_review` already has a valid value, and
     - `.gobuildme/config/setup.done` records `codex_review=present`
   - When those rerun conditions hold, show the current setting and do **not** re-ask by default unless the user explicitly wants to change it.

2. If the user wants to enable or change Codex-backed behavior, run a capability preflight first:
   - On supported surfaces, invoke `Skill(skill: "codex:setup")` to verify the Codex CLI/plugin path is installed and authenticated.
   - Distinguish:
     - `available`
     - `unavailable` (missing CLI, plugin, auth, or broken local setup)
     - `unsupported_surface`
   - If unavailable on a supported surface, guide remediation first and re-run the preflight before enabling Codex-backed behavior.
   - If the surface is unsupported, say so explicitly and keep `cross_model_review=off`.

3. Use `AskUserQuestion` to present one single-choice `decision` checkpoint for cross-model review:
   - Prompt: `Enable cross-model review? A second AI model (Codex/GPT-5.4) will review Claude's output at major engineering stages.`
   - Include this note in the prompt context: `This uses ChatGPT/Codex credits and adds time per review checkpoint.`
   - Default selection: `off`
   - Options:
     - `off` — No cross-model review. Recommended when you want the baseline workflow.
     - `advisory` — Codex reviews and logs findings, but does not block workflow progression.
     - `required` — Codex review is a blocking engineering-stage contract. If Codex is unavailable, the stage blocks until fixed.
   - Do **not** ask the user to reply with a raw number.
   - After the `AskUserQuestion` call, STOP and wait for the user response before modifying `.gobuildme/config.yaml`.

4. If the answer is `advisory` or `required`, use a second single-choice `decision` checkpoint for early plan challenge:
   - Prompt: `Enable Codex-driven planning? Claude drafts the plan first, then Codex challenges it before the normal planning quality gates run.`
   - Default selection: `no`
   - Options:
     - `no` — Keep the standard flow; Codex only reviews at the normal stage boundaries.
     - `yes` — Add one extra Codex challenge during `/gbm.plan` and `/gbm.lite.plan`.
   - After the `AskUserQuestion` call, STOP and wait for the user response before modifying `.gobuildme/config.yaml`.

**When the user answers:**
1. Normalize the result to one of `off`, `advisory`, or `required`.
2. Normalize plan-challenge to `true` or `false`.
3. **Update top-level `codex_review` in `.gobuildme/config.yaml`** while preserving all other fields:
   ```yaml
   codex_review:
     cross_model_review: off|advisory|required
     codex_driven_planning: false
   ```
4. Force `codex_driven_planning=false` whenever `cross_model_review=off`.
5. Display:
   - `✅ Cross-model review set to: $CROSS_MODEL_REVIEW`
   - `✅ Codex-driven planning: enabled|disabled`

**Runtime truth to state explicitly**:
- Codex review applies to engineering workflows only (full and lite).
- Lite keeps the same effective enforcement level as full; it maps the obligation onto fewer stage boundaries.
- `required` mode blocks the relevant engineering stage boundary when Codex is unavailable or unresolved CRITICAL findings remain.
- Later changes belong to `gobuildme config codex-review ...`, not manual drift between local sessions.
<!-- DEEP APPENDIX END -->

---

### Step 2e: Quality Gate Policy (Reference)

<!-- DEEP APPENDIX START -->

The following `workflow_enforcement` fields are available in `.gobuildme/config.yaml`. **No interactive prompt is needed** — they default to safe values on first run. Surface this table so operators know the knobs exist.

| Field | Default | Values | Enforcement | Purpose |
|---|---|---|---|---|
| `setup_gate_mode` | `block` | `off \| warn \| block` | Deterministic | Setup completion check before `/gbm.request` |
| `task_completion_gate` | `block` | `off \| warn \| block` | Deterministic | Incomplete-task gate before review and push |
| `tdd_mode` | `strict` | `off \| warn \| batched \| strict` | Hybrid | TDD guardrails (template + script). Lite preserves configured strictness. |
| `dod_mode` | `warn` | `off \| warn \| strict` | Behavioral | Multi-dimensional DoD policy (template guidance only) |
| `coverage_gate_mode` | `warn` | `off \| warn \| strict` | Deterministic | Test coverage threshold enforcement |
| `ai_slop_gate_mode` | `warn` | `off \| warn \| strict` | Deterministic | AI-slop detection during review |
| `architecture_gate_mode` | `warn` | `off \| warn \| block` | Hybrid | Architecture freshness (template + config-awareness) |
| `plan_quality_gate` | `warn` | `off \| warn \| block` | Deterministic | plan-checker and no-code-body check at /gbm.tasks |
| `evidence_gate` | `warn` | `off \| warn \| block` | Deterministic | Verification evidence coverage at review and push |
| `proof_of_truth_gate` | `warn` | `off \| warn \| block` | Deterministic | Proof completeness for passed verification items |
| `runtime_reality_gate_mode` | `warn` | `off \| warn \| block` | Deterministic | Runtime-reality evidence for executable end-state flows |
| `same_command_review_mode` | `warn` | `off \| warn \| block` | Behavioral | Command-local self-review before reporting success |
| `carry_forward_review_mode` | `warn` | `off \| warn \| block` | Behavioral | Next command re-reviews prior artifacts and follow-ups |
| `post_push_ci_mode` | `warn` | `off \| warn \| block` | Behavioral | Post-push CI monitoring and fix-forward loop |
| `post_push_pr_review_mode` | `warn` | `off \| warn \| block` | Behavioral | Post-push PR/security/comprehensive review closure |
| `root_ambiguity_mode` | `warn` | `off \| warn \| block` | Deterministic | Multi-root ambiguity handling (workspace only) |
| `dependency_blocking_gate` | `warn` | `off \| warn \| block` | Deterministic | Cross-repo dependency check (workspace only) |
| `code_quality_gate` | `warn` | `off \| warn \| block` | Deterministic | Lint + type-check at push time |
| `artifact_tracking_mode` | `track_selected` | `ignore \| track_all \| track_selected` | Deterministic | Whether durable feature intent/evidence is tracked in git |

**Enforcement types**: **Deterministic** = script enforces block/warn/off. **Hybrid** = template + script. **Behavioral** = template guidance only. **Dormant** = config accepted, no runtime effect.

> `verification_gate` is a deprecated alias for `evidence_gate`. Use `evidence_gate` instead.

**To change any field**, edit `.gobuildme/config.yaml` under `workflow_enforcement` or use CLI:
```bash
gobuildme config enforcement --show
gobuildme config enforcement --tdd-mode warn --ai-slop-gate-mode warn
gobuildme gates status              # see enforcement types and runtime owners
```

Display: "ℹ️  Gate policy defaults active. Run `gobuildme gates status` for enforcement types and owners."
<!-- DEEP APPENDIX END -->

---

<!-- DEEP APPENDIX START -->
### Step 2f: Tool Capability Preflight

**Only run after `gobuildme init` has completed** (i.e., `.gobuildme/config.yaml` and `.gobuildme/manifest.json` exist). Skip in CI mode when the project is not initialized.

Run capability validation:
```bash
$GBM_ROOT/.gobuildme/scripts/bash/check-tool-capabilities.sh --project-root "$PROJECT_ROOT"
```

| Result | Action |
|--------|--------|
| `PASS` | Display "✅ Agent capability check passed" and continue |
| `WARN` | Display warning text; continue (non-blocking) |
| `FAIL` | Display error + actionable message; **BLOCK** setup completion |

**Failure diagnostics**: The script reports the agent name, its capability class (`adapter \| skills-invocable \| none`), and why the combination is invalid. The most common failure is a missing command directory after init — direct user to re-run `gobuildme init`.

**Capability reference**: See `.gobuildme/templates/reference/tool-capabilities.md` for the full agent → capability matrix and behavior table.
<!-- DEEP APPENDIX END -->

---

### Step 3: Persona Setup

**Check current persona:**
```bash
if [[ -f "$PERSONAS_PATH" ]]; then
  CURRENT_PERSONA=$(grep 'default_persona:' "$PERSONAS_PATH" | cut -d: -f2 | tr -d ' ')
else
  CURRENT_PERSONA="fullstack_engineer"
fi
```

**Do not ask an interactive persona question in `/gbm.setup`.** The project already has a default persona from init or existing config, and `/gbm.persona` is the dedicated command for changing it.

Display:
```
👤 Persona
Current project persona: $CURRENT_PERSONA
To change it later, run /gbm.persona (or gobuildme personas set-default <persona-id>).
```

- Keep the existing `personas.default_persona` value unchanged.
- If no persona file exists yet, treat `fullstack_engineer` as the current default and continue.
- Do **not** render a 12-option persona menu inside `/gbm.setup`.

---

### Step 4: Architecture Setup

**Step 4a: Greenfield Detection — Skip architecture if no codebase exists**

Before running architecture analysis, check whether the project has meaningful source code to analyze. A greenfield project with no source code yields empty/useless architecture docs.

<!-- DEEP APPENDIX START -->
```bash
# Greenfield detection: check for existing codebase signals
# Uses GBM_ROOT as the project root for scanning
IS_GREENFIELD=true

# Signal 1: Package manifests (fastest check)
# NOTE: Do NOT treat the GoBuildMe-generated root Makefile as a brownfield signal.
# It is scaffolding added by `gobuildme init`, not evidence of an existing codebase.
MANIFESTS="package.json pyproject.toml go.mod Cargo.toml pom.xml build.gradle Gemfile composer.json setup.py setup.cfg CMakeLists.txt"
for manifest in $MANIFESTS; do
  if [[ -f "$GBM_ROOT/$manifest" ]]; then
    IS_GREENFIELD=false
    break
  fi
done

# Signal 2: Common source directories
if [[ "$IS_GREENFIELD" == "true" ]]; then
  SRC_DIRS="src lib app apps cmd pkg packages internal server client api core services modules components pages routes controllers models views handlers"
  for dir in $SRC_DIRS; do
    # Require at least one file under the directory to avoid
    # treating empty scaffolding directories as an existing codebase.
    if [[ -d "$GBM_ROOT/$dir" ]] && find "$GBM_ROOT/$dir" -mindepth 1 -type f -print -quit 2>/dev/null | grep -q .; then
      IS_GREENFIELD=false
      break
    fi
  done
fi

# Signal 3: Any source files in top two levels (excludes .gobuildme, dotdirs, node_modules, venv)
if [[ "$IS_GREENFIELD" == "true" ]]; then
  SOURCE_COUNT=$(find "$GBM_ROOT" -maxdepth 2 \
    -type f \
    -not -path '*/.gobuildme/*' \
    -not -path '*/node_modules/*' \
    -not -path '*/.venv/*' \
    -not -path '*/venv/*' \
    -not -path '*/__pycache__/*' \
    -not -path '*/.*/*' \
    -not -name '.*' \
    \( -name '*.py' -o -name '*.ts' -o -name '*.tsx' -o -name '*.js' -o -name '*.jsx' \
       -o -name '*.go' -o -name '*.java' -o -name '*.kt' -o -name '*.rs' \
       -o -name '*.rb' -o -name '*.php' -o -name '*.cs' -o -name '*.swift' \
       -o -name '*.c' -o -name '*.cpp' -o -name '*.h' \) \
    2>/dev/null | head -1 | wc -l | tr -d ' ')
  if [[ "$SOURCE_COUNT" -gt 0 ]]; then
    IS_GREENFIELD=false
  fi
fi
```

**If greenfield (`IS_GREENFIELD=true`) and NOT `--force`:**
```
⏭️  Greenfield project detected — skipping architecture generation.
   No source code, package manifests, or source directories found.
   When source code is added later, run /gbm.architecture to generate or refresh architecture docs.
```
- Set `ARCH_SKIPPED=true` and skip to Step 4c (Spec Semantics status).
- Do NOT create empty architecture files — they would mislead downstream commands.
- Do NOT tell the user to re-run `/gbm.setup` just to generate architecture docs; `/gbm.setup` is now a compatibility repair/refresh command, not the required way to generate architecture docs.

**If `--force` is set**: Always generate architecture, even for greenfield (user override).
<!-- DEEP APPENDIX END -->

**Step 4b: Architecture Freshness Check**

**Run the freshness check script (scoped to current repo's architecture):**
```bash
# Scope check to THIS repo's architecture directory only (not workspace-level)
ARCH_OUTPUT=$({SCRIPT} --arch-dir "$ARCH_DIR")
ARCH_SUMMARY=$(echo "$ARCH_OUTPUT" | head -n1)
IFS=':' read -ra PARTS <<< "$ARCH_SUMMARY"
ARCH_STATUS="${PARTS[0]}"
ARCH_COUNT="${PARTS[1]}"
```

**Determine if architecture generation is needed:**
- `UNKNOWN:no_meta_file` → Architecture never generated; create only when the repo is no longer greenfield or `--force` was passed
- `UNKNOWN:*` → Cannot determine, should create
- `STALE:*` → Significantly outdated, should refresh
- `CURRENT:*` → Up to date (skip unless --force)

**If architecture needs generation (or --force):**

Display:
```
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
📐 Generating Architecture Documentation
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
```

**Execute architecture generation inline:**

<!-- DEEP APPENDIX START -->
1. **Scan the codebase** to gather architectural data:
   - Project structure and directory layout
   - Entry points (main files, CLI entry points)
   - Dependencies (package.json, requirements.txt, go.mod, etc.)
   - Architectural patterns (MVC, microservices, layered, etc.)
   - Technology stack (frameworks, libraries, databases)
   - Configuration files
   - Database/ORM setup
   - API layer and routes
   - Integration points (external services, APIs)
   - Security patterns (auth mechanisms, middleware)
   - Test structure

2. **Create architecture directory** if missing:
   ```bash
   mkdir -p "$ARCH_DIR"
   ```

3. **Generate architecture files** (same as `/gbm.architecture`):

   | File | Content |
   |------|---------|
   | `system-analysis.md` | Architectural style, patterns, design decisions |
   | `technology-stack.md` | Languages, frameworks, databases, tools (table format) |
   | `security-architecture.md` | Auth mechanisms, security patterns |
   | `integration-landscape.md` | External services, APIs, protocols |
   | `data-architecture.md` | Database patterns, entity catalog, data flow |
   | `component-architecture.md` | Component interaction diagrams and boundaries |
   | `data-collection.md` | Raw codebase scan data (for AI analysis) |
   | `architecture-summary.md` | ≤100 lines compact summary (CRITICAL for lite/quickfix) |
   | `flow-diagrams.md` | Mermaid diagrams: call paths, decision flows, state machines, sequences |
   | `dependency-graph.md` | Module/package dependency Mermaid visualization |
   | `module-architecture/` | Per-module deep dives (monorepo only — skip for single repos) |

   **`.architecture-meta.yaml`** — Freshness metadata (MUST list all generated docs):
   ```yaml
   version: 1
   last_generated: "{ISO 8601 timestamp}"
   git_repo_root: "{absolute path}"
   git_commit: "{full SHA}"
   git_branch: "{branch name}"
   documents: [system-analysis.md, technology-stack.md, ...]
   ```

   **architecture-summary.md format**: Structure (≤10 rows), Stack (≤8 rows), Critical Paths (≤10 bullets), Integration Points (≤8 bullets), Rules of Thumb (≤10 bullets), Testing Runbook (≤8 bullets).

   **Mermaid diagrams**: Use `%%{init: {'theme': 'base', 'themeVariables': { 'nodeBorder': 'none'}}}%%`. Every node references `file_path[:symbol]`.

4. Display: "✅ Architecture documentation generated: `$ARCH_DIR/`"
<!-- DEEP APPENDIX END -->

4a. Run `.gobuildme/scripts/bash/validate-architecture-docs.sh` (pass `--ci` when in CI environment; script auto-detects strict from protected branches otherwise). Follows two-layer gate policy: script reports errors/warnings mechanically; agent interprets per Setup row in gate matrix (strict = BLOCK on errors; non-strict = BLOCK + suggest re-run).

**CI Mode**: If `--ci` and architecture is UNKNOWN/STALE:
```
ERROR: Architecture documentation is stale/missing. Run `/gbm.architecture` to generate docs, or rerun `gobuildme init --here` / `/gbm.setup` only if bootstrap itself is incomplete.
```
Exit with code 1.

**If architecture is CURRENT (and not --force):**
- Display: "✅ Architecture: Current ({N} files changed since last generation)"
- Continue to Step 4c (Spec Semantics status)

---

### Step 4c: Spec Semantics Status

<!-- DEEP APPENDIX START -->
Spec semantics is always enabled. `/gbm.setup` must ensure `.gobuildme/config.yaml` has a valid `spec_semantics` section, but it must **not** ask the user to choose whether to enable it.

**First, detect current status:**

```bash
CONFIG_PATH="$GBM_ROOT/.gobuildme/config.yaml"
SPEC_SEM_STATUS="enabled (mode: warn)"
SPEC_SEM_MODE="warn"
SPEC_SEM_ALREADY_SET=false
if [[ -f "$CONFIG_PATH" ]]; then
  SPEC_SEM_EXISTS=$(python3 -c "
import yaml
with open('$CONFIG_PATH') as f:
    m = yaml.safe_load(f) or {}
print('yes' if isinstance(m, dict) and 'spec_semantics' in m else 'no')
" 2>/dev/null || echo "no")
  if [[ "$SPEC_SEM_EXISTS" == "yes" ]]; then
    SPEC_SEM_ALREADY_SET=true
    SPEC_SEM_MODE=$(python3 -c "
import yaml
m = yaml.safe_load(open('$CONFIG_PATH')) or {}
if not isinstance(m, dict):
    print('warn')
    raise SystemExit(0)
section = m.get('spec_semantics', {})
if not isinstance(section, dict):
    print('warn')
    raise SystemExit(0)
mode = section.get('mode', 'warn')
if not isinstance(mode, str) or mode not in ('warn', 'block'):
    mode = 'warn'
print(mode)
" 2>/dev/null || echo "warn")
    SPEC_SEM_STATUS="enabled (mode: $SPEC_SEM_MODE)"
  fi
fi
```

**If already configured (`SPEC_SEM_ALREADY_SET=true`) and NOT `--force`:**
- Display: "✅ Spec Semantics: `$SPEC_SEM_STATUS`"
- Skip to Step 4d.

**If not configured (or `--force`):**

1. Set `SPEC_SEM_MODE_CHOICE="$SPEC_SEM_MODE"` (default `warn`, or preserve existing valid mode when present).

2. **Update config.yaml** — merge `spec_semantics` section into the existing project config:
```bash
python3 -c "
import sys, yaml
config_path = '$CONFIG_PATH'
try:
    with open(config_path) as f:
        config = yaml.safe_load(f) or {}
except FileNotFoundError:
    config = {}
except yaml.YAMLError as e:
    print(f'ERROR: Invalid YAML in config: {config_path} ({e})', file=sys.stderr)
    raise SystemExit(1)
if not isinstance(config, dict):
    print(f'ERROR: Invalid config format: {config_path} (top-level YAML must be a mapping)', file=sys.stderr)
    raise SystemExit(1)

config['spec_semantics'] = {
    'enabled': True,
    'mode': '$SPEC_SEM_MODE_CHOICE',
    'base_branches': ['main', 'master', 'develop'],
    'canonical_dir': 'specs/system',
    'delta_dir_name': 'delta-specs'
}

with open(config_path, 'w') as f:
    yaml.safe_dump(config, f, default_flow_style=False, sort_keys=False)
"
```

3. Create the system specs directory:
```bash
mkdir -p "$GBM_ROOT/.gobuildme/specs/system"
```

4. Display: "✅ Spec Semantics: enabled (mode: `$SPEC_SEM_MODE_CHOICE`)"
5. Set `SPEC_SEM_STATUS="enabled (mode: $SPEC_SEM_MODE_CHOICE)"`

**CI Mode**:
- If already configured (`SPEC_SEM_ALREADY_SET=true`): preserve existing value.
- If not configured: set `spec_semantics.enabled=true` in `config.yaml` with defaults (`mode=warn`, `base_branches=[main,master,develop]`, `canonical_dir=specs/system`, `delta_dir_name=delta-specs`) and set `SPEC_SEM_STATUS="enabled (mode: warn)"`.
- Display: "✅ Spec Semantics: `$SPEC_SEM_STATUS`"
<!-- DEEP APPENDIX END -->

---

### Step 4d: Connector Readiness (Optional)

Use the deterministic CLI readiness probe instead of the skill layer:

```bash
CONNECTORS_JSON=$(gobuildme connectors status --json 2>/dev/null || echo "")
```

Interpretation:
- If JSON is returned, count providers with `status == "available"` and surface `Connectors       ✅ N/M providers available` or `Connectors       ⚠️ N/M providers available`.
- If the CLI probe is unavailable or returns invalid output, do **not** claim "skill unavailable". Display an informational line instead:
  `Connectors       ℹ️        Run gobuildme connectors status for live readiness`

**This step is non-blocking** — missing connectors do not prevent setup from completing. The report helps users configure connectors before starting feature work.

Add the connector status to the setup report in Step 5 if available:
```
Connectors       {✅ N/M providers available | ⚠️ N/M providers available | ℹ️ Run gobuildme connectors status for live readiness}
```

---

### Step 5: Display Setup Report

```
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
🔧 GoBuildMe Project Setup Complete
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

Component        Status    Details
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Constitution     ✅        {Created | Updated | Already configured}
TDD Mode         ✅        {off | warn | batched | strict}
Execution Mode   ✅        {human_in_the_loop | autonomous}
Persona          ✅        {persona_name}
Architecture     ✅        {Generated | Updated | Current (N changes) | Skipped (greenfield)}
Spec Semantics   ✅        {enabled (mode: warn) | enabled (mode: block)}
Connectors       {✅ | ⚠️ | ℹ️}  {N/M providers available | run gobuildme connectors status for live readiness}
Project Context  ✅        {greenfield|existing} | {org/tribe/squad/project summary}
Retrieval Scope  ✅        {policy layers + memory/lessons namespaces summary}

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
```

```

```
📚 Project Context Bootstrap

  - Project mode: {greenfield | existing}
  - Ownership scope: {org=... | tribe=... | squad=... | project=...}
  - Resolution source: {repo_inference | ownership_yaml | policies_manifest | user_confirmed | mixed}
  - Policy layers: {org, tribe, squad, project}
  - Memory namespaces: {comma-separated namespaces or "none yet"}
  - Lessons namespaces: {comma-separated namespaces or "none yet"}
  - Architecture baseline: {existing docs found | no architecture corpus yet}

  Setup must show this summary explicitly. Do not replace it with vague statements like "memory updated" or hidden tool chatter.
```

```
📋 Next Steps — choose based on task size:

  | Scope | Command | Example |
  |-------|---------|---------|
  | Trivial (1-2 files) | /gbm.quickfix | /gbm.quickfix "fix typo in README" |
  | Small (3-5 files) | /gbm.lite.request | /gbm.lite.request "add form validation" |
  | Standard (6+ files) | /gbm.request | /gbm.request "implement user auth" |

  💡 Provide rich context (ticket IDs, doc links, code paths) to reduce clarification rounds.
```

**If architecture was skipped because the repo is greenfield, append exactly one extra hint:**
```
  💡 After adding source code, run /gbm.architecture to generate architecture docs. Do not recommend re-running /gbm.setup for this.
```

---

## Error Handling

- **CI Mode failures**: Exit with code 1 and clear error message
- **Non-git repos**: Generate architecture but mark freshness as UNKNOWN
- **Missing GoBuildMe**: Report error: "Run `gobuildme init .` first"
- **Write failures**: Report specific file that failed and suggest fix

## Flags Reference

| Flag | Behavior |
|------|----------|
| `--ci` | Non-interactive mode; fail on missing/stale artifacts instead of creating them |
| `--force` | Regenerate all artifacts even if they already exist |

---

<!-- DEEP APPENDIX START -->
### Step 5.5: Finalize Project Context Artifact (MANDATORY)

After setup resolves project ownership and retrieval scope, ensure `$GBM_ROOT/.gobuildme/memory/project-context.md` exists and reflects the bootstrap result. This artifact sits between the constitution (principles) and grounding-context (patterns) and is auto-loaded in request/specify/plan/implement.

```bash
mkdir -p "$GBM_ROOT/.gobuildme/memory" "$GBM_ROOT/.gobuildme/policies"

python3 - <<PY
import yaml
from pathlib import Path

config_path = Path("$GBM_ROOT/.gobuildme/config.yaml")
config = yaml.safe_load(config_path.read_text(encoding="utf-8")) if config_path.exists() else {}
if not isinstance(config, dict):
    config = {}
project = config.setdefault("project", {})
if not isinstance(project, dict):
    project = {}
    config["project"] = project

project_context = project.get("context", {})
if not isinstance(project_context, dict):
    project_context = {}

org = "<org-or-empty>"
tribe = "<tribe-or-empty>"
squad = "<squad-or-empty>"
project = "<project-name>"
repo = "<repo-name>"
ownership_type = "<personal/solo|org/team>"
is_personal_solo = ownership_type == "personal/solo" and not any([org, tribe, squad])
policy_layers = ["project"] if is_personal_solo else [
    layer
    for layer, value in (("org", org), ("tribe", tribe), ("squad", squad), ("project", project))
    if layer == "project" or value
]

project_context.setdefault("project_mode", "<greenfield|existing>")
project_context["ownership_scope"] = {
    "type": ownership_type,
    "org": org,
    "tribe": tribe,
    "squad": squad,
    "project": project,
    "repo": repo,
    "path": ".",
    "resolution_source": "<repo_inference|ownership_yaml|policies_manifest|user_confirmed|mixed>",
    "confirmed": True,
}
project_context["retrieval_scope"] = {
    "policy_layers": policy_layers,
    "memory_namespaces": [f"project:{project}"],
    "lessons_namespaces": [f"project:{project}"],
    "architecture_scope": f"repo:{repo}",
}

project["context"] = project_context
config_path.write_text(yaml.safe_dump(config, default_flow_style=False, sort_keys=False), encoding="utf-8")
PY

python3 - <<PY
from pathlib import Path
import yaml

policies_manifest_path = Path("$GBM_ROOT/.gobuildme/policies/policies-manifest.yaml")
if policies_manifest_path.is_file():
    data = yaml.safe_load(policies_manifest_path.read_text(encoding="utf-8")) or {}
else:
    data = {"version": 1}

if not isinstance(data, dict):
    data = {"version": 1}

org = "<org-or-empty>"
tribe = "<tribe-or-empty>"
squad = "<squad-or-empty>"
project = "<project-name>"
ownership_type = "<personal/solo|org/team>"
is_personal_solo = ownership_type == "personal/solo" and not any([org, tribe, squad])
if is_personal_solo:
    data["precedence"] = ["project"]
else:
    data.setdefault("precedence", ["org", "tribe", "squad", "project"])
layers = data.get("layers")
if not isinstance(layers, dict):
    layers = {}
if not is_personal_solo:
    layers.setdefault("org", {"source": "layers/org.md", "locked": True})
    layers.setdefault("tribe", {"source": "layers/tribe.md", "locked": False})
    layers.setdefault("squad", {"source": "layers/squad.md", "locked": False})
layers.setdefault("project", {"source": "layers/project.md", "locked": False})
data["layers"] = layers

effective = data.get("effective")
if not isinstance(effective, dict):
    effective = {}
effective.setdefault("output", "constitution.md")
data["effective"] = effective

identity = data.get("identity", {})
if not isinstance(identity, dict):
    identity = {}
identity.update(
    {
        "org": org,
        "tribe": tribe,
        "squad": squad,
        "project": project,
    }
)
data["identity"] = identity
policies_manifest_path.write_text(yaml.safe_dump(data, sort_keys=False), encoding="utf-8")
PY

if [ ! -f "$GBM_ROOT/.gobuildme/memory/project-context.md" ]; then
    cp "$GBM_ROOT/.gobuildme/templates/project-context-template.md" \
       "$GBM_ROOT/.gobuildme/memory/project-context.md"
fi
```

Then update the file so it captures:
- project mode (`greenfield` or `existing`)
- resolved ownership scope and resolution source
- applicable policy layers
- resolved memory / lessons namespaces
- architecture baseline status

If no governed memory or lessons entries exist yet, write that explicitly as `none yet` instead of implying that setup fetched hidden material. Refresh after major milestones via `/gbm.architecture` and whenever project ownership or retrieval scope changes.

Before printing the final setup table, re-read these three files and confirm they are populated:
- `.gobuildme/config.yaml` → `project.context.project_mode`, `ownership_scope.project`, `ownership_scope.resolution_source`, `retrieval_scope.policy_layers`, `retrieval_scope.memory_namespaces`, `retrieval_scope.lessons_namespaces`
- `.gobuildme/policies/policies-manifest.yaml` → `identity.project` matches `project.context.ownership_scope.project`
- `.gobuildme/memory/project-context.md` → human-readable bootstrap summary with `Memory namespaces:` and `Lessons namespaces:` lines

If any of these checks fail, `/gbm.setup` is incomplete. Ask the missing ownership question(s), persist the values, and re-check before continuing.

---

### Write Setup Completion Marker (MANDATORY)

Write a machine-readable marker so downstream commands know setup has been completed:

```bash
# Clean up legacy target-side runtime copies, then write setup completion marker (blocking for setup success)
command -v gobuildme >/dev/null 2>&1 && gobuildme doctor repair-runtime >/dev/null 2>&1 || true
"$GBM_ROOT/.gobuildme/scripts/bash/write-setup-marker.sh" \
  --project-root "$GBM_ROOT" \
  --producer "/gbm.setup"
```

**Advanced users**: If you need to skip setup for an existing project already configured, create the marker manually or pass `--skip-setup-check` when running `/gbm.request`.

---

### Step 6: Track Command Complete

```bash
# Build results JSON with setup outcomes
results_json=$(cat <<EOF | jq -c .
{
  "artifacts_created": $([ -f "$CONSTITUTION_PATH" ] && echo "true" || echo "false"),
  "persona_set": $([ -f "$PERSONAS_PATH" ] && echo "true" || echo "false"),
  "architecture_generated": $([ -d "$ARCH_DIR" ] && echo "true" || echo "false"),
  "constitution_created": $([ -f "$CONSTITUTION_PATH" ] && echo "true" || echo "false")
}
EOF
)

# Track command completion
.gobuildme/scripts/bash/post-command-hook.sh \
  --command "gbm.setup" \
  --status "success" \
  --command-id "$command_id" \
  --results "$results_json" \
  --quiet
```

If `post-command-hook.sh` exits non-zero, `/gbm.setup` failed. Do **not** print a success summary after that point.
<!-- DEEP APPENDIX END -->

---

## Completion

After setup completes:
1. All three artifacts (constitution, persona config, architecture docs) are ready
2. **New users** → `/gbm.onboard` — guided first-run walkthrough; picks a small real task and completes one full cycle with narrated decisions
3. **Returning users** → start any workflow directly: `/gbm.quickfix`, `/gbm.lite.request`, or `/gbm.request`
4. Do not automatically proceed from `/gbm.setup` into `/gbm.request`, `/gbm.lite.request`, or `/gbm.quickfix` — let the user choose based on their task

## Staged Adoption Path

<!-- DEEP APPENDIX START -->

| Stage | Scope | Commands |
|-------|-------|----------|
| **A — Foundation** | Constitution + persona + architecture baseline | `gobuildme init --here` → `/gbm.architecture` → `/gbm.discover` |
| **B — Selective** | Add commands as needed | `/gbm.quickfix`, `/gbm.lite.request → lite.plan → lite.implement → lite.push` |
| **C — Full** | All 11+ commands | `/gbm.request → specify → clarify → plan → tasks → analyze → implement → verify → review → push` |

> GoBuildMe is optimized for _specified_ work. Exploratory work re-enters via `/gbm.discover`.
<!-- DEEP APPENDIX END -->
