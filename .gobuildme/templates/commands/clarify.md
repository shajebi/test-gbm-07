---
description: Identify underspecified areas in the current feature spec and resolve them from available context, locked decisions, and targeted research. Do not reopen feature-owned questions after request intake except for true human-action blockers.
scripts:
   sh: scripts/bash/check-prerequisites.sh --json --paths-only
   ps: scripts/powershell/check-prerequisites.ps1 -Json -PathsOnly
artifacts:
  - path: "$FEATURE_DIR/spec.md"
    description: "Feature specification updated with clarifications, inferences, and resolved ambiguities"
  - path: ".gobuildme/policies/dev-environment.md"
    description: "Project-level runtime policy refreshed when clarifications change tooling or execution conventions"
---

## Output Style Requirements (MANDATORY)

**Clarification Output**:
- Resolved items as flat bullet list
- Blockers as flat bullet list with exact remediation command or action
- Inferences as table: area | inference | confidence | source

**Inference Documentation**:
- Table format: decision | inferred value | source document
- One-line rationale per inference
- No lengthy explanations of inference process

**Session Summary**:
- Resolved items as bullet list
- Remaining blockers as bullet list
- No question transcript and no prose narratives of a clarification interview
For complete style guidance, see .gobuildme/templates/_concise-style.md

## Non-Code Artifact Safety (MANDATORY)

- When writing `spec.md`, `decisions.md`, reference notes, or other non-code markdown artifacts, avoid verbatim unsafe call signatures or exploit payload strings.
- Some repos run write-time security hooks on docs as well as code. Describe risks semantically instead, using phrasing like "dynamic code evaluation", "shell-string command execution", "unsanitized HTML rendering", or "unsafe deserialization".
- Do not include literal risky code snippets in these artifacts unless the user explicitly asks for exact tokens.

The user input to you can be provided directly by the agent or as a command argument - you **MUST** consider it before proceeding with the prompt (if not empty).

User input:

$ARGUMENTS

## AskUserQuestion Elicitation Protocol (clarify phase)

**Phase budget**: No normal feature-owned question rounds. The request-stage approval window is closed. Continue until unresolved design/risk items are resolved from artifacts, targeted research, or hard-blocked as true human-action blockers. HIGH-risk items with no defensible safe default always block `/gbm.plan`.

**Context-first answer rule (MANDATORY)**:
- First, try to answer using loaded artifacts and evidence (`constitution`, architecture docs, grounding context, lessons learned, references, and existing `decisions.md`).
- Do not reopen feature-owned questions after request intake. Resolve from evidence and targeted research instead.
- Do not ask the user to repeat information that is already present in artifacts.
- Mark each resolved item as either `context_answerable` or `user_required` only when a true blocker forces an explicit stop.

**Autonomous judgment-call policy (MANDATORY when `execution_mode=autonomous`)**:
- Treat ambiguity and contradictions as reasoning work, not automatic stop conditions.
- Resolve with this precedence order: current user instruction -> locked `decisions.md` records -> repo reality/runtime constraints/tests -> constitution/policies -> governed memory/project context/lessons -> internal references -> external/provider docs -> weak request/spec prose.
- Before escalating, do targeted research against codebase, memory/internal resources, and external/provider docs when the needed fact is not already grounded locally.
- For agent-made or `context_answerable` decisions, record `options_considered`, `evidence`, `confidence`, and `revisit_when` in `decisions.md`.
- Stop only for true blocker classes: conflict with explicit user intent or locked decisions, visible/destructive external actions requiring consent, missing credentials/access/resources, security/privacy/legal/compliance risk with no safe default, or no defensible option remaining after research.

**Escalation quality rules**:
- Infer first, escalate last. Only stop when a true blocker remains after evidence gathering.
- Checkpoint type required for a stop: `human-action`.
- `human-action` checkpoints NEVER auto-advance.
- If the active agent exposes a native structured question UI, it may use it for the blocker.
- Otherwise, stop in concise plain text and do **not** emulate `A)` / `B)` / `Select all that apply` widget prose in chat.
- Do **not** over-infer implementation mechanisms from high-level constraints. If the loaded artifacts only establish a requirement like session-scoped in-memory state, keep the clarification at that level unless a higher-priority source chooses a concrete mechanism.

**Mandatory answer schema** (persist to `$FEATURE_DIR/decisions.md` using the canonical record format, or mirror the result in `spec.md` clarifications):
```markdown
## Decision: <short title>
status: resolved|locked|deferred
decision: <selected option>
rationale: <why>
owner: user|agent
phase: clarify
answerability: context_answerable|user_required
supersedes: <earlier decision title or locked_at timestamp when this replaces a prior choice>
options_considered: <short list of viable options considered>
evidence: <paths, URLs, tests, memory entries, or artifact names that grounded the choice>
confidence: high|medium|low
follow_up: <next action if applicable>
revisit_when: <trigger that would reopen this choice>
constraint: <hard constraint on downstream phases; required when status=locked>
locked_at: <ISO-8601 timestamp when status=locked>
```

**Development environment policy sync**: When a clarification resolves project-level tooling, runtime, framework, serving model, or install/run/test/build/lint conventions, update `.gobuildme/policies/dev-environment.md` in the same command. Do not keep project execution rules only in `decisions.md`.

**Deterministic sync step**: After persisting clarification outcomes, run:
- Bash: `$GBM_ROOT/.gobuildme/scripts/bash/sync-dev-environment.sh --feature-dir "$FEATURE_DIR" --source-phase clarify --json`
- PowerShell: `$GBM_ROOT/.gobuildme/scripts/powershell/sync-dev-environment.ps1 --feature-dir "$FEATURE_DIR" --source-phase clarify --json`

**Unresolved HIGH-risk items**: block `/gbm.plan` until resolved only when no defensible safe default exists. MEDIUM items require explicit acknowledgment in `human_in_the_loop`; in `autonomous`, they may be recorded as bounded agent assumptions with evidence and a revisit trigger.

**Checkpoint event emission** — emit once per checkpoint moment:
```json
{
  "checkpoint_type": "human-action",
  "phase": "clarify",
  "gate": "blocking|advisory",
  "question_id": "CQ-<N>",
  "decision": "<selected option or null if pending>",
  "auto_advanced": false
}
```
Rules: `human-action` checkpoints never auto-advance (`auto_advanced: false`). Agent-inferred answers set `auto_advanced: true` only when confidence is HIGH. Persist `question_id` + `decision` to `$FEATURE_DIR/decisions.md`.

---

**Goal**: Detect and reduce ambiguity or missing decision points in the active feature specification by resolving them from available context first. Record all clarifications directly in the spec file without reopening feature-owned question rounds after request intake.

**CRITICAL PRINCIPLE**: **INFER FIRST, ESCALATE ONLY FOR TRUE HUMAN-ACTION BLOCKERS**
- **Primary approach**: Analyze request.md, architecture documentation, constitutional principles, and spec context to infer reasonable answers
- **Secondary approach**: Stop only when inference is genuinely impossible because a true blocker remains
- **Quality over quantity**: One well-grounded clarification is better than a follow-up interview

**Note**: This clarification workflow is expected to run (and be completed) BEFORE invoking `/gbm.plan`. If the user explicitly states they are skipping clarification (e.g., exploratory spike), you may proceed, but must warn that downstream rework risk increases.

**User Input Processing**:
User input: $ARGUMENTS

- If arguments provided: Use as additional context for clarification focus areas
- If no arguments: Proceed with thorough clarification analysis
- If invalid arguments: Ignore and proceed with standard clarification process

---

## Step 0: Workspace-Aware Path Resolution (from script output)

The script `{SCRIPT}` outputs workspace-aware paths. Parse these from the JSON output:
- `WORKSPACE_ROOT` - Workspace/monorepo root (for constitution, personas)
- `GBM_ROOT` - Nearest `.gobuildme/` (for feature artifacts)
- `CONSTITUTION_PATH` - Path to constitution.md
- `ARCHITECTURE_DIRS` - Colon-separated list of architecture directories (module → root order)
- `SKILLS_DIR` - Agent-specific skills directory (e.g., `.claude/skills` for Claude, `.augment/skills` for Auggie)

Use these resolved paths for all file access in monorepo/workspace environments.

---

Persona Context (optional, non-breaking):
- Read `personas.default_persona`: check `$GBM_ROOT/.gobuildme/config.yaml` first (repo-level), then fall back to `$WORKSPACE_ROOT/.gobuildme/config.yaml` (workspace-level).
- If a persona id is set and `.gobuildme/personas/<id>.yaml` exists:
  * Load `required_sections["/gbm.clarify"]` and ensure those sections are addressed in clarifications.
  * Prefer clarifications that close gaps in that persona's `required_sections` for `/gbm.specify` and `/gbm.plan`.
  * If `$WORKSPACE_ROOT/.gobuildme/templates/personas/partials/<id>/clarify.md` exists, include its content under a `### Persona-Specific Clarifications` section.
- If files are missing, proceed as a generalist.

**Error Handling**:
- If script execution fails: Report error and suggest manual path resolution
- If specification file is missing: Instruct user to run `/gbm.specify` first
- If architecture documentation is missing: Suggest running `/gbm.architecture` first
- If architecture files exist but are empty: Proceed with clarification but note architectural constraints are unknown
- If JSON parsing fails: Abort and instruct user to re-run `/gbm.specify` or verify feature branch environment

Execution steps:

1. Track command start:
   - Run `.gobuildme/scripts/bash/get-telemetry-context.sh --track-start --command-name "gbm.clarify" --feature-dir "$FEATURE_DIR" --parameters "$(.gobuildme/scripts/bash/build-telemetry-parameters.sh "$ARGUMENTS")" --quiet` from repo root.
   - **CRITICAL**: Capture the JSON output and extract the `command_id` field. Store this value - you MUST use it in the final step for track-complete.
   - Example: If output is `{"command_id": "abc-123", ...}`, store `command_id = "abc-123"`
   - Initialize error tracking: `script_errors = []`

2. Run `{SCRIPT}` from repo root **once** (combined `--json --paths-only` mode / `-Json -PathsOnly`). Parse minimal JSON payload fields:
   - For single quotes in args like "I'm Groot", use escape syntax: e.g 'I'\''m Groot' (or double-quote if possible: "I'm Groot").
   - `FEATURE_DIR`
   - `FEATURE_SPEC`
   - (Optionally capture `IMPL_PLAN`, `TASKS` for future chained flows.)
   - If JSON parsing fails, abort and instruct user to re-run `/gbm.specify` or verify feature branch environment.

2a. **Prerequisite Validation** (MANDATORY - BLOCKING):

   **CRITICAL**: You MUST verify that the feature specification exists before proceeding with clarification.

   **Check Specification File Exists**:
   - Verify `FEATURE_SPEC` path from JSON output is not empty
   - Attempt to read the specification file at the path
   - If file does not exist or is empty:
     * **BLOCK execution**: Do not proceed with clarification
     * **Error message**: "❌ Prerequisite missing: Feature specification not found"
     * **Required action**: "Run `/gbm.specify` to create the feature specification first"
     * **Exit**: Stop processing and wait for user to run `/gbm.specify`

   **Validate Specification Content**:
   - Verify spec.md contains actual content (not just template placeholders)
   - Check for minimum required sections (e.g., "## Feature Overview", "## Acceptance Criteria")
   - If specification is incomplete or contains only placeholders:
     * **WARNING**: "⚠️ Specification appears incomplete. Consider running `/gbm.specify` again with more detail."
     * **Continue**: Proceed with clarification but note that additional clarifications may be needed

   **Success Path**:
   - If specification exists and has content → Proceed to Context Loading

3. **Load Context via Skills Registry**:
   a. Read `$SKILLS_MANIFEST_PATH` (compact registry, <5KB)
   b. **REQUIRED** (load only if they exist):
      - `$CONSTITUTION_PATH` — governance rules
      - `$FEATURE_DIR/request.md` — original user request (REQUIRED)
      - `$FEATURE_DIR/spec.md` — feature specification (if exists)
   c. **ON-DEMAND** (check registry `.exists` before loading):
      - Architecture → check `gobuildme-architecture` skill, load specific file needed
      - Entities → check `gobuildme-feature-specs` for `data-model.md`
      - Persona guidance → load active persona YAML from `gobuildme-personas`
      - External references → `$FEATURE_DIR/docs/references/` (if exists, non-blocking)

      **Architecture** (when needed for this command):
      - Check `gobuildme-architecture` skill exists in registry
      - If exists: load needed files via `gobuildme harness search "architecture" --json`
      - **BLOCKING**: If codebase exists but no architecture files found → Stop and display: "❌ Architecture required. Run `/gbm.architecture` first."

   d. **SEARCH**: `gobuildme harness search "<query>" --feature <name> --json`
   e. **RULE**: Load ONLY what the current task needs. Never eagerly load all available artifacts.

4. **Load and Analyze Current Specification**: Perform a structured ambiguity and coverage scan using this taxonomy, including architectural considerations. For each category, mark status: Clear / Partial / Missing / **Inferable**. Produce an internal coverage map used for prioritization (do not output raw map unless no questions will be asked).

   **INFERENCE PROCESS** (MANDATORY for Partial/Missing items):
   - **Constitutional Guidance** (NON-NEGOTIABLE): What non-negotiable constraints are defined in constitution.md? These MUST be enforced unconditionally.
   - **Request Analysis**: What can be inferred from the original request.md and user intent?
   - **External References**: What information is available in fetched external documentation (Confluence, tech docs, API specs)?
   - **Architecture Constraints**: What decisions are constrained by existing architecture patterns?
   - **Industry Standards**: What standard practices apply to this type of feature?
   - **Contextual Clues**: What can be inferred from related specification sections?
   - **Risk Assessment**: What are the consequences of making reasonable assumptions?

   Functional Scope & Behavior:
   - Core user goals & success criteria
   - Explicit out-of-scope declarations
   - User roles / personas differentiation

   Domain & Data Model:
   - Entities, attributes, relationships
   - Identity & uniqueness rules
   - Lifecycle/state transitions
   - Data volume / scale assumptions

   **Architectural Integration & Alignment** (HIGH PRIORITY):
   - How feature integrates with existing system components (from system-analysis.md)
   - Compliance with established architectural patterns (from technology-stack.md)
   - Impact on existing security architecture (from security-architecture.md)
   - Integration with current technology stack and frameworks
   - Alignment with scalability and performance patterns
   - External service integration requirements (from integration-landscape.md)
   - Consistency with feature architecture context (from feature-context.md)

   Interaction & UX Flow:
   - Critical user journeys / sequences
   - Error/empty/loading states
   - Accessibility or localization notes

   Non-Functional Quality Attributes:
   - Performance (latency, throughput targets)
   - Scalability (horizontal/vertical, limits)
   - Reliability & availability (uptime, recovery expectations)
   - Observability (logging, metrics, tracing signals)
   - Security & privacy (authN/Z, data protection, threat assumptions)
   - Compliance / regulatory constraints (if any)

   Integration & External Dependencies:
   - External services/APIs and failure modes
   - Data import/export formats
   - Protocol/versioning assumptions

   Edge Cases & Failure Handling:
   - Negative scenarios
   - Rate limiting / throttling
   - Conflict resolution (e.g., concurrent edits)

   Acceptance Criteria Clarity:
   - Vague or untestable acceptance criteria
   - Missing Given-When-Then structure in ACs
   - Ambiguous success/failure conditions
   - Incomplete AC coverage (missing Happy Path, Error Handling, or Edge Cases)

   Constraints & Tradeoffs:
   - Technical constraints (language, storage, hosting)
   - Explicit tradeoffs or rejected alternatives

   Terminology & Consistency:
   - Canonical glossary terms
   - Avoided synonyms / deprecated terms

   Completion Signals:
   - Acceptance criteria testability
   - Measurable Definition of Done style indicators

   Misc / Placeholders:
   - TODO markers / unresolved decisions
   - Ambiguous adjectives ("robust", "intuitive") lacking quantification

   For each category with Partial or Missing status, **FIRST attempt to infer reasonable answers** from available context:
   - **Request context**: Analyze request.md for implicit requirements and user intent
   - **Architecture context**: Use architectural patterns and constraints to infer technical decisions
   - **Constitutional principles**: Apply project governance and architectural constraints
   - **Domain knowledge**: Use standard industry practices and common patterns
   - **Specification context**: Infer from related sections and existing decisions

   **Only create a blocker if**:
   - Inference would create significant implementation risk or ambiguity **and**
   - Multiple reasonable interpretations remain after targeted research **and**
   - No higher-priority source or locked decision resolves the item **and**
   - The remaining blocker requires human action rather than ordinary feature judgment

   **Do NOT create blockers for**:
   - Information that can be reasonably inferred from context
   - Standard industry practices or common patterns
   - Details better suited for planning phase
   - Preferences that don't materially impact implementation

5. **Resolve Clarifications Autonomously**:
   - **INFERENCE FIRST**: For every unclear item, attempt to resolve it from:
     * request.md content and user intent
     * architecture documentation and established patterns
     * constitutional principles and project constraints
     * industry standards and common practices
     * related specification sections and existing decisions
   - If targeted research is required, do that before concluding the item is blocked.
   - Persist resolved clarifications directly into `spec.md` and `decisions.md`.
   - If a true `human-action` blocker remains, stop with the blocker and a concrete remediation path instead of asking a new feature question.

6. Integration after EACH accepted resolution (incremental update approach):
    - Maintain in-memory representation of the spec (loaded once at start) plus the raw file contents.
    - For the first integrated answer in this session:
       * Ensure a `## Clarifications` section exists (create it just after the highest-level contextual/overview section per the spec template if missing).
       * Under it, create (if not present) a `### Clarification Session` subheading.
    - Append a bullet line immediately after acceptance: `- Clarification: <resolved item> → <final resolution>`.
    - Then immediately apply the clarification to the most appropriate section(s):
       * Functional ambiguity → Update or add a bullet in Functional Requirements.
       * User interaction / actor distinction → Update User Stories or Actors subsection (if present) with clarified role, constraint, or scenario.
       * Data shape / entities → Update Data Model (add fields, types, relationships) preserving ordering; note added constraints succinctly.
       * Non-functional constraint → Add/modify measurable criteria in Non-Functional / Quality Attributes section (convert vague adjective to metric or explicit target).
       * Edge case / negative flow → Add a new bullet under Edge Cases / Error Handling (or create such subsection if template provides placeholder for it).
       * Terminology conflict → Normalize term across spec; retain original only if necessary by adding `(formerly referred to as "X")` once.
    - If the clarification invalidates an earlier ambiguous statement, replace that statement instead of duplicating; leave no obsolete contradictory text.
    - Save the spec file AFTER each integration to minimize risk of context loss (atomic overwrite).
    - Preserve formatting: do not reorder unrelated sections; keep heading hierarchy intact.
    - Keep each inserted clarification minimal and testable (avoid narrative drift).

8. **Validation and Quality Assurance**:
   - Ensure each clarification is recorded exactly once in the Clarifications section
   - Verify updated sections resolve the ambiguities they were meant to address
   - Check that no contradictory statements remain in the specification
   - Maintain consistent terminology across all updated sections
   - Preserve Markdown structure and formatting

9. Write the updated spec back to `FEATURE_SPEC`.

10. Report completion (after clarification loop ends or early termination):
   - **Inference Summary**: Number of ambiguities resolved through context analysis
   - **Blocker Summary**: Number of remaining human-action blockers
   - Path to updated spec.
   - Sections touched (list names).
   - **Coverage summary table** listing each taxonomy category with Status:
     * **Inferred** (was Partial/Missing, resolved through context analysis - BEST outcome)
     * **Resolved** (was Partial/Missing, addressed through clarification work)
     * **Clear** (already sufficient)
     * **Deferred** (exceeds question quota or better suited for planning)
     * **Outstanding** (still Partial/Missing but low impact)
   - **Inference Sources**: List key context sources used (request.md, architecture docs, constitutional principles, etc.)
   - If any Outstanding or Deferred remain, recommend whether to proceed to `/gbm.plan` or revisit `/gbm.clarify` after new evidence appears.
   - Suggested next command.

**Behavior Rules**:
- **INFERENCE FIRST**: Always attempt to infer answers from available context before creating a blocker
- **Successful inference**: If all ambiguities resolved through inference, respond "All ambiguities resolved through context analysis - no human-action blockers remain" and suggest proceeding to `/gbm.plan`
- **Missing specification**: If specification file is missing, instruct user to run `/gbm.specify` first
- **No late interview rule**: Do not reopen feature-owned questions after request intake
- **Full coverage**: If no blockers remain due to successful inference, output compact coverage summary highlighting inference successes and suggest advancing to `/gbm.plan`

Context for prioritization: {ARGS}

- **CRITICAL**: Use the EXACT `command_id` value you captured in step 1. Do NOT use a placeholder or fake UUID.
11. Track command complete and trigger auto-upload:
    - Prepare results JSON per schema `docs/technical/telemetry-schemas.md#gbm-clarify` (include error details if command failed)
    - Run `.gobuildme/scripts/bash/post-command-hook.sh --command "gbm.clarify" --status "success|failure" --command-id "$command_id" --feature-dir "$SPEC_DIR" --results "$results_json" --quiet` (add `--error "$error_msg"` if failures occurred)
    - This handles both telemetry tracking AND automatic spec upload (if enabled in config.yaml)
    - If track-complete fails with "Command ID not found", you used the wrong command_id. Go back and check step 1 output.

## Clarification Quality Checker (gbm-clarification-questions skill)

**When evaluating whether any blocker truly remains**, run the `gbm-clarification-questions` skill to pressure-test the clarification set and confirm that no avoidable late question round is being introduced.

**Usage** (max_iterations=2):
- Mode policy for `gbm-clarification-questions`:
  - `full`: **required**
  - `lite`: recommended
  - `quickfix`: off (skip)
- Load `gbm-clarification-questions` from either `$SKILLS_DIR/gbm-clarification-questions/SKILL.md` or `skills/gbm-clarification-questions/SKILL.md` if present; apply it to validate the clarification set and any proposed blocker.
- The skill is analysis-only in this command: it MUST NOT create, update, or delete files. `/gbm.clarify` persists accepted outcomes in `spec.md` and `decisions.md`.
- The skill enforces: infer-before-escalate, decision-lock focus, and blocker quality rules.
- **Convergence**: clarification set accepted when the skill returns no rewrites, or max iterations reached.
- **If both skill paths are missing**:
  - `full`: block and emit `CLARIFY_QUALITY: NEEDS_REVISION` with `reason: missing_required_skill gbm-clarification-questions`
  - `lite`: warn and proceed with standard clarification
  - `quickfix`: skip silently

## Persona-Aware Continuation

**Detecting Persona** (always do this):
1. Read: `$GBM_ROOT/.gobuildme/config.yaml` → check `personas.default_persona` field (repo-level first)
2. If not found, read: `$WORKSPACE_ROOT/.gobuildme/config.yaml` → check `personas.default_persona` field (workspace fallback)
3. Store the value in variable: `$CURRENT_PERSONA`
4. If neither file exists or field not set → `$CURRENT_PERSONA = null`

**All Personas - Next Step**:
- **Primary**: Run `/gbm.plan` to generate the implementation plan
- **Optional**: Run `/gbm.checklist` first to validate specification quality

**For extended guidance**: Read `$GBM_ROOT/.gobuildme/templates/reference/persona-next-steps.md` for detailed focus areas per persona.

## Optional: Spec Repository Upload

After updating `spec.md` with clarifications, you can optionally upload the spec directory:

→ `/gbm.upload-spec` - Upload specs to S3 for cross-project analysis and centralized storage

*Requires AWS credentials. Use `--dry-run` to validate access first.*

Continuation Routing (always print at the end):

Read `.gobuildme/config.yaml` and inspect `harness.execution_mode` before presenting final routing guidance.

**Autonomous mode**:
- Continue directly into `/gbm.plan` in the same turn when clarify resolved the open questions and no true blocker class or gate failure remains.
- Do **not** treat a reminder to review the clarified content as an approval boundary in this mode.
- If the next phase command text is not already loaded by the host, load it yourself from the generated command pack or `.gobuildme/templates/commands/<next>.md` and execute it immediately in this same turn.
- Do **not** claim `/gbm.plan` "requires its own invocation", is "too large to continue inline", should wait for a "fresh session", or should stop at a "phase boundary" when no true blocker class or gate failure exists.
- If you stopped incorrectly and the user later says `continue`, resume from the canonical next phase; do **not** rerun `/gbm.clarify` unless the clarify artifacts are actually invalid and must be rebuilt.

**Human-in-the-loop mode**:
- Review the clarified content for alignment, completeness, and correctness before running the next command.
- Running the next command counts as approval + responsibility acceptance; no extra confirmation prompt is required.

**Not ready?**
- Re-run `/gbm.clarify` with specific questions or areas to address
- Manually edit `$FEATURE_DIR/spec.md` to make adjustments
- Run `/gbm.specify` to rebuild specification from scratch
