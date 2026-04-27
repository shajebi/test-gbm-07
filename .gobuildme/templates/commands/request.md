---
description: "Capture and clarify a feature request, creating the initial request document with goals and assumptions"
skills:
  - name: "gbm-workflow"
    mode_policy: { full: "reference", lite: "reference", quickfix: "reference" }
  - name: "gbm-assumption-extractor"
    mode_policy: { full: "recommended", lite: "recommended", quickfix: "off" }
  - name: "memex"
    mode_policy: { full: "recommended", lite: "off", quickfix: "off" }
  - name: "gbm-pattern-discovery"
    mode_policy: { full: "recommended", lite: "off", quickfix: "off" }
  - name: "gbm-connectors"
    mode_policy: { full: "optional", lite: "optional", quickfix: "off" }
  - name: "gbm-idea-refine"
    mode_policy: { full: "conditional", lite: "off", quickfix: "off" }
    activation: "discovery_requested == true"
  - name: "gbm-context-probe"
    mode_policy: { full: "conditional", lite: "off", quickfix: "off" }
    activation: "discovery_requested == true"
artifacts:
  - path: "$FEATURE_DIR/request.md"
    description: "Feature request document with goals, non-goals, assumptions, and open questions"
  - path: "$FEATURE_DIR/persona.yaml"
    description: "Feature persona assignment (driver persona and participant list)"
  - path: "$FEATURE_DIR/spec.md"
    description: "Prospective traceability artifact capturing intent at request time"
  - path: "$FEATURE_DIR/docs/references/PRD.md"
    description: "Lightweight shared PRD (only when discovery is requested or a request-authored PRD already exists)"
  - path: "$FEATURE_DIR/validation/prd-provenance.json"
    description: "Canonical PRD provenance for request-authored or PM-authored PRDs"
  - path: "$FEATURE_DIR/validation/request-skills.json"
    description: "Machine-readable receipts for request-phase skill execution decisions"
  - path: "$FEATURE_DIR/validation/request-skill-selection.json"
    description: "Machine-readable request-stage skill selection contract (always/conditional/reference decisions with reasons)"
  - path: ".gobuildme/policies/dev-environment.md"
    description: "Project-level runtime policy updated when locked decisions define tooling, layout, or execution conventions"
  - path: ".gobuildme/specs/epics/<epic>/slice-registry.yaml"
    description: "PR slice registry tracking all slices within an epic (created when splitting)"
scripts:
  sh: scripts/bash/create-request.sh --json
  ps: scripts/powershell/create-request.ps1 -Json
---
<!-- Workspace overlay: If MODE from preflight context is workspace or monorepo,
     and templates/workspace-partials/request.md exists, include its content. -->
## Output Style Requirements (MANDATORY)

- Clear status messages (success/error/warning)
- File paths as inline code, not separate lines
- Error messages: one line + actionable fix
- Tables for structured data, bullets for lists
- See _concise-style.md for full style guide
## Non-Code Artifact Safety (MANDATORY)

- When writing `request.md`, the prospective `spec.md`, reference notes, or other non-code markdown artifacts, avoid verbatim unsafe call signatures or exploit payload strings.
- Some repos run write-time security hooks on docs as well as code. Describe risks semantically instead, using phrasing like "dynamic code evaluation", "shell-string command execution", "unsanitized HTML rendering", or "unsafe deserialization".
- Do not include literal risky code snippets in these artifacts unless the user explicitly asks for exact tokens.

The user input after `/gbm.request` is the raw request to clarify. If the text includes a JIRA key (e.g., ABC-123) or a ticket URL, incorporate it.

**Slash-command guardrail**: You are already executing `/gbm.request`. Do **not** call `Skill(gbm.request)` or any other `/gbm.*` slash command via the `Skill` tool. Use the `Skill` tool only for actual GoBuildMe skills such as `gbm-workflow`, `gbm-assumption-extractor`, `memex`, `gbm-pattern-discovery`, or `gbm-connectors`.
## CRITICAL: Input Validation Gate

**Before proceeding with ANY work, validate that sufficient input was provided.**

- **Reject if**: `$ARGUMENTS` is empty/whitespace-only, contains only a persona name, or is too vague (e.g., "something", "a feature", "help me")
- **On rejection**: DO NOT invent features, assume intent, or use persona to guess. Respond with:
  ```
  ❌ **Insufficient input for /gbm.request**
  Please provide: what problem to solve, what feature to build, or a ticket reference.
  Examples: `/gbm.request Add user auth with OAuth` | `/gbm.request PROJ-123` | `/gbm.request Build REST API for inventory`
  ```
- **Proceed only if** input describes a problem, a feature, or a ticket reference with context
---
## Setup Completion Gate

Run the setup-completion check via script (already invoked by `create-request.sh`). If unavailable, check directly:

1. **Constitution**: `.gobuildme/policies/constitution.md` exists?
2. **Architecture** (existing codebases only): `.gobuildme/docs/technical/architecture/*.md` exists?

**Read `setup_gate_mode`** from `.gobuildme/config.yaml` → `workflow_enforcement`. Default: `block`. Values: `off`, `warn`, `block`.

| `setup_gate_mode` | Full workflow | Lite/Quickfix |
|---|---|---|
| `off` | Auto-continue silently | Auto-continue silently |
| `warn` | Emit warning, auto-continue | Emit warning, auto-continue |
| `block` *(default)* | **HARD BLOCK — no bypass** | Pause with prompt (user must respond) |

**If missing**, display: `⚠️ Bootstrap baseline incomplete. Missing: [constitution | project context]. Run gobuildme init --here first, or /gbm.setup for compatibility repair.`
- `N` or Enter on prompt → stop and surface setup commands.
---
## Discovery-First Routing Gate

**Read `discovery_gate_mode`** from `.gobuildme/config.yaml` → `workflow_enforcement`. Default: `advisory`. Values: `off`, `advisory`, `enforce`.

**Gate** (full mode only; skip in quickfix/lite). Triggers when existing codebase AND `$FEATURE_DIR/patterns.md` absent:

Prompt: `ℹ️ No pattern discovery report. A) Run /gbm.patterns now (recommended) B) Proceed to /gbm.specify directly`

| Mode | Behavior |
|---|---|
| `advisory` | Show prompt; auto-select A after 30s |
| `enforce` | Show prompt; B requires explicit user selection |
| `off` | Skip gate entirely |

**New projects** (no source files): skip this gate regardless of mode.
---
## Context Load Summary (print at command start)

```
Context Loaded:
  strategy  : full_load
  loaded    : constitution, architecture (if available), personas (if configured), project-context.md (if present)
  omitted   : spec, plan, tasks (not yet created)
```
## Helper Surfaces

- `create-request.sh` / `.ps1` owns request-path bootstrap, metadata capture, and the setup gate.
- `sync-dev-environment.sh` / `.ps1` owns request-time updates to `.gobuildme/policies/dev-environment.md`.
- `write-skill-selection.sh`, `write-skill-receipt.sh`, and `verify-skill-receipts.sh` own request-stage skill evidence.
- Use those helpers instead of hand-editing provenance or receipt artifacts.
- Canonical bootstrap invocation example:
  - Bash: `.gobuildme/scripts/bash/create-request.sh "@docs/prd.md"` or `.gobuildme/scripts/bash/create-request.sh "build feature X"`
  - PowerShell: `.gobuildme/scripts/powershell/create-request.ps1 "@docs/prd.md"` or `.gobuildme/scripts/powershell/create-request.ps1 "build feature X"`
  - Pass exactly one quoted request payload. Do **not** split the request across multiple positional arguments.
---
## AskUserQuestion Elicitation Protocol (request phase)

**Phase budget**: One normal opening intake checkpoint only. If the user must answer it, wait once, then close the feature-owned question window for the remainder of `/gbm.request`.
- Batch normal feature-owned questions into that single opening checkpoint before writing `decisions.md`, `request.md`, or the prospective `spec.md`.
- The opening checkpoint may include: workflow scale, execution mode, discovery opt-in, any additional references, PR slicing, and unresolved material conflicts that affect scope/order/slicing.
- After that checkpoint is answered, continue with evidence-backed resolution. Do **not** open a second late request interview.

**Workflow Scale and Execution Mode Checkpoint (MANDATORY)**: Load `gbm-workflow` first as reference context. Classify the smallest workflow family: quickfix, lite, full, QA, or PM; route if `/gbm.request` is wrong. Include execution mode (`human_in_the_loop` or `autonomous`) and discovery choice in the single opening checkpoint, persist with `gobuildme config harness --execution-mode <mode>`, and even in autonomous ask whether to run structured idea refinement, brainstorming, and context probing or proceed full-autonomous without optional discovery. If mode/discovery was already specified, record the source and do not re-ask.

**Context-first rule (MANDATORY)**: Answer from loaded artifacts first (constitution, architecture, grounding context, lessons, decisions.md). Ask user only when truly unresolved. Mark questions `context_answerable` or `user_required`.

**Autonomous judgment-call policy (MANDATORY when `execution_mode=autonomous`)**:
- Ordinary ambiguity, contradiction, and underspecification are reasoning work, not automatic stop conditions.
- Resolve with this precedence order: current user instruction -> locked `decisions.md` records -> repo reality/runtime constraints/tests -> constitution/policies -> governed memory/project context/lessons -> internal references -> external/provider docs -> weak request prose.
- Before escalating, do targeted research against codebase, memory/internal resources, and external/provider docs when a fact is not already grounded locally.
- When requirements conflict, surface the conflict explicitly, resolve it via source precedence and targeted research when one answer is defensible, and record the resolution in `decisions.md`. Do not silently carry conflicting requirements forward.
- PR slicing is a user-owned delivery choice in human-in-the-loop mode. In autonomous mode, preserve explicit user slicing instructions; otherwise choose the lowest-regret slice shape from source precedence and record the decision with evidence instead of stopping.
- For agent-made or `context_answerable` decisions, record `options_considered`, `evidence`, `confidence`, and `revisit_when` in `decisions.md`.
- Stop only for true blocker classes: conflict with explicit user intent or locked decisions, visible/destructive external actions requiring consent, missing credentials/access/resources, security/privacy/legal/compliance risk with no safe default, or no defensible option remaining after research.
**Question rules**: Max 4 options, short/concrete/mutually exclusive. Never re-ask locked decisions. Required field: `checkpoint_type: human-verify | decision | human-action`.
- Batch all normal feature-owned questions into the opening request checkpoint whenever practical. Do **not** split discovery, references, PR slicing, and material conflict surfacing into separate late question rounds.
- `human_in_the_loop`: use `AskUserQuestion` normally per checkpoint type.
- `autonomous`: ask only when a true blocker class remains after precedence lookup and targeted research. For PR slicing, auto-decide from explicit user intent, repo topology, locked decisions, and PR-slice thresholds; record the selected shape, options_considered, evidence, confidence, and revisit_when in `decisions.md`.
- This request-phase checkpoint is the only normal feature-owned question window for the feature. After `/gbm.request`, downstream phases must resolve feature ambiguity from evidence, locked decisions, and targeted research rather than reopening product/workflow questions.

**Canonical decisions.md record format** (persist every decision using this structure):
```markdown
## Decision: <short title>
status: locked|resolved|deferred
decision: <selected option>
rationale: <why>
owner: user|agent
phase: request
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

**Unresolved HIGH-risk items**: warn, record as Deferred, surface before `/gbm.plan`.

| Checkpoint type | `human_in_the_loop` | `autonomous` |
|---|---|---|
| `human-verify` | Pause in full mode; advisory in lite/quickfix | Advisory unless the finding hits a true blocker class |
| `decision` | Pause when a real user choice is required | Auto-decide when evidence-backed; pause only for true blocker classes |
| `human-action` | Block — unautomatable | Block — unautomatable |
---
## Step 0: Workspace-Aware Path Resolution (from script output)

Use `{SCRIPT}` output as source of truth for all paths:
- `WORKSPACE_ROOT`, `GBM_ROOT`, `FEATURE_DIR`, `CONSTITUTION_PATH`, `ARCHITECTURE_DIRS`, `MODE`.

Rules:
1. Feature artifacts always write to `FEATURE_DIR`.
2. Constitution/personas load from `WORKSPACE_ROOT`.
3. Architecture search order is module -> root via `ARCHITECTURE_DIRS`.
4. For epic slices, registry lives at:
   - local/cross_module: `$GBM_ROOT/.gobuildme/specs/epics/<epic>/slice-registry.yaml`
   - cross_repo: `$WORKSPACE_ROOT/.gobuildme/specs/epics/<epic>/slice-registry.yaml`
## Git Repository Check (Greenfield Projects)

Before creating branches/artifacts:
1. Verify git is available.
2. If repo is not initialized, offer `git init`.
3. If `.gobuildme/` exists and no commits exist, offer initial framework commit.
4. For sliced epics, recommend branch pattern `<epic>--<slice>`.
## Protected Branch Warning (MANDATORY - Before Any Work)

If current branch is protected (`main|master|develop|dev|staging|production|prod`):
- show warning,
- continue request capture only,
- keep request/specify/clarify/plan/tasks/analyze on the current branch if needed,
- make `/gbm.implement` the first hard feature-branch boundary,
- require a feature branch before `/gbm.implement`, `/gbm.verify`, `/gbm.review`, and `/gbm.push`.
---
1) Track command start:
   - Run `.gobuildme/scripts/bash/get-telemetry-context.sh --track-start --command-name "gbm.request" --feature-dir "$FEATURE_DIR" --parameters "$(.gobuildme/scripts/bash/build-telemetry-parameters.sh "$ARGUMENTS")" --quiet`
   - **CRITICAL**: Extract and store `command_id` from JSON output — required for step 8. Init `script_errors = []`.
   - If telemetry is unavailable or the JSON lacks `command_id`, leave `command_id` empty. Do **not** invent placeholders such as `unknown`.

1.5) **Capture deterministic frontmatter metadata once** (MANDATORY):
   - Derive timestamps from system time, not model judgment.
   - Bash:
     - `REQUEST_CREATED_AT="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"`
     - `REQUEST_CREATED_BY="$(git config user.name 2>/dev/null || echo "unknown")"`
   - PowerShell:
     - `$RequestCreatedAt = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")`
     - `$RequestCreatedBy = (git config user.name 2>$null); if (-not $RequestCreatedBy) { $RequestCreatedBy = "unknown" }`
   - Reuse the same timestamp/user values in both `request.md` and the request-phase prospective `spec.md`.
   - Do **not** invent, guess, or "pretty print" `created_timestamp`.

1.7) **Discovery Opt-In Question** (full mode only; skip in quickfix/lite):

**Purpose**: Before diving into request capture, ask the user whether they want structured idea refinement and context probing. This belongs to the single opening intake checkpoint together with additional references, PR slicing, and any unresolved material conflicts.

**Persona-influenced default**:

| Persona | Suggested default |
|---|---|
| `product_manager` | Suggest yes (PMs typically need discovery) |
| `architect` | Suggest yes (architects benefit from context probing) |
| `sre`, `maintainer` | Suggest no (typically working on well-defined operational changes) |
| All others | No suggestion (neutral question) |

**Ask**: `Would you like to run structured idea refinement and context probing before request capture? This surfaces prior lessons, memory, and codebase existence relevant to your request. (yes/no)`

If the active agent exposes a native structured question UI, you may present yes/no options there. Otherwise, ask in concise plain text.

**Record the answer** in the request checker:
```json
{"discovery_requested": true|false}
```

This choice controls only whether the optional discovery skills run before request capture. It does **not** change `harness.execution_mode`: in autonomous mode, both branches still continue through the normal `/gbm.*` chain once request-stage gates pass.

**If `discovery_requested: true`**:

a) **Run `gbm-idea-refine`**: Use the `Skill` tool first (name: `gbm-idea-refine`). If the active agent does not expose `Skill`, fall back to `$SKILLS_DIR/gbm-idea-refine/SKILL.md` or `skills/gbm-idea-refine/SKILL.md`. Run it against the user's raw request to refine the idea, surface demand-validation questions (evidence of need, current workaround/status quo, narrowest wedge, specific affected user/workflow), and sharpen the request scope. The skill is analysis-only — it MUST NOT create or modify files.
   - Write receipt: `write-skill-receipt.sh --feature-dir "$FEATURE_DIR" --command "gbm.request" --phase "phase0" --skill "gbm-idea-refine" --required false --mode-policy "conditional" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|missing|failed>" --summary "<one-line outcome>" --artifact "$FEATURE_DIR/request.md" --json`

b) **Run `gbm-context-probe`**: Use the `Skill` tool first (name: `gbm-context-probe`). If the active agent does not expose `Skill`, fall back to `$SKILLS_DIR/gbm-context-probe/SKILL.md` or `skills/gbm-context-probe/SKILL.md`. Run a lightweight probe covering: scoped memory, lessons, connectors, codebase existence check, and policy reminders relevant to the request.
   - Write receipt: `write-skill-receipt.sh --feature-dir "$FEATURE_DIR" --command "gbm.request" --phase "phase0" --skill "gbm-context-probe" --required false --mode-policy "conditional" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|missing|failed>" --summary "<one-line outcome>" --artifact "$FEATURE_DIR/request.md" --json`

c) **Write the lightweight shared PRD** at `$FEATURE_DIR/docs/references/PRD.md`:
   - Use the same canonical path the PM workflow uses. Do **not** create `$FEATURE_DIR/prd.md`.
   - Keep it lightweight: problem statement, goals/non-goals, success criteria, user stories or acceptance criteria, boundaries, open questions, assumptions, and references as available.
   - Write matching provenance at `$FEATURE_DIR/validation/prd-provenance.json` with:
     - `prd_source: "request"`
     - `prd_depth: "lightweight"`
     - `prd_path: "docs/references/PRD.md"`
     - `produced_by: "/gbm.request"`

**If `discovery_requested: false`**:
- Write receipts with `status=not_needed` for both `gbm-idea-refine` and `gbm-context-probe`.
- Do not fabricate a PRD just to satisfy the path. Planning may proceed without one when discovery was declined.

2) Persona (ask-if-missing; non-breaking):
   - If `$FEATURE_DIR/persona.yaml` missing:
     * Discover ids: `$GBM_ROOT/.gobuildme/config.yaml` → fallback `$WORKSPACE_ROOT/...` → fallback scan `.gobuildme/personas/*.yaml`
     * Preselect `personas.default_persona` from config; if absent, ASK user. ASK for optional participants (allow skip).
     * Write `$FEATURE_DIR/persona.yaml`: `feature_persona: <id>`, `participants: [id1, id2]`
   - When determined: enforce `required_sections["/request"]` from persona file; include `$GBM_ROOT/.gobuildme/templates/personas/partials/<id>/request.md` if present.
   - If declined: proceed as generalist, remind about `/gbm.persona`.

2.5) **Decisions-First: Load and Capture Pre-Locked Decisions**

**Step A — Load existing decisions**: If `$FEATURE_DIR/decisions.md` exists, extract all `status: locked` entries. Print summary: `Pre-locked decisions loaded: - <summary> (owner: <owner>)`. These are HARD CONSTRAINTS — do not reopen.

**Step B — Prompt for pre-locks** (only if `decisions.md` does not already exist):
Ask one concise, agent-native question:
`Do you want to lock any decisions before analysis? If yes, describe them now. If not, reply 'no'.`

If the active agent exposes a native structured question UI, you may present yes/no options there. Otherwise, do **not** emulate a widget with `A)` / `B)` chat prose.

If the user provides locked decisions: collect one decision at a time. Append canonical records to `$FEATURE_DIR/decisions.md`:
```markdown
## Decision: <short title>
status: locked
decision: <what>
rationale: <why>
owner: user
phase: request
answerability: user_required
options_considered: <list any viable alternatives the user rejected>
evidence: user instruction in /gbm.request
confidence: high
follow_up: none
revisit_when: only if the user explicitly reopens this decision
constraint: <hard constraint on implement/specify/plan/review>
locked_at: <ISO-8601>
```

Locked decisions are loaded as hard constraints by `/gbm.specify`, `/gbm.plan`, `/gbm.implement`, and `/gbm.review`.

**Step C — Sync project environment policy**: If `.gobuildme/policies/dev-environment.md` exists, update it in the same command whenever a locked decision establishes project-level tooling, runtime, framework, repo layout, serving model, or install/run/test/build/lint conventions. Promote the decision into the matching sections instead of leaving it only in `decisions.md`.

Examples:
- `Use uv` → package manager, install command, Python tooling notes
- `Monorepo with frontend/backend separation` → service architecture, layering rules
- `FastAPI serves static files` → frameworks, service architecture, deployment/runtime notes

Do not leave obvious project-level decisions stranded in `decisions.md` when they define how the project is built or run.

**Deterministic sync step (MANDATORY)**: After writing `decisions.md`, `request.md`, and the prospective `spec.md`, run:
- Bash: `$GBM_ROOT/.gobuildme/scripts/bash/sync-dev-environment.sh --feature-dir "$FEATURE_DIR" --source-phase request --json`
- PowerShell: `$GBM_ROOT/.gobuildme/scripts/powershell/sync-dev-environment.ps1 --feature-dir "$FEATURE_DIR" --source-phase request --json`

This helper updates recognized placeholders and refreshes a managed `## Project Decisions Applied` section in `.gobuildme/policies/dev-environment.md`.

2.6) **External Context Discovery** (MANDATORY — full and lite modes):

Collect additional references only during the single opening request checkpoint.

- If user input already contains URLs/Jira keys/Linear identifiers/file refs, extract them into `## References`, then include one concise prompt in the opening checkpoint for anything not already mentioned:
  `I found these references already. If you have any additional docs, tickets, repos, URLs, or file paths for this feature, paste them now. If not, reply 'none'.`
- If no references are present in the input, include one concise reference prompt in that same opening checkpoint:
  `If you have reference docs for this feature, paste the URLs, file paths, or identifiers now. If none, reply 'none'.`
- If the active agent exposes a native structured question UI, you may present issue tracker / design doc / related repo / none as choices there. Otherwise, do **not** render `Select all that apply` chat prose.
- Do **not** open a second late request follow-up just to gather more references after the opening checkpoint closes.
- Always write `## References` in `request.md`: if references were provided, list them; if not, write the explicit line `None provided at request time.`. These references are fetched during `/gbm.specify`.

**Provider preflight** (optional): If references include external URLs or issue tracker identifiers, load `gbm-connectors` skill via the `Skill` tool (name: `gbm-connectors`) or from `$SKILLS_DIR/gbm-connectors/SKILL.md` / `skills/gbm-connectors/SKILL.md` in **classification mode only** — classify providers and surface likely access blockers for the supplied references. Do NOT fetch content here, and do **not** run `gbm-connectors` as a generic readiness probe when no provider-backed references were supplied.

**Repo acquisition rule (MANDATORY when the requested work clearly spans other repos)**:
- If the request, ticket contents, or supplied references identify one or more target repositories that must be edited for this feature, ensure those repos are present before `/gbm.request` completes. Do **not** defer obvious missing target repos to `/gbm.specify`.
- Reuse the existing workspace acquisition surface; do **not** invent a parallel clone flow:
  - Already at a confirmed workspace/monorepo root: `gobuildme workspace clone <repo-ref>... --init-new`
  - Inside an explicit standalone repo (`mode: single`) or an unresolved empty-folder bootstrap root: `gobuildme workspace clone <repo-ref>... --bootstrap-here --init-new`
- Do **not** infer or promote a parent workspace during `/gbm.request`; the only allowed promotion path in request is bootstrapping the current root with `--bootstrap-here`.
- Prefer concrete repo refs in this order: local path, full git URL, then `owner/repo` slug.
- Clone only repos that are actually in scope for the requested implementation. Do **not** clone every repo mentioned in background documentation if the feature does not touch them.
- Never use raw `git clone`, `gh repo clone`, or ad-hoc shell clone flows during `/gbm.request`; repo acquisition must go through `gobuildme workspace clone` so manifest/workspace state stays coherent.
- `/gbm.request` is artifact capture and scoping only. Do **not** create target-repo feature branches, dispatch implementation agents, or begin coding across repos in this phase.
- If `workspace clone` reports `ambiguous`, `conflict`, or `invalid`, ask the user only for the missing repo mapping needed to proceed. Otherwise, request phase must finish with the target repos acquired and visible in workspace state.
- After successful acquisition, reflect the concrete repo set in `request.md` and any epic slice registry metadata written in this phase.

2.7) **Request-Stage Intelligence Receipts** (MANDATORY):

Use the `Skill` tool first whenever available. If the active agent does not expose a `Skill` tool, fall back to loading `SKILL.md` from either `$SKILLS_DIR/<skill>/SKILL.md` or `skills/<skill>/SKILL.md`.

**Skill-return continuation rule (MANDATORY)**:
- A skill response is an intermediate analysis result, not `/gbm.request` completion.
- After every `Skill(...)` invocation, immediately return to this Step 2.7 checklist, write that skill's receipt, then continue to the next skill disposition. For reference-only `gbm-workflow`, record the corresponding `request-skills.json` receipt with `status=ran` when actually loaded, `status=failed` if loading failed, or `status=not_needed` with `applicability.reason` if explicitly skipped. Do **not** invent `status=ran` if the skill was not actually loaded.
- Do **not** stop after a read-only skill says it created no files, does not persist artifacts, or recommends a later command. That statement only describes the skill boundary; `/gbm.request` still owns receipts, validation, post-command hook execution, and continuation routing.
- The first response after each receipt-producing skill return must be either the matching `write-skill-receipt` command or a concise statement that the skill is missing/service-unavailable followed by the matching receipt command.

- `gbm-workflow`: Load first as reference context for workflow scale, execution-mode, and discovery posture; record it through `$FEATURE_DIR/validation/request-skill-selection.json` with `classification=reference`; record the corresponding `$FEATURE_DIR/validation/request-skills.json` receipt with `status=ran`, `status=failed`, or `status=not_needed` plus `applicability.reason` as appropriate.
- `gbm-assumption-extractor`:
  - Run after context load and before finalizing `request.md`
  - Purpose: surface hidden assumptions and contradictions early
  - Record a receipt with `status=ran`; if the skill file is unavailable at both paths, record `status=missing`
- `memex`:
  - Run in lookup-only mode before locking request decisions
  - Purpose: pull conventions, invariants, and prior lessons relevant to the feature
  - Read `.gobuildme/config.yaml` first and constrain lookup to `project.context.retrieval_scope.memory_namespaces`; do **not** widen scope beyond the namespaces resolved during local bootstrap
  - If setup resolved a personal/solo project, keep memory scope project-local; do **not** infer org/tribe/squad ownership from memory results
  - Ignore unrelated memory entries outside the active retrieval scope or feature topic. Summarize only relevant items into `request.md` / prospective `spec.md`
  - In large enterprise contexts, distill memory/policy output to a very short relevant subset for this feature. Do **not** dump large rule corpora into `request.md`, `spec.md`, or the constitution
  - Do **not** rewrite `.gobuildme/manifest.json`, `.gobuildme/policies/policies-manifest.yaml`, `.gobuildme/policies/layers/{org,tribe,squad}.md`, or `.gobuildme/memory/project-context.md` in this phase
  - If the service is down or unconfigured, record `status=service_unavailable`
  - If the skill file is unavailable at both paths, record `status=missing`
- `gbm-pattern-discovery`:
  - Run only when this is an existing codebase and current patterns materially affect scoping
  - If the project is greenfield or pattern discovery adds no value at request time, record `status=not_needed`
  - Otherwise run it and record `status=ran`
- `gbm-connectors`:
  - If references include provider-backed URLs/IDs, run classification mode and record `status=ran`
  - If you invoke `gbm-connectors` for any supplied reference, the receipt must record `status=ran`; `status=not_needed` is valid only when the skill was not invoked at all
  - If no external references exist, record `status=not_needed`

**Receipt evidence rule**:
- Whenever a receipt uses `status=ran`, include at least one `--artifact` path pointing to the file whose content was materially informed by that skill.
- For request-phase skills, default to `--artifact "$FEATURE_DIR/request.md"`. Add `--artifact "$FEATURE_DIR/spec.md"` as well when the prospective spec changed from the skill output.

Write/update receipts immediately after each disposition:
- Bash: `$GBM_ROOT/.gobuildme/scripts/bash/write-skill-receipt.sh --feature-dir "$FEATURE_DIR" --command "gbm.request" --phase "phase1" --skill "<skill>" --required false --mode-policy "<recommended|optional>" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|not_needed|service_unavailable|missing|failed>" --summary "<one-line outcome>" --artifact "$FEATURE_DIR/request.md" --json`
- PowerShell: `$GBM_ROOT/.gobuildme/scripts/powershell/write-skill-receipt.ps1 --feature-dir "$FEATURE_DIR" --command "gbm.request" --phase "phase1" --skill "<skill>" --required false --mode-policy "<recommended|optional>" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|not_needed|service_unavailable|missing|failed>" --summary "<one-line outcome>" --artifact "$FEATURE_DIR/request.md" --json`

By the end of Step 2.7, `$FEATURE_DIR/validation/request-skills.json` must already exist. Do **not** postpone receipt creation to a later combined shell block.

3) **Architecture Check (Existing Codebases)**:

   **Repo root**: `git rev-parse --show-toplevel` or search upward for `.gobuildme/manifest.json`.

   a) **Detect codebase type**: Source files (`*.py`, `*.js`, `*.ts`, `*.go`, `*.java`, `*.rb`, `*.rs`, `*.cpp`, `*.cs`, `*.swift`) outside `.gobuildme/`, `node_modules/`, `.git/`, `vendor/` → **existing codebase**. None found → **new project** (skip this step).

   b) **Find architecture docs** (existing codebases only):
      - Primary: `$ARCHITECTURE_DIRS` → `system-analysis.md`
      - Fallback: repo root `architecture.md`, `ARCHITECTURE.md`, `docs/architecture.md`, `doc/architecture.md`
      - If found: load for scope-informed request (key modules, boundaries, integrations)

   c) **If missing** — check enforcement via `$WORKSPACE_ROOT/.gobuildme/config.yaml` → `workflow_enforcement`:

      | Condition | Action |
      |---|---|
      | `architecture_required_before_request: true` OR persona in `strict_architecture_personas` (architect, security_compliance, sre) | **HARD BLOCK**: `❌ Architecture Required. Run /gbm.architecture first.` |
      | Default (soft gate) | **Warn and continue**: `⚠️ No architecture docs. Consider /gbm.architecture for better PR slice boundaries.` |
      | Manifest missing | Treat as soft gate |

   d) **If found**: note key modules/services and integrations for PR slice proposals in step 5.

3.5) **Derive Branch Name** (before running setup script):

- Honor explicit `slug:` or `branch:` from user input. Otherwise derive 2-3 word kebab-case from core intent.
- **MUST NOT** include `slug`, `branch`, `feature`, or `request` in the name.
- Good: `session-service-stateless`, `auth-oauth-flow`, `payments-webhook` | Bad: `slug-session-service` ❌, `feature-payments` ❌
- Preferred handoff shape: put the directive on its own line before the request narrative, e.g. `slug: payments-webhook` on line 1 and the human request on later lines.
- Runtime recovery exists for malformed one-line input like `slug: payments-webhook Build the webhook flow`, but do **not** rely on it; keep the directive newline-separated from the narrative.

4) Run `{SCRIPT}` from repo root and parse: `BRANCH_NAME`, `REQUEST_FILE`, `SPEC_FILE`, `FEATURE_DIR`, mode/path metadata.

Core behavior: strip `slug:`/`branch:` directives; detect deployment mode + epic scope.

| Scenario | Actions |
|---|---|
| Continuing existing slice (`<epic>--<slice>`) | Load registry → verify slice → set `planned→in_progress` → resolve `request_path` → enforce repo match (cross_repo) |
| Adding new slice to epic | Check scope overlap → require user decision (`adjust\|continue\|cancel`) → append slice entry |
| Creating new epic | Init `slice-registry.yaml` → write first slice as `in_progress` → capture scope summary + mode |

**Stop conditions** (blocking): cross-repo slice from workspace root; registry integrity mismatch; repo mismatch for cross-repo slice.

5) **PR Scope Evaluation (MANDATORY - BEFORE WRITING request.md)**:

   **⚠️ CRITICAL: Perform BEFORE creating request.md. If strict mode triggers, STOP here.**

   **Step A: Count distinct concerns** — check all that apply: Backend API, Frontend UI, Database/models, Business logic, External integrations, Auth, Theming, Other. **Concern count = checked items.**

   **Step B: Estimate LoC** — sum estimates per component (API endpoint: 50-100, Frontend page: 100-200, DB model: 30-50, Service: 50-100, Theming: 50-100, Tests: 50-100% of impl).

   **Step C: Display Scope Assessment** (MANDATORY):
   ```
   📊 PR Scope Assessment — Concerns: [N] (≤2) | Est. LoC: [N] (<500) | Status: [✅ Within | ⚠️ Exceeds]
   ```

   **Step D: If exceeds** (concerns > 2 OR LoC > 500) — advisory only, never block:
   Warn with recommended PR slices and evaluate exactly two choices: `A) Split now (create registry with the smallest reviewable slices, then continue only the first slice)` and `B) Continue with the minimum viable PR count (single PR for local/cross_module, one PR per repo for cross_repo; justification required)`.

   Before presenting the choice, explicitly list any conflicting requirements that materially affect slicing, scope, or delivery order. Resolve conflicts that source precedence can settle; if any remain user-owned, summarize them alongside the PR-slicing question with a recommendation.

   **Execution-mode rule**:
   - This PR-slicing checkpoint belongs to the same opening request checkpoint as discovery opt-in, additional references, and any unresolved material conflicts. Do **not** split it into a later request interview.
   - `human_in_the_loop`: use `AskUserQuestion` with checkpoint type `decision`, then STOP and wait for the user response before writing `decisions.md`, `request.md`, or `spec.md`.
     - Before asking, write/update `verification/checkpoint.yaml` with:
       ```yaml
       command: gbm.request
       awaiting_user_input: true
       awaiting_user_input_reason: PR slicing decision required
       awaiting_checkpoint_type: decision
       awaiting_question_id: pr_slicing
       ```
     - When the user answers, clear the `awaiting_user_input*` checkpoint fields before resuming artifact generation.
   - `autonomous`: do **not** use `AskUserQuestion`, a native question UI, or a chat menu for PR slicing unless the slicing decision also hits a true blocker class after targeted research.
     - If the user explicitly requested one PR, multiple PRs, autonomous execution, commit/push, or PR creation, treat that as current user intent and preserve it unless it conflicts with a locked decision or unsafe external action.
     - If no explicit slicing instruction exists, choose the lowest-regret shape: single PR for local/cross_module work within a coherent repo, one PR per impacted repo bundle for cross_repo work, or smallest dependency-safe slices when the feature cannot produce a reviewable first slice otherwise.
     - Record the decision in `decisions.md` with `owner: agent`, `answerability: context_answerable`, `options_considered`, `evidence`, `confidence`, and `revisit_when`.
   - In either mode, do **not** silently rewrite an explicit user bundling instruction into a different shape.
   - In autonomous mode, resolve ordinary contradictions before asking. Escalate only if the bundle-shape decision also hits a true blocker class: explicit conflict with current user intent or locked decisions, visible external-repo action requiring consent, missing topology/access facts, or no defensible slice options after research.

   **If user chooses Option B (Continue)**:
   - Require explicit user-provided justification.
   - Persist that justification in `decisions.md` and `request.md`.
   - **Preserve the user's bundling intent. Do not silently rewrite "keep all same-repo work together" into one-ticket-per-PR slicing.**
   - For `local` or `cross_module`: continue as a single PR with no slice registry.
   - For `cross_repo`: create a slice registry with **one slice per impacted repo bundle**, not one slice per ticket. The current repo bundle is `in_progress`; other repo bundles remain `planned`.
   - For `cross_repo`, if multiple tickets touch the same repo, keep them together in that repo's slice unless the user explicitly asks for finer ticket-level slicing.
   - At workspace root, ask which repo should become the first in-progress repo bundle before writing repo-local artifacts.

   **If user chooses Option A (Split now)**:

   1. **Epic slug**: current feature slug. **Slice names**: kebab-case from scope summaries. Collision → append `-2`.

   2. **Determine Registry Root** (`$REGISTRY_ROOT`):

      | Deployment Mode | Registry Root | `mode` | Extra fields per slice |
      |---|---|---|---|
      | `single` | `$GBM_ROOT` | `local` | (none) |
      | `monorepo` (root or cross-module confirmed) | `$GBM_ROOT` | `cross_module` | `module_path` |
      | `monorepo` (local) | `$GBM_ROOT` | `local` | (none) |
      | `workspace` (at root or user confirms cross-repo) | `$WORKSPACE_ROOT` | `cross_repo` | `repo_path`, `repo_slug`, `repo_git_url` |
      | `workspace` (local) | `$GBM_ROOT` | `local` | (none) |

      `$GOBUILDME_SCOPE=cross` overrides prompting → use cross scope.

   3. **Create epics folder** if needed: `$REGISTRY_ROOT/.gobuildme/specs/epics/`

   4. **Create Slice Registry** at `$REGISTRY_ROOT/.gobuildme/specs/epics/<epic>/slice-registry.yaml`:
      ```yaml
      epic_slug: <epic>
      total_slices: N
      created_at: "<ISO-8601>"
      created_by: "<git config user.name>"
      mode: local | cross_module | cross_repo
      slices:
        - id: pr1
          slice_name: <name>
          scope_summary: "<description>"
          status: in_progress
          depends_on: null
          request_path: .gobuildme/specs/epics/<epic>/<slice>/request.md  # null at workspace root
          constitution_refs: []  # Populated in /gbm.plan
          # cross_module only: module_path | cross_repo only: repo_path, repo_slug, repo_git_url
        - id: pr2
          slice_name: <name>
          scope_summary: "<description>"
          status: planned
          depends_on: pr1
          request_path: null  # Set when in_progress
      ```

      **Repo identifiers** (cross_repo only): populate ONLY for current slice (PR-1). Other slices → null until `/gbm.request` runs from target repo.
      - Inside a repo: call `get_repo_identifiers()` from common.sh
      - At workspace root: prompt user for PR-1's target repo path; request_path stays null for ALL slices

   5. **Create PR-1 folder** (nested under epic):

      | Mode | At workspace root? | Artifact folder |
      |---|---|---|
      | `cross_repo` | Yes | **STOP** — user must `cd <repo>` and re-run `/gbm.request` |
      | `cross_repo` | No (inside repo) | `$GBM_ROOT/.gobuildme/specs/epics/<epic>/<slice>/` |
      | `local`/`cross_module` | n/a | `$REGISTRY_ROOT/.gobuildme/specs/epics/<epic>/<slice>/` |

      Set REQUEST_FILE, update registry `request_path`, proceed to Step 6 with PR-1 scope.

   6. Display: `📋 Slice registry created at ... Tracking N slices for epic: <epic>`

   **Key rules**: Registry lives at `$REGISTRY_ROOT/.../<epic>/slice-registry.yaml`. Artifacts live per-repo for cross_repo. `/gbm.request` NEVER writes to epic root — only slice folders.

   **If user chooses Option B (Continue)**:
   - Require explicit user-provided "Why One PR" justification.
   - For `local` and `cross_module`, proceed to Step 6 without a registry.
   - For `cross_repo`, write a repo-bundle slice registry first, then proceed to Step 6 only for the current repo bundle. Do **not** relabel that choice as a ticket-scoped `PR-1 of N tickets` plan unless the user explicitly asked for ticket-level slicing.

6) **Write request.md with metadata frontmatter** (MANDATORY):
   - **CRITICAL**: Generate with YAML frontmatter. NO template placeholders — replace all with actual values.

   ```markdown
   ---
   description: "<one-line summary>"
   metadata:
     feature_name: "<BRANCH_NAME, no slashes/special chars>"
     artifact_type: request
     # Multi-slice epics only: epic_slug: "<epic>" | slice_name: "<slice>"
     created_timestamp: "<REQUEST_CREATED_AT from step 1.5>"
     created_by_git_user: "<REQUEST_CREATED_BY from step 1.5>"
     input_summary:
       - "<5-10 goals from user's raw input ONLY — not from your Goals section>"
   ---
   # Request
   ```

   **Field rules**: `input_summary` must match user intent, not spec details. No input = STOP.

   **Required sections:**
   a) All metadata frontmatter fields filled.
   b) **Summary**: 2-4 sentences from user's exact request text.

   c) **Add `## Epic & PR Slice (Incremental Delivery)`** section:
      - Include table: Epic Link, PR Slice (`standalone` or `N/M`), Depends On
      - Include: `### This PR Delivers (In-Scope)` and `### Deferred to Future PRs (Out of Scope)`
      - Include `### PR Scope Assessment` (copy from step 5)

      **MUTUAL EXCLUSION RULE (MANDATORY)**:

      | Scenario | PR Slice | Deferred | Epic structure |
      |---|---|---|---|
      | Truly standalone | `standalone` | Empty or "None" | Not needed |
      | Has deferred work | `1/N` | PR-2, PR-3... | MUST create via Step 5 |
      | User insists single but large scope | `standalone` + "Why One PR" justification | Empty (include all work) | Not needed |

      **⛔ HARD STOP GATE**: If Deferred contains future PR refs AND (PR Slice = "standalone" OR no epic structure) → STOP, go back to Step 5 to create epic + registry, set `1/N`, then proceed.

      - Multi-slice epics: use `<epic>--<slice>` branch naming. Include `### Slice Registry` with registry path, current/next slice.
      - If scope exceeded + user continued: include `### Why One PR (Justification)`.

   d) **`## Goals`**: 5-10 specific, measurable goals (WHAT not HOW). Must match `input_summary` in frontmatter. No vague statements ("make it secure"). No secrets/PII.

   e) **`## Non-Goals`**: Explicitly list what is NOT in scope.

   f) **`## Assumptions`**: Technical and business assumptions.

   g) **`## Open Questions`**: Targeted questions to resolve ambiguities for specification.
      - Keep them as an ordered markdown list. `/gbm.specify` treats list order as stable IDs: `OQ-01`, `OQ-02`, ...

   h) **`## References`**:
      - Collect all normal reference input in the single opening request checkpoint.
      - If the input already mentioned references, extract them first, then ask once in that opening checkpoint for any additional docs/URLs/IDs/file paths not already listed.
      - If the input did not mention references, ask once in that opening checkpoint: `If you have external reference documents, paste the URLs, file paths, or IDs now. If none, reply 'none'.`
      - If the agent supports a native structured question UI, it may present issue tracker / design doc / related repo / none as options there.
      - Do **not** open a second late request round just to collect missing URLs/paths.
      - Always write `## References`.
      - If references were supplied, list the collected docs (prefixed `[Issue]`, `[Design]`, `[Repo]`, etc.).
      - If none were supplied, write the plain sentence `None provided at request time.` under `## References`.
      - Preserve local workspace file refs exactly as provided so `/gbm.specify` can load them later.
      - **Do NOT fetch content** — that happens in `/gbm.specify`. Record as-is.

7) **Save** to REQUEST_FILE. Print path and branch name.

7a) **Validate request artifacts** (MANDATORY before success):

Run the deterministic request-phase validator after writing `request.md` and the prospective `spec.md`:

- Bash: `.gobuildme/scripts/bash/validate-early-artifacts.sh --phase request --feature-dir "$FEATURE_DIR"`
- PowerShell: `.gobuildme/scripts/powershell/validate-early-artifacts.ps1 -Phase request -FeatureDir "$FEATURE_DIR"`

If validation exits non-zero, do **not** report success. Fix the request/spec artifacts, then re-run validation.

7b) **Write request skill-selection artifact** (MANDATORY before success):

After request artifacts and the discovery decision are final, write the canonical selection artifact before receipt verification:

- Bash: `$GBM_ROOT/.gobuildme/scripts/bash/write-skill-selection.sh --feature-dir "$FEATURE_DIR" --stage "request" --mode "full" --signal "discovery_requested=<true|false>" --json`
- PowerShell: `$GBM_ROOT/.gobuildme/scripts/powershell/write-skill-selection.ps1 --feature-dir "$FEATURE_DIR" --stage "request" --mode "full" --signal "discovery_requested=<true|false>" --json`

Replace `<true|false>` with the actual recorded discovery answer from Step 2. If you applied an explicit manual override for a conditional skill, write it to the stage override JSON first and re-run `write-skill-selection`.

7c) **Verify request skill receipts** (MANDATORY before success):

Run the shared verifier only **after** all Step 2.7 dispositions have been written, `$FEATURE_DIR/validation/request-skill-selection.json` exists, and `$FEATURE_DIR/validation/request-skills.json` exists. Do **not** combine `sync-dev-environment`, `write-skill-selection`, and `verify-skill-receipts` in one shell block before receipt creation.

Run the shared verifier and stop if any expected request-phase receipt is missing:
- Bash: `$GBM_ROOT/.gobuildme/scripts/bash/verify-skill-receipts.sh --feature-dir "$FEATURE_DIR" --command "gbm.request" --recommended-skill "gbm-assumption-extractor" --recommended-skill "memex" --recommended-skill "gbm-pattern-discovery" --recommended-skill "gbm-connectors" --require-artifacts-for-ran --json`
- PowerShell: `$GBM_ROOT/.gobuildme/scripts/powershell/verify-skill-receipts.ps1 --feature-dir "$FEATURE_DIR" --command "gbm.request" --recommended-skill "gbm-assumption-extractor" --recommended-skill "memex" --recommended-skill "gbm-pattern-discovery" --recommended-skill "gbm-connectors" --require-artifacts-for-ran --json`

If verification fails, do not report success. Update the missing disposition(s), then re-run verification.

8) **Track complete** — **CRITICAL**: use EXACT `command_id` from step 1 (not placeholder).
   - Prepare results JSON per `$GBM_ROOT/.gobuildme/docs/technical/telemetry-schemas.md#gbm-request`
   - Run `.gobuildme/scripts/bash/post-command-hook.sh --command "gbm.request" --status "success|failure" --command-id "$command_id" --feature-dir "$FEATURE_DIR" --results "$results_json" --quiet` (add `--error "$error_msg"` on failure)
   - If `post-command-hook` exits non-zero, the command failed. Do **not** report success.
   - If "Command ID not found": wrong command_id — recheck step 1 output.
## Optional: Spec Repository Upload

`/gbm.upload-spec` — Upload specs to S3 (requires AWS credentials; use `--dry-run` first).

Continuation Routing (only after the hook succeeds):

Read `.gobuildme/config.yaml` and inspect `harness.execution_mode` before presenting final routing guidance.

**Autonomous mode**:
- Continue directly into the mandatory next `/gbm.*` phase in the same turn when request passed and no true blocker class or gate failure exists.
- Do **not** treat "review the generated content" as an approval boundary in this mode.
- Do **not** ask the user to review `request.md`, `spec.md`, or `decisions.md` before continuing when the next phase is already mandatory.
- Do **not** end the assistant turn immediately after saying you will continue. Start the next phase in the same turn.
- If the next phase command text is not already loaded by the host, load it yourself from the generated command pack or `.gobuildme/templates/commands/<next>.md` and execute it immediately in this same turn.
- Do **not** claim the next phase "requires its own invocation", is "too large to continue inline", should wait for a "fresh session", or should stop at a "phase boundary" when no true blocker class or gate failure exists.
- If you stopped incorrectly and the user later says `continue`, resume from the canonical next phase; do **not** rerun `/gbm.request` unless the request artifacts are actually invalid and must be rebuilt.
- Use `resume-state.json`, continuation routing, and the codebase/persona routing below to choose the immediate continuation. In standard full-mode feature work this is usually `/gbm.specify`; only reroute through `/gbm.patterns` or `/gbm.pm.discover` when the request explicitly requires that path.

**Human-in-the-loop mode**:
- Ask the operator to review generated content for alignment, completeness, and correctness before running the next command.
- Running the next command counts as approval + responsibility acceptance; no extra confirmation prompt is required.
## Spec Semantics — Prospective Spec Creation

Add `spec_semantics: true` to request.md frontmatter. Create `$FEATURE_DIR/spec.md` (target ~20-30 lines; hard cap 30).

**Read `canonical_dir`**: from `$GBM_ROOT/.gobuildme/config.yaml` → `spec_semantics.canonical_dir` (default: `specs/system`).

**Capability check**: scan `$GBM_ROOT/.gobuildme/$CANONICAL_DIR/` directories for existing capability slugs.
- Match found → use exact slug, `Status: MODIFIES existing`, prefix ACs with `[ADDS]`/`[MODIFIES]`
- No match → `Status: ADDS new capability`, describe fully

**Template** (`$FEATURE_DIR/spec.md`):
```markdown
---
description: "{summary}" | metadata: feature_name, artifact_type: spec, spec_semantics: true, created_timestamp, created_by_git_user, input_summary
---
# Spec: {feature-name}
## Capability Area — {slug} | Status: {MODIFIES existing | ADDS new capability}
## Acceptance Criteria — [ ] {[ADDS/MODIFIES] concrete, testable, from request only}
## Non-Goals — {from request.md or "None documented"}
```

**Rules**: ACs from request/goals only (no invented requirements). Do **not** harden ambiguous session identity or middleware into concrete mechanisms such as cookie-based session IDs unless the request or locked decisions explicitly say so. Use the same `REQUEST_CREATED_AT` and `REQUEST_CREATED_BY` captured in step 1.5. Keep the artifact compact: ≤30 lines total, compact frontmatter (no more than 5 `input_summary` bullets), and no gratuitous spacer lines. `/gbm.specify` enriches and locks ACs later.

**Not ready?** Edit `$FEATURE_DIR/request.md` manually, add context, or re-run `/gbm.request` with more detail.
---

**Recommended Continuation:**

0) **Load Context**: Read `$SKILLS_MANIFEST_PATH` (<5KB). Load `$CONSTITUTION_PATH` if exists. On-demand: architecture, persona YAML, `project-context.md`. Search: `gobuildme harness search "<query>"`. Rule: load ONLY what current task needs.

1) **Next command**:

   | Codebase state | Next commands |
   |---|---|
   | Existing (code present) | `/gbm.patterns` → `/gbm.assumptions` → `/gbm.specify` |
   | New/empty or patterns already run | `/gbm.specify` directly |
   | Product Manager persona | `/gbm.pm.discover` → `/gbm.specify` |

   Skip discovery only if patterns/assumptions already run this session or project is trivially new.

2) **Persona focus**: Surface `required_sections` from persona YAML. Backend/fullstack → API contracts, data model; frontend → components, UX; architect → NFRs, boundaries; sre → SLOs; security → threat model. QA → `/gbm.qa.scaffold-tests`.

3) **Output**: `📋 Feature Request Created` — show feature name, persona, file path, then next action by mode. In autonomous mode, report the continuation path briefly and continue; do **not** stop for an artifact-review approval prompt when the next `/gbm.*` phase is already mandatory.
   - In autonomous mode, do **not** finish the response after printing the continuation sentence. Immediately begin the routed next command in the same turn.
   - Do **not** tell the user that `/gbm.specify` needs its own slash invocation or that the template must be loaded in a separate turn. Load it and continue.
