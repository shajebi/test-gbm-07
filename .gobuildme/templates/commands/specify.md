---
description: Create or update the feature specification from a natural language feature description.
scripts:
  sh: scripts/bash/setup-specify.sh --json "{ARGS}"
  ps: scripts/powershell/setup-specify.ps1 -Json "{ARGS}"
skills:
  - name: "gbm-pattern-discovery"
    mode_policy: { full: "required", lite: "recommended", quickfix: "off" }
  - name: "memex"
    mode_policy: { full: "recommended", lite: "optional", quickfix: "off" }
  - name: "gbm-assumption-extractor"
    mode_policy: { full: "recommended", lite: "recommended", quickfix: "off" }
  - name: "gbm-research-codebase"
    mode_policy: { full: "recommended", lite: "optional", quickfix: "off" }
  - name: "gbm-research"
    mode_policy: { full: "recommended", lite: "optional", quickfix: "off" }
  - name: "gbm-visual-ideation"
    mode_policy: { full: "conditional", lite: "off", quickfix: "off" }
    activation: "request.md or spec.md describes browser-visible UI routes, layouts, screens, dashboards, modals, wizards, or other explicit visual direction work"
  - name: "gbm-spec-quality"
    mode_policy: { full: "required", lite: "recommended", quickfix: "off" }
  - name: "gbm-source-driven-development"
    mode_policy: { full: "recommended", lite: "optional", quickfix: "off" }
artifacts:
  - path: "$FEATURE_DIR/spec.md"
    description: "Feature specification with requirements, acceptance criteria, and technical constraints. Metadata is automatically recorded for audit trail (created timestamp, author, artifact path)."
  - path: "$FEATURE_DIR/research/codebase/"
    description: "Codebase investigation findings with file:line citations (from Step 5.5)"
  - path: "$FEATURE_DIR/research/external/"
    description: "External research findings with URL citations (from Step 5.5)"
  - path: "$FEATURE_DIR/validation/specify-skills.json"
    description: "Machine-readable receipts for specify-phase skill execution decisions"
  - path: "$FEATURE_DIR/validation/specify-skill-selection.json"
    description: "Machine-readable specify-stage skill selection contract (always/conditional/reference decisions with reasons)"
  - path: "$FEATURE_DIR/validation/relevant-context.json"
    description: "Compact feature-scoped shortlist of relevant constitution clauses, policy rules, lessons, and governed-memory items"
  - path: ".gobuildme/policies/dev-environment.md"
    description: "Project-level runtime policy refreshed when specification decisions define tooling or execution conventions"
---
## Output Style Requirements (MANDATORY)

**Specification Output**:
- 3-5 bullets per section (more only when acceptance criteria require full coverage)
- One-sentence section intros - no multi-paragraph preambles
- Tables for entity attributes, acceptance criteria matrices, and comparisons
- Given-When-Then format for acceptance criteria - keep each AC to 3-5 lines
- No restating the feature description in different words

**Test Specifications**:
- Test case names must be self-documenting (no comments explaining what test does)
- Group related test cases - max 10 per test file section
- Reference AC IDs, don't repeat AC text

**Functional Requirements**:
- Action-first language ("System validates..." not "The system should validate...")
- One requirement per bullet
- Testable and specific (no vague adjectives without quantification)

For complete style guidance, see .gobuildme/templates/_concise-style.md
## Non-Code Artifact Safety (MANDATORY)

- When writing `spec.md`, reference notes, or other non-code markdown artifacts, avoid verbatim unsafe call signatures or exploit payload strings.
- Some repos run write-time security hooks on docs as well as code. Describe risks semantically instead, using phrasing like "dynamic code evaluation", "shell-string command execution", "unsanitized HTML rendering", or "unsafe deserialization".
- Do not include literal risky code snippets in these artifacts unless the user explicitly asks for exact tokens.
## Context Load Summary (print at command start)

```
Context Loaded:
  strategy  : selective_load
  loaded    : constitution, request.md, architecture (if available), patterns.md (if available), project-context.md (if available)
  omitted   : plan, tasks (not yet created)
```
## Helper Surfaces

- `setup-specify.sh` / `.ps1` owns feature-path bootstrap and specify-time contract setup.
- `relevant-context.sh` / `.ps1` owns `validation/relevant-context.json` and the mirrored `## Relevant Context` shortlist.
- `sync-dev-environment.sh` / `.ps1` owns spec-time updates to `.gobuildme/policies/dev-environment.md`.
- `write-skill-selection.sh`, `write-skill-receipt.sh`, and `verify-skill-receipts.sh` own specify-stage skill evidence.
<!-- DEEP APPENDIX START -->
## AskUserQuestion Elicitation Protocol (specify phase)

**Phase budget**: No normal feature-owned question rounds. The request-stage approval window is already closed. Continue until ALL of the following are resolved from artifacts, targeted research, and locked decisions:
- All unclear or contradictory assumptions are surfaced and resolved or explicitly blocked
- All high-stakes decisions are either already locked or defensibly resolved from evidence
- All known risks are acknowledged and mitigations decided
- ACs are unambiguous and complete

Stop only for true blocker classes that cannot be resolved without human action (missing access/credentials/resources, destructive consent, or no defensible option after research). If such a blocker remains, record a one-line reason in `$FEATURE_DIR/decisions.md`.

**Context-first answer rule (MANDATORY)**:
- First, try to answer using all loaded artifacts (`constitution`, architecture docs, grounding context, lessons learned, references, existing `decisions.md`).
- If context fully and unambiguously answers a question: do NOT ask the user — record it as `context_answerable` in decisions.md.
- If context is absent, partial, or contradictory: resolve it via source precedence and targeted research. Do **not** reopen feature-owned questions here; record the result as `context_answerable` or `user_required` only when a true blocker class forces a stop.
- In both `human_in_the_loop` and `autonomous`, clarify feature behavior from evidence first. Execution mode changes phase continuation, not whether `/gbm.specify` may reopen product/workflow interviews.
- **Do not over-infer implementation mechanisms**: a `context_answerable` decision must be directly grounded in loaded sources. Do not invent concrete middleware, libraries, storage mechanisms, or framework internals unless a loaded artifact explicitly chooses them. If the source only establishes a requirement (for example, "session-scoped in-memory state"), keep the spec at that level or stop with a true blocker if no defensible grounding exists.
- **State-management guardrail**: if loaded artifacts only require session-scoped in-memory state, do **not** silently introduce concrete mechanisms such as cookie-based session IDs, `SessionMiddleware`, Redis, or database-backed persistence. Either keep the requirement at the abstract "session-scoped in-memory state" level or stop with a true blocker if a concrete mechanism is required and ungrounded.
- **UI-interaction guardrail**: do **not** invent client-side interaction semantics such as whether a button inserts, replaces, wraps, appends to, or clears the current expression/input unless the request, locked decisions, existing behavior, or explicit prior user answer establishes that behavior. If only the capability is known ("add a sin button"), keep the AC at that level or record it as unresolved rather than asserting an exact interaction.

**Autonomous judgment-call policy (MANDATORY when `execution_mode=autonomous`)**:
- Treat ambiguity and contradictions as reasoning work, not automatic stop conditions.
- Resolve with this precedence order: current user instruction -> locked `decisions.md` records -> repo reality/runtime constraints/tests -> constitution/policies -> governed memory/project context/lessons -> internal references -> external/provider docs -> weak request prose.
- Before escalating, do targeted research against codebase, memory/internal resources, and external/provider docs when the needed fact is not already grounded locally.
- For agent-made or `context_answerable` decisions, record `options_considered`, `evidence`, `confidence`, and `revisit_when` in `decisions.md`.
- Stop only for true blocker classes: conflict with explicit user intent or locked decisions, visible/destructive external actions requiring consent, missing credentials/access/resources, security/privacy/legal/compliance risk with no safe default, or no defensible option remaining after research.
- Never ask for continuation approval. Protected-branch setup before implementation, a large upcoming edit batch, possible context pressure, desire for artifact review, or the fact that `/gbm.implement` will write source files are invalid reasons to open a native question UI or a chat menu.

**Agent-native interaction rule**:
- Do **not** open new feature-owned question rounds in `/gbm.specify`.
- If a true `human-action` blocker remains (for example missing credentials, missing external access, or destructive consent), you may use the active agent's native structured question UI when available.
- Otherwise, stop with the blocker and concrete remediation instead of asking for product/workflow choices.

**Mandatory answer schema** (persist to `$FEATURE_DIR/decisions.md` using the canonical record format):
```markdown
## Decision: <short title>
status: resolved|locked|deferred
decision: <selected option>
rationale: <why>
owner: user|agent
phase: specify
answerability: context_answerable|user_required
supersedes: <earlier decision title or locked_at timestamp when this replaces a prior choice>
options_considered: <short list of viable options considered>
evidence: <paths, URLs, tests, memory entries, or artifact names that grounded the choice>
confidence: high|medium|low
source_question: OQ-XX  # required only when this decision resolves request.md -> ## Open Questions
follow_up: <next action if applicable>
revisit_when: <trigger that would reopen this choice>
constraint: <hard constraint on downstream phases; required when status=locked>
locked_at: <ISO-8601 timestamp when status=locked>
```

**Development environment policy sync**: When locked or resolved decisions define project-level tooling, runtime, framework, serving model, repo topology, or install/run/test/build/lint conventions, update `.gobuildme/policies/dev-environment.md` in the same command. Use `decisions.md`, request intent, and the emerging specification to replace matching placeholders and capture the current project runbook.

**Deterministic sync step**: After writing `spec.md` and persisting decisions, run:
- Bash: `$GBM_ROOT/.gobuildme/scripts/bash/sync-dev-environment.sh --feature-dir "$FEATURE_DIR" --source-phase specify --json`
- PowerShell: `$GBM_ROOT/.gobuildme/scripts/powershell/sync-dev-environment.ps1 --feature-dir "$FEATURE_DIR" --source-phase specify --json`

Unresolved HIGH-risk assumptions must block a **direct** `/gbm.plan` jump until resolved via `/gbm.assumptions`. In `autonomous` mode this is not a pause boundary: route immediately into `/gbm.assumptions` in the same turn, then continue to `/gbm.plan` if the assumptions gate prints `READY TO PLAN`.

The user input to you can be provided directly by the agent or as a command argument - you **MUST** consider it before proceeding with the prompt (if not empty).

User input:

$ARGUMENTS

The text the user typed after `/gbm.specify` in the triggering message **is** the feature description. Assume you always have it available in this conversation even if `{ARGS}` appears literally below. Do not ask the user to repeat it unless they provided an empty command.
<!-- DEEP APPENDIX END -->

Given that feature description, do this:

**Slash-command guardrail**: You are already executing `/gbm.specify`. Do **not** call `Skill(gbm.specify)` or any other `/gbm.*` slash command via the `Skill` tool. Use the `Skill` tool only for actual GoBuildMe skills listed in the frontmatter.

**Script Output Variables**: The `{SCRIPT}` output above provides key paths. Parse and use these values:
- `FEATURE_DIR` - Feature directory path (e.g., `.gobuildme/specs/<feature>/` or `.gobuildme/specs/epics/<epic>/<slice>/`)
- `SPEC_FILE` - Path to spec.md
- `REQUEST_FILE` - Path to request.md
- `SKILLS_DIR` - Agent-specific skills directory (e.g., `.claude/skills` for Claude, `.augment/skills` for Auggie)

1. Track command start:
   - Run `.gobuildme/scripts/bash/get-telemetry-context.sh --track-start --command-name "gbm.specify" --feature-dir "$FEATURE_DIR" --parameters "$(.gobuildme/scripts/bash/build-telemetry-parameters.sh "$ARGUMENTS")" --quiet` from repo root.
   - **CRITICAL**: Capture the JSON output and extract the `command_id` field. Store this value - you MUST use it in step 11 for track-complete.
   - Example: If output is `{"command_id": "abc-123", ...}`, store `command_id = "abc-123"`
   - Initialize error tracking: `script_errors = []`

2. **Load Persona Configuration** (with Participants Support):

   **Resolution order**: `$FEATURE_DIR/persona.yaml` → `$GBM_ROOT/.gobuildme/config.yaml` → `$WORKSPACE_ROOT/.gobuildme/config.yaml`
   - Extract `feature_persona` (driver) and `participants` list
   - Active personas = [driver] + participants (driver-only if participants empty/missing)

   **Merge required sections**: For each active persona, read `.gobuildme/personas/<id>.yaml` → extract `required_sections["/specify"]` → union all sections as required spec headings.

   **Include persona partials**: For each active persona, if `templates/personas/partials/<id>/specify.md` exists, include under `### <Persona Name> Considerations`.

   | Condition | Action |
   |-----------|--------|
   | Participant file missing | Skip with warning, continue |
   | Driver file missing | Fall back to default_persona |
   | No valid personas | Proceed as generalist |

   **Validation**: Report active personas, merged required sections by persona, confirm spec contains all merged sections.

3. Run the script `{SCRIPT}` from repo root and parse its JSON output for BRANCH_NAME and SPEC_FILE. If a `REQUEST_FILE` exists alongside the spec (created via `/gbm.request`), load it for context. If `$FEATURE_DIR/docs/references/PRD.md` exists, load it and carry over Goals, Non‑Goals, and Success Metrics into the specification (reconcile differences explicitly). All file paths must be absolute.
   - For single quotes in args like "I'm Groot", use escape syntax: e.g 'I'\''m Groot' (or double-quote if possible: "I'm Groot").
  **IMPORTANT** You must only ever run this script once. The JSON is provided in the terminal as output - always refer to it to get the actual content you're looking for.

4. **External References — Discover and Load**:

   1. Check `$FEATURE_DIR/request.md` for `## References` section
   2. If no References section (and request.md exists): do **not** ask for more references here. Proceed with the recorded request context, then note the absence and continue. Skip the old late-phase reference interview.
   3. **Resolve every listed reference before proceeding**:
      - Local workspace file refs (for example `docs/PRD.md`) must be read directly from the repo and persisted as normalized notes or copies under `$FEATURE_DIR/docs/references/`.
      - Provider-backed refs (GitHub/Jira/Confluence/Linear/ClickUp/Google Workspace/etc.) must be resolved via authenticated connector flow when available.
      - Generic URLs must be fetched via `WebFetch` when no provider-specific path exists.
   4. **Provider-aware resolution**: Load `gbm-connectors` skill via the `Skill` tool (name: `gbm-connectors`) or from `$SKILLS_DIR/gbm-connectors/SKILL.md` / `skills/gbm-connectors/SKILL.md`. Use it to classify each reference by provider (GitHub, Atlassian, ClickUp, Linear, Google Workspace, generic URL) and resolve via the authenticated connector path. If the skill is unavailable, fall back to `WebFetch` directly.
      - Save resolved content to `$FEATURE_DIR/docs/references/<sanitized-title>.md`
      - Use fetched content to inform requirements, API contracts, design decisions, and ACs
      - Resolution failure: note provider, what was tried, and what access is needed in `$FEATURE_DIR/docs/references/<sanitized-title>.md` — then continue (non-blocking)
      - **Completion rule**: a non-empty `request.md -> ## References` section must leave behind at least one persisted file under `$FEATURE_DIR/docs/references/`

5. **Load Context via Skills Registry**:
   a. Read `$SKILLS_MANIFEST_PATH` (compact registry, <5KB)
   b. **REQUIRED** (load only if they exist):
      - `$CONSTITUTION_PATH` — governance rules
      - `$FEATURE_DIR/request.md` — original user request (REQUIRED)
   c. **ON-DEMAND** (check registry `.exists` before loading):
      - Architecture → check `gobuildme-architecture` skill, load specific file needed
      - Entities → check `gobuildme-feature-specs` for `data-model.md`
      - Persona guidance → load active persona YAML from `gobuildme-personas`
      - External references → `$FEATURE_DIR/docs/references/` (if exists, non-blocking)

      **Architecture** (when needed for this command):
      - Check `gobuildme-architecture` skill exists in registry
      - If exists: load needed files via `gobuildme harness search "architecture" --json`
      - **BLOCKING**: If codebase exists but no architecture files found → Stop and display: "❌ Architecture required. Run `/gbm.architecture` first."
      - **Skip for**: New/empty projects with no existing source code.

   d. **SEARCH**: `gobuildme harness search "<query>" --feature <name> --json`
   e. **RULE**: Load ONLY what the current task needs. Never eagerly load all available artifacts.

5.4. **Mandatory Brainstorming Pass** (before research and interview):

   - Brainstorm at least two plausible solution shapes or implementation approaches before locking the spec.
   - Surface likely failure modes, edge cases, integration risks, and tooling/platform unknowns.
   - Use this pass to seed Step 5.5 research questions and Step 7a interview questions.
   - Do **not** treat the first plausible implementation idea as settled design without this pass.
<!-- DEEP APPENDIX START -->
## Pattern Discovery + Assumption Extraction (gbm-pattern-discovery + gbm-assumption-extractor skills)

**Run `gbm-pattern-discovery` skill** to surface established conventions before writing the spec:

- Use the `Skill` tool first (name: `gbm-pattern-discovery`). If the active agent does not expose `Skill`, fall back to `$SKILLS_DIR/gbm-pattern-discovery/SKILL.md` or `skills/gbm-pattern-discovery/SKILL.md`.
- Run it against architecture context, constitution, and `request.md`.
- Apply discovered patterns to inform the specification (conventions to follow, anti-patterns to avoid, integration points).
- The skill is analysis-only in this command: it MUST NOT create, update, or delete files.
- For canonical persisted pattern evidence used by `/gbm.validate` (`pattern_evidence` check), run `/gbm.patterns` to produce `$FEATURE_DIR/patterns.md` with an `Evidence Quality Verdict`.
- **Greenfield rule**: if there are no source files yet, `gbm-pattern-discovery` may legitimately conclude `not_needed`. Record that outcome honestly; do **not** rewrite it to `ran` just to satisfy receipt verification.
- When a required skill legitimately lands on `status=not_needed`, make the `--summary` the concrete applicability reason and, when useful, pass `--applicability not_needed --applicability-reason "<why>"`. Required skills do **not** rely on hidden allowlists.
- **If both skill paths are missing**:
  - **full mode**: stop and display `❌ gbm-pattern-discovery skill is required in full mode. Install/create $SKILLS_DIR/gbm-pattern-discovery/SKILL.md (or skills/gbm-pattern-discovery/SKILL.md) and re-run /gbm.specify.`
  - **lite mode**: warn `⚠️  gbm-pattern-discovery skill not found — skipping analysis in lite mode` and continue.
  - **quickfix mode**: skip silently.
  - If `patterns.md` is missing on an existing codebase, run `/gbm.patterns` before `/gbm.validate`.
- After the disposition, write/update the receipt immediately:
  - Bash: `$GBM_ROOT/.gobuildme/scripts/bash/write-skill-receipt.sh --feature-dir "$FEATURE_DIR" --command "gbm.specify" --phase "phase1" --skill "gbm-pattern-discovery" --required true --mode-policy "required" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|not_needed|missing|failed>" --summary "<one-line outcome or explicit not_needed reason>" [--applicability not_needed --applicability-reason "<why pattern discovery was not applicable>"] --artifact "$FEATURE_DIR/spec.md" --json`
  - PowerShell: `$GBM_ROOT/.gobuildme/scripts/powershell/write-skill-receipt.ps1 --feature-dir "$FEATURE_DIR" --command "gbm.specify" --phase "phase1" --skill "gbm-pattern-discovery" --required true --mode-policy "required" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|not_needed|missing|failed>" --summary "<one-line outcome or explicit not_needed reason>" [--applicability not_needed --applicability-reason "<why pattern discovery was not applicable>"] --artifact "$FEATURE_DIR/spec.md" --json`

**Run `gbm-assumption-extractor` skill** to surface implicit assumptions before the requirements interview:

- Use the `Skill` tool first (name: `gbm-assumption-extractor`). If the active agent does not expose `Skill`, fall back to `$SKILLS_DIR/gbm-assumption-extractor/SKILL.md` or `skills/gbm-assumption-extractor/SKILL.md`.
- Run it against `request.md` and all loaded context.
- The skill surfaces unstated assumptions, contradictions, and knowledge gaps.
- Use skill output to seed the elicitation interview in step 7a (Category A items especially).
- The skill is analysis-only in this command: it MUST NOT create, update, or delete files. Use `/gbm.assumptions` to persist `assumptions.md`.
- **If both skill paths are missing**: warn `⚠️  gbm-assumption-extractor skill not found — skipping` and continue.
- After the disposition, write/update the receipt immediately:
  - Bash: `$GBM_ROOT/.gobuildme/scripts/bash/write-skill-receipt.sh --feature-dir "$FEATURE_DIR" --command "gbm.specify" --phase "phase1" --skill "gbm-assumption-extractor" --required false --mode-policy "recommended" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|missing|failed>" --summary "<one-line outcome>" --artifact "$FEATURE_DIR/spec.md" --json`
  - PowerShell: `$GBM_ROOT/.gobuildme/scripts/powershell/write-skill-receipt.ps1 --feature-dir "$FEATURE_DIR" --command "gbm.specify" --phase "phase1" --skill "gbm-assumption-extractor" --required false --mode-policy "recommended" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|missing|failed>" --summary "<one-line outcome>" --artifact "$FEATURE_DIR/spec.md" --json`

**Run `memex` skill** to pull governed memory before requirements are locked:

- Use the `Skill` tool first (name: `memex`). If the active agent does not expose `Skill`, fall back to `$SKILLS_DIR/memex/SKILL.md` or `skills/memex/SKILL.md`.
- Use it in lookup / inspection mode only.
- Retrieve current `project` / `project_path` memory relevant to the feature: `policy_principle`, `invariant`, `convention`, `lesson`, `anti_pattern`, `reviewer_focus`, `escalation_precedent`, and `operational_heuristic`.
- Read `.gobuildme/config.yaml` first and constrain lookup to `project.context.retrieval_scope.memory_namespaces`; do **not** widen scope beyond the namespaces resolved during local bootstrap.
- If bootstrap resolved a personal/solo project, keep memory scope project-local; do **not** infer org/tribe/squad ownership from memory results.
- Ignore unrelated memory entries outside the active retrieval scope or feature topic. Summarize only relevant items into `spec.md`, research artifacts, and interview prompts.
- In large enterprise contexts, distill memory/policy output to a very short relevant subset for this feature. Do **not** dump large rule corpora into `spec.md`, research notes, or the constitution.
- Before finalizing `spec.md`, materialize that shortlist into `validation/relevant-context.json`. The helper owns the managed `## Relevant Context` block in `spec.md`; do not hand-maintain a second prose copy.
- Use the returned context to refine unknowns, contradictions, and interview questions before writing the spec.
- The skill is analysis-only in this command: it MUST NOT create, update, or delete repo files, and it MUST NOT mutate governed memory unless the user explicitly asks.
- Do **not** rewrite `.gobuildme/manifest.json`, `.gobuildme/policies/policies-manifest.yaml`, `.gobuildme/policies/layers/{org,tribe,squad}.md`, or `.gobuildme/memory/project-context.md` in this phase.
- **If both skill paths are missing**: warn `⚠️  memex skill not found — skipping governed memory lookup` and continue.
- **If the memory service is unavailable or unconfigured**: note the blocker and continue with local GoBuildMe artifacts only.
- After the disposition, write/update the receipt immediately:
  - Bash: `$GBM_ROOT/.gobuildme/scripts/bash/write-skill-receipt.sh --feature-dir "$FEATURE_DIR" --command "gbm.specify" --phase "phase1" --skill "memex" --required false --mode-policy "recommended" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|service_unavailable|missing|failed>" --summary "<one-line outcome>" --artifact "$FEATURE_DIR/spec.md" --json`
  - PowerShell: `$GBM_ROOT/.gobuildme/scripts/powershell/write-skill-receipt.ps1 --feature-dir "$FEATURE_DIR" --command "gbm.specify" --phase "phase1" --skill "memex" --required false --mode-policy "recommended" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|service_unavailable|missing|failed>" --summary "<one-line outcome>" --artifact "$FEATURE_DIR/spec.md" --json`

5.4.1. **Materialize Relevant Context Artifact** (MANDATORY):

- Build a compact shortlist with at most 5 items per category:
  - `constitution_clauses`
  - `policy_rules`
  - `lessons`
  - `memory_items`
- Every shortlisted item must have a one-line `summary` and one-line `relevance`.
- Only mark `lessons[*].verification_candidate=true` when the lesson implies a concrete proof obligation for this feature; whenever you do, include one-line `proof_shape`.
- If governed memory is unavailable or returns nothing relevant, still write the artifact with empty `lessons` / `memory_items` arrays.
- The empty JSON below is a schema skeleton only. Replace it with the actual shortlisted items before running the helper. Keep a category empty only when nothing materially relevant belongs there.
- Use a temporary JSON draft file, run the shared helper, then delete the temporary file after the helper succeeds:
  - Bash:
    ```bash
    tmp_json="$(mktemp)"
    cat > "$tmp_json" <<'JSON'
    {
      "constitution_clauses": [],
      "policy_rules": [],
      "lessons": [],
      "memory_items": []
    }
    JSON
    "$GBM_ROOT/.gobuildme/scripts/bash/relevant-context.sh" write \
      --feature-dir "$FEATURE_DIR" \
      --generated-by "/gbm.specify" \
      --manifest-path "$GBM_ROOT/.gobuildme/manifest.json" \
      --constitution-path "$CONSTITUTION_PATH" \
      --input-file "$tmp_json" \
      --json
    rm -f "$tmp_json"
    ```
  - PowerShell:
    ```powershell
    $tmpJson = New-TemporaryFile
    @'
    {
      "constitution_clauses": [],
      "policy_rules": [],
      "lessons": [],
      "memory_items": []
    }
    '@ | Set-Content -Path $tmpJson -Encoding utf8
    & "$GBM_ROOT/.gobuildme/scripts/powershell/relevant-context.ps1" write `
      --feature-dir "$FEATURE_DIR" `
      --generated-by "/gbm.specify" `
      --manifest-path "$GBM_ROOT/.gobuildme/manifest.json" `
      --constitution-path "$CONSTITUTION_PATH" `
      --input-file "$tmpJson" `
      --json
    Remove-Item $tmpJson -Force
    ```
- The helper also syncs `spec.md -> ## Relevant Context` as a managed block:
  - heading required: `## Relevant Context`
  - keep the `<!-- GBM-MANAGED-START: relevant-context -->` / `<!-- GBM-MANAGED-END: relevant-context -->` markers intact
  - max 10 bullets total
  - each bullet must stay one line
  - format: `- [TYPE] SUMMARY — RELEVANCE`
- `spec.md` must also declare `## User-Facing Routes` as the structured source of browser-coverage truth:
  - use the table headers `Route | Kind | Notes`
  - mark only real clean-browser surfaces as `page`
  - use `api`, `asset`, or `internal` for non-page routes so `/gbm.plan` does not infer browser coverage from prose
- Treat `validation/relevant-context.json` as a feature-scoped lens only. It complements the constitution and future `active-principles.json`; it does not replace them.

5.5. **Targeted Research for Unknowns** (before interview):

   Classify each identified unknown into:

   | Category | Skill | Persist to | Example |
   |----------|-------|-----------|---------|
   | codebase-researchable | `gbm-research-codebase` (`$SKILLS_DIR/` or `skills/`) | `$FEATURE_DIR/research/codebase/<sanitized-question>.md` | "Does auth middleware support RBAC?" |
   | external-researchable | `gbm-research` (`$SKILLS_DIR/` or `skills/`) — searches web **and** authenticated providers (Jira, Confluence, Slack, Linear, GitHub, Google Workspace, ClickUp) via `gbm-connectors` | `$FEATURE_DIR/research/external/<sanitized-topic>.md` | "Does Stripe support idempotency on refunds?", "What did the team decide about retry logic?" |
   | user-required | N/A — carry into blocker analysis | N/A | — |

   - Update resolved unknowns to "Researched: [answer]"
   - Pending framework/tool/library/API/platform capability questions are **not** acceptable leftovers at the end of `/gbm.specify`. Research them now or stop with a concrete blocker; do not leave them as `Pending`.
   - **Gate status propagation**: Prepend YAML frontmatter with `gate_status` from skill's `## Validation Summary`
   - **Mode enforcement**: full=recommended, lite=optional, quickfix=off
   - Use the `Skill` tool first for `gbm-research-codebase` / `gbm-research`; fall back to direct `SKILL.md` loading only if the active agent does not expose `Skill`
   - **If skills not found**: warn, record `status=missing`, and carry unresolved items into blocker analysis
   - For external/provider documentation research, persist bullet lines with the primary-source URL and explicit version or release context (for example `version 16.0.0`, `v2.3`, or `SDK 1.12`) so `ai-documentation-research` can validate the citation structure later.
   - Do **not** claim provider, library, API, or team-decision facts were "verified", "confirmed via docs", or "confirmed with the team" unless a persisted research artifact or connector-backed reference actually exists for that claim.
   - **Receipt rule**: write/update a receipt for `gbm-research-codebase` and `gbm-research` immediately after the disposition using the shared `write-skill-receipt` wrappers. Valid statuses here are `ran|not_needed|service_unavailable|missing|failed`.
   - Whenever a research skill uses `status=ran`, include at least one `--artifact` pointing at the persisted research file(s), e.g. `--artifact "$FEATURE_DIR/research/codebase/<question>.md"` or `--artifact "$FEATURE_DIR/research/external/<topic>.md"`.
   - Treat external/provider research as REQUIRED when the request, locked decisions, or references introduce a specific framework, library, provider capability, auth stack, browser runner, or visual-regression expectation that is not already grounded in repo artifacts.
   - If the feature clearly involves browser-visible or layout-sensitive UI work, load `gbm-visual-ideation` via the `Skill` tool (name: `gbm-visual-ideation`) or from `$SKILLS_DIR/gbm-visual-ideation/SKILL.md` / `skills/gbm-visual-ideation/SKILL.md` before locking `## Solution Brainstorm`.
   - Use `gbm-visual-ideation` to compare 2-3 materially different UI directions, not cosmetic variants of the same screen, then carry the chosen direction into `spec.md` and `decisions.md` when it becomes a real constraint.
   - If the host agent offers a browser/image companion and seeing the options would materially help, human-in-the-loop mode may offer it once and require explicit user consent before using it. In autonomous mode, do **not** stop for optional visual assistance; continue text-only unless the user already explicitly requested image/browser ideation.
<!-- DEEP APPENDIX END -->

6. **PR Slice Scope Assessment (PR-Friendly Incremental Delivery)**:

   - Extract PR slice context from `$FEATURE_DIR/request.md` `## Epic & PR Slice (Incremental Delivery)` section. If missing: `PR Slice: standalone`, Deferred empty.
   - If the locked request-stage slice choice is no longer defensible, stop with a concrete remediation path back to `/gbm.request` or `/gbm.iterate`. Do **not** reopen PR-slicing choice inside `/gbm.specify`.

6.5. **Explicit Assumption Surfacing** (MANDATORY — before interview):

Before starting the interactive requirements interview, explicitly surface and document all implicit assumptions found in the request, loaded architecture context, and constitution. For each assumption:
- State the assumption in one sentence.
- Classify its risk: HIGH (could cause rework if wrong), MEDIUM (scope-affecting), LOW (cosmetic).
- Note the source: request.md, architecture, constitution, or inferred.
- Mark each as `confirmed`, `unconfirmed`, or `contradicted`.

Unconfirmed HIGH-risk assumptions MUST be resolved before spec creation (Category A items), but `/gbm.specify` must resolve them from evidence and locked decisions first. In autonomous mode, do **not** run an interview or ask a confirmation question; route through `/gbm.assumptions` immediately only when the assumptions gate is the required resolution surface.

6.6. **Three-Tier Boundaries** (MANDATORY section in spec.md):

The specification MUST include a `## Boundaries` section with three tiers:

| Tier | Label | Meaning | Examples |
|------|-------|---------|----------|
| 1 | **Always do** | Non-negotiable constraints from constitution, policies, or locked decisions | Input validation, auth checks, error logging, accessibility |
| 2 | **Ask first** | Decisions that require user confirmation before the agent acts | Technology choice, migration strategy, breaking API changes, UI framework selection |
| 3 | **Never do** | Explicitly forbidden actions for this feature | Direct DB writes bypassing ORM, hardcoded secrets, skipping tests, modifying unrelated modules |

**Source-driven development for Tier 2**: When Tier 2 items involve framework or library decisions, load `gbm-source-driven-development` via the `Skill` tool (name: `gbm-source-driven-development`) or from `$SKILLS_DIR/gbm-source-driven-development/SKILL.md` / `skills/gbm-source-driven-development/SKILL.md` to validate framework API correctness and get authoritative documentation. Record a receipt with `status=ran` if invoked, `status=not_needed` if no framework research is needed.
- Bash: `$GBM_ROOT/.gobuildme/scripts/bash/write-skill-receipt.sh --feature-dir "$FEATURE_DIR" --command "gbm.specify" --phase "phase1" --skill "gbm-source-driven-development" --required false --mode-policy "recommended" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|not_needed|missing|failed>" --summary "<one-line outcome>" --artifact "$FEATURE_DIR/spec.md" --json`

The Boundaries section is an addition to the existing spec structure. It works alongside the existing delta-spec lifecycle (ADDED/MODIFIED/REMOVED/RENAMED sections) and must not break spec-semantics validation or merge operations.

7a. **Autonomous Requirements Resolution** (MANDATORY — do this before writing the spec):

   **Purpose**: Surface non-obvious requirements, unresolved tradeoffs, and hidden constraints before implementation, then resolve them from evidence without reopening feature-owned questions.

   **Analyze what's underspecified** in request.md and loaded context. Flag items by category:

   | Category | Human-in-the-loop | Autonomous | What to Surface |
   |----------|-------------------|------------|-----------------|
   | **A — Unclear/contradictory assumptions** | Always ask | Resolve if source precedence + research yields one defensible option; otherwise escalate | Unstated assumptions about state/role/data/environment; conflicts between request and architecture/constitution; vague claims ("fast", "handle all cases") |
   | **B — High-stakes decisions** | Always ask (explicit user confirmation required) | Resolve only when one lowest-regret option is clearly supported and bounded; otherwise escalate | Irreversible choices (schema, API contracts, migrations); cross-team/external deps; security/auth; cost/complexity/rollback tradeoffs; data isolation/privacy; secrets/logging boundaries; regulated workflow escalation |
   | **C — Behavioral unknowns** | Ask if not answerable from context | Ask only if still unresolved after context lookup and targeted research | Failure/error UX; misuse scenarios (empty/malformed/duplicate input); concurrency/ordering; backwards compat; scale/volume limits; approach tradeoffs |

   **Context-first rule**: Categories A, B, and C all resolve from evidence first. Use targeted research, request-stage decisions, and source precedence. Do **not** run a new interactive interview in `/gbm.specify`.

   **Escalation rule**: If no defensible option remains after research, stop only for a true blocker class. Emit a concise blocker with remediation instead of opening a new product/workflow question round.

   **Incorporate all answers** into spec (step 8). Every decision/resolution becomes an AC or constraint. Persist to `$FEATURE_DIR/decisions.md` using the mandatory schema.

   **Open-question rule**: If `request.md` already contains `## Open Questions`, `/gbm.specify` must preserve per-question traceability.
   - Treat the ordered list as stable IDs: `OQ-01`, `OQ-02`, ...
   - If you resolve a question in `decisions.md`, include `source_question: OQ-XX` on that `phase: specify` decision record.
   - If you rewrite a question into the spec's Assumptions & Unknowns table, tag the row text with `[OQ-XX]` and make the row non-pending.
   - Every request open question must be covered by one of those traced outputs before `/gbm.specify` can succeed.

   **Important**: Do not skip the ambiguity/risk scan even if the request seems clear. In both execution modes, it means resolving from evidence first and escalating only for true blocker classes.
<!-- DEEP APPENDIX START -->
7. **Specification Creation with Metadata Frontmatter** (MANDATORY - YOU MUST DO THIS):
   - **CRITICAL**: You must write the actual specification content to SPEC_FILE WITH metadata frontmatter
   - **DO NOT leave the template placeholders** - replace them with real content

   **Enrich-or-Create logic** (check before writing):

   | spec.md State | Action |
   |--------------|--------|
   | Exists, `artifact_type: spec` | **Enrich**: Expand minimal prospective artifact to full `spec-template.md` structure (all mandatory sections). Update ACs with interview results (AC-001/E01/B01/P01/S01/R01). Update `artifact_type` → `specify`. Preserve: Non-Goals, description, input_summary, created_by_git_user. Optionally add: specified_by_git_user, specified_at. |
   | Exists, `artifact_type: specify`, `workflow_mode: lite/quickfix` | **Enrich** (escalated to full): same expansion as above, update `workflow_mode` → `full`. |
   | Exists, `artifact_type: specify`, `workflow_mode: full` or missing | **Skip** — already fully specified. Proceed to Delta Spec Generation. |
   | Missing or empty | **Create from scratch** with `artifact_type: specify` using template below. |

   **Reference**: Load `$GBM_ROOT/.gobuildme/templates/spec-template.md` for complete section structure.
   **System-derived metadata**: Capture these values before writing the artifact and reuse them exactly:
   - Bash: `SPECIFY_CREATED_AT="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"` and `SPECIFY_CREATED_BY="$(git config user.name 2>/dev/null || echo "unknown")"`
   - PowerShell: `$SPECIFY_CREATED_AT = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")` and `$SPECIFY_CREATED_BY = (git config user.name 2>$null); if (-not $SPECIFY_CREATED_BY) { $SPECIFY_CREATED_BY = "unknown" }`
   - Do **not** invent, guess, or "pretty print" these metadata values inside Markdown.
   **Mandatory sections**: Summary, Goals, Relevant Context, Non-Goals, Epic & PR Slice Context, Capability Area, Solution Brainstorm, User Flows, User-Facing Routes, Acceptance Criteria (all categories), End-State Verification Outcomes, Requirements (Functional, Key Entities, Resource Constraints), API Contract, NFRs / SLIs & SLOs, Constitution Alignment, Assumptions & Unknowns, Complexity Budget.

   **PR Slice Sections (MANDATORY)**:
   - Add a section near the top of `spec.md`:
     * `## Epic & PR Slice Context (Incremental Delivery)`
     * Include: Epic Link/Name (optional), PR Slice (`standalone` or `N/M`), and an explicit "This PR Delivers" list
   - Add: `## Deferred to Future PRs (Out of Scope)`:
     * List deferred scope for PR-2/PR-3 with dependencies
     * **Rule**: Deferred items MUST NOT appear in this slice's Acceptance Criteria or tasks.md

   **Template for create-from-scratch** (when spec.md is missing or empty):
   ```markdown
   ---
   description: "[One-line summary of specification]"
   metadata:
     feature_name: "[BRANCH_NAME from step 1, without special chars]"
     artifact_type: specify
     created_timestamp: "<SPECIFY_CREATED_AT>"
     created_by_git_user: "<SPECIFY_CREATED_BY>"
     input_summary:
       - "[Key requirement 1 from specification]"
       - "[Key requirement 2]"
       - "[Key requirement 3]"
       - "[Continue with 5-10 total key requirements/features]"
   ---

   # [Feature Name] Specification

   [Rest of specification content...]
   ```

   **Metadata Field Details:**
   - `feature_name`: From BRANCH_NAME (must match request.md feature_name)
   - `created_timestamp`: Reuse `SPECIFY_CREATED_AT` exactly as captured above
   - `created_by_git_user`: Reuse `SPECIFY_CREATED_BY` exactly as captured above
   - `input_summary`: **CRITICAL** — 5-10 key points extracted ONLY from USER INPUT (not your generated spec content). If no user input: `input_summary: []` or reference request.md input_summary.

   **Required Actions:**
   a) **Replace template placeholders**:
      - `[FEATURE NAME]` → actual feature name from user description
      - `[###-feature-name]` → actual BRANCH_NAME from step 1
      - `[DATE]` → current date
      - `$ARGUMENTS` → the user's feature description

   b) **Fill in Summary, Goals, and User Flows sections**:
      - Write `## Summary` as one short paragraph explaining what the feature is and why it matters
      - Write `## Goals` as 2-5 concrete user or business outcomes
      - Write primary user story as one clear paragraph in `## User Flows`
      - Create key scenarios in Given-When-Then format
      - Keep narrative compact — detailed scenarios go in Acceptance Criteria

   c) **Generate complete Acceptance Criteria** (all GWT format, specific + testable):

      | Category | ID Prefix | Content |
      |----------|-----------|---------|
      | Happy Path | AC-001+ | Core functionality that must work |
      | Error Handling | AC-E01+ | System behavior when things go wrong |
      | Edge Cases | AC-B01+ | Boundary conditions, unusual scenarios |
      | Performance | AC-P01+ | Non-functional requirements (where relevant) |
      | Security | AC-S01+ | Access control requirements (where relevant) |
      | Resource Constraints | AC-R01+ | Data volume caps, API call budgets, processing time limits (**REQUIRED** for data fetching/ingestion features) |

      Additional AC rules:
      - Do **not** assert ungrounded UI state transitions. For example, "tap `sin` transforms `3.14` into `sin(`" is only valid when that exact interaction has been decided or observed from context.
      - If the behavior is still undecided, move it into `Assumptions & Unknowns` or block/remediate instead of freezing it into an AC.
      - For malicious-input and security ACs, describe the input class semantically (for example, "dynamic code invocation attempt" or "non-arithmetic content"), not as a literal exploit payload string, unless exact tokens are explicitly required.
      - Every AC must have at least one planned proof path: a test case in `## Test Specifications`, an `EST-*` end-state suite, or an explicit manual verification plan/waiver. Do **not** leave orphaned ACs with no declared verification path.

   c2) **Define End-State Verification Outcomes** (MANDATORY):
      - Add `## Solution Brainstorm` to `spec.md` with at least two plausible solution options or shapes considered before the final spec is locked.
      - When `gbm-visual-ideation` ran, make those options reflect materially different UI directions rather than cosmetic variants.
      - Add `## End-State Verification Outcomes` to `spec.md` using `EST-` identifiers.
      - Capture the externally visible journeys or system-level outcomes that must be proven before merge.
      - Every major happy path should map to at least one `EST-` item; include important failure-path or recovery outcomes when they must be proven end to end.
      - If the feature changes browser/UI behavior, include at least one explicit UI journey so `/gbm.plan` can declare a required browser-level suite later (prefer Playwright unless the repo already standardizes another runner).
      - If an outcome explicitly requires screenshot-comparison or visual-regression proof, annotate that `EST-*` line with `[visual_assertion_mode=screenshot_compare]` (or `visual_regression`) so later phases can read structured intent instead of inferring it from prose alone.
      - Keep these outcomes implementation-agnostic: describe user/system behavior, not specific test files.
      - Every `EST-*` outcome declared here must later appear as a matching suite row in `plan.md -> ## End-State Verification Plan`, and that suite must set `Required = Yes`.

   d) **Generate Test Specifications (MANDATORY - TDD)** ⭐:
      - **CRITICAL**: Each AC → 1+ test cases. Define test file organization.

      **Format** (per major component — Unit / Integration / Contract):
      ```
      ### [Type] Tests: [Component/Feature/Endpoint]
      - **Test File**: tests/[type]/[path]/test_[name].py
      - **Endpoint**: [METHOD] [PATH]  <!-- contract tests only -->
      - **Test Cases**:
        - test_[scenario]() - [description] (AC-XXX)
      ```

      Example: `test_user_creation_with_valid_data() - Creates User from name+email (AC-001)` in `tests/unit/models/test_user.py`

      Test specs enforce TDD: they prevent post-implementation test writing and let `/gbm.plan` assign tests as Phase 1 tasks.
      - Before concluding `/gbm.specify`, cross-check that every AC ID appears in `## Test Specifications`, `## End-State Verification Outcomes`, or an explicit manual verification/waiver note. Missing mappings are blockers.

   d2) **Carry forward Non-Goals** (MANDATORY):
      - Create an explicit `## Non-Goals` section in `spec.md`
      - When enriching a prospective spec, preserve the exclusions already captured during `/gbm.request`
      - Reconcile with `request.md` so the spec's exclusions remain aligned with the declared feature scope
      - If no non-goals are documented, write `None documented.`

   e) **Create Functional Requirements**:
      - Extract specific functional requirements from the feature description
      - Ensure each requirement is testable and unambiguous
      - Link requirements to corresponding acceptance criteria

   e2) **Add API Contract section** (if applicable):
      - Document any external interfaces the feature defines or changes
      - Include endpoints/events/commands, request shape, response shape, and compatibility notes
      - If there are no external interface changes, write `N/A — no API or contract changes`

   f) **Fill in Key Entities section** (if applicable):
      - Identify data entities involved in the feature
      - Define entity relationships and attributes

   f2) **Define Resource Constraints** (if applicable — REQUIRED for data fetching/ingestion/external API features):
      - Data volume cap, API call budget, processing time limit, storage budget
      - These become AC-R series criteria. If unspecified, ask user before proceeding with unbounded operations.

   g) **Use architectural context**:
      - data-collection.md = RAW DATA only, not architecture docs
      - Existing codebase: use YOUR architecture docs in `.gobuildme/docs/technical/architecture/`
      - New project: use constitutional principles as foundation
      - Ensure spec aligns with architectural patterns; note constraints/dependencies

   h) **Save the completed specification** to SPEC_FILE

   i) **Document Assumptions & Unknowns** (MANDATORY):

   Create structured table in spec.md (AT LEAST ONE ROW, or explicit N/A row if none):

   | ID | Assumption/Unknown | Type | Risk | Mitigation | Resolution |
   |----|-------------------|------|------|------------|------------|
   | A-01 | [OQ-01] [Statement believed true but unvalidated] | Assumption | High/Med/Low | [Validation action] | Pending |
   | U-01 | [OQ-02] [Knowledge gap needing research] | Unknown | High/Med/Low | [Resolution action] | Pending |

   **Risk**: High = invalidates approach, Medium = significant rework, Low = minor impact.

   **Resolution values by type**:

   | Resolution | Assumption | Unknown |
   |------------|-----------|---------|
   | Pending | Initial state | Initial state |
   | Validated/Researched | Confirmed true with evidence | Resolved through investigation |
   | Accepted | Risk accepted with rationale | — |
   | Deferred | Validate in /gbm.clarify | Research in /gbm.clarify |
   | Invalidated | Proven false, redesign needed | Blocks approach, redesign needed |

   HIGH risk items MUST have resolution before proceeding. Medium/Low can remain Pending.

   j) **Set Complexity Budget** (MANDATORY):

   Based on grounding-context.md complexity baselines:

   **Relative Complexity**:
   - "Same order of magnitude as [baseline feature name]"
   - Example: "Similar to User Registration (4 files, ~200 LoC, medium complexity)"

   **Numeric Budget** (rough estimate):
   - Files to change: [number]
   - Estimated LoC: [number]
   - Complexity: Simple / Medium / Complex

   **Justification** (if exceeding similar features):
   - [Explain why this is more complex than comparable features]
<!-- DEEP APPENDIX END -->
## Spec Quality Validator (gbm-spec-quality skill)

**After writing spec.md**, use the `Skill` tool first (name: `gbm-spec-quality`). If the active agent does not expose `Skill`, fall back to `$SKILLS_DIR/gbm-spec-quality/SKILL.md` or `skills/gbm-spec-quality/SKILL.md`, then run against `spec.md`. **Checker loop** (max 2 iterations):

| Result | Action |
|--------|--------|
| `BLOCK` | Revise spec.md and re-check. Spec quality remains BLOCK after 2 iterations → stop with error. |
| `CONCERNS` | Record advisory items, continue (non-blocking). |
| `PASS` | Proceed. |

**If skill missing** (both `$SKILLS_DIR/gbm-spec-quality/SKILL.md` and `skills/gbm-spec-quality/SKILL.md` are missing): full → BLOCK with error. Install/create either $SKILLS_DIR/gbm-spec-quality/SKILL.md or skills/gbm-spec-quality/SKILL.md. Lite → warn and skip; quickfix → skip silently.

**If BLOCK persists**: Spec quality remains BLOCK after 2 iterations → resolve blocking findings in spec.md and re-run /gbm.specify.
Canonical persisted artifacts: `/gbm.validate` → `$FEATURE_DIR/validation/spec-quality.json` and `.md`.
Write/update the receipt immediately after the final disposition:
- Bash: `$GBM_ROOT/.gobuildme/scripts/bash/write-skill-receipt.sh --feature-dir "$FEATURE_DIR" --command "gbm.specify" --phase "phase1" --skill "gbm-spec-quality" --required true --mode-policy "required" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|missing|failed>" --summary "<PASS|CONCERNS|BLOCK + one-line note>" --artifact "$FEATURE_DIR/spec.md" --json`
- PowerShell: `$GBM_ROOT/.gobuildme/scripts/powershell/write-skill-receipt.ps1 --feature-dir "$FEATURE_DIR" --command "gbm.specify" --phase "phase1" --skill "gbm-spec-quality" --required true --mode-policy "required" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|missing|failed>" --summary "<PASS|CONCERNS|BLOCK + one-line note>" --artifact "$FEATURE_DIR/spec.md" --json`
## Early Artifact Validation (MANDATORY)

**After spec.md is finalized**, run the deterministic structural validator:
```bash
.gobuildme/scripts/bash/validate-early-artifacts.sh --phase specify --feature-dir "$FEATURE_DIR"
# PowerShell: .gobuildme/scripts/powershell/validate-early-artifacts.ps1 -Phase specify -FeatureDir "$FEATURE_DIR"
```
Checks: unresolved placeholders (TBD/TODO/FIXME), required sections (generic + persona-specific), AC testability lint. Honors `plan_quality_gate` config (off/warn/block). Complements `/gbm.validate` (spec-quality skill) with deterministic structural checks.
## Specify Skill Receipt Verification (MANDATORY)

Before verifying receipts, write the specify skill-selection artifact:
- Bash: `$GBM_ROOT/.gobuildme/scripts/bash/write-skill-selection.sh --feature-dir "$FEATURE_DIR" --stage "specify" --mode "full" --json`
- PowerShell: `$GBM_ROOT/.gobuildme/scripts/powershell/write-skill-selection.ps1 --feature-dir "$FEATURE_DIR" --stage "specify" --mode "full" --json`

Before reporting success, verify the specify-phase receipts:
- Bash: `$GBM_ROOT/.gobuildme/scripts/bash/verify-skill-receipts.sh --feature-dir "$FEATURE_DIR" --command "gbm.specify" --required-skill "gbm-pattern-discovery" --required-skill "gbm-spec-quality" --recommended-skill "gbm-assumption-extractor" --recommended-skill "memex" --recommended-skill "gbm-research-codebase" --recommended-skill "gbm-research" --require-artifacts-for-ran --json`
- PowerShell: `$GBM_ROOT/.gobuildme/scripts/powershell/verify-skill-receipts.ps1 --feature-dir "$FEATURE_DIR" --command "gbm.specify" --required-skill "gbm-pattern-discovery" --required-skill "gbm-spec-quality" --recommended-skill "gbm-assumption-extractor" --recommended-skill "memex" --recommended-skill "gbm-research-codebase" --recommended-skill "gbm-research" --require-artifacts-for-ran --json`

If verification fails, do not report success. Fix the missing or invalid disposition(s) first.
<!-- DEEP APPENDIX START -->
8. **Architecture Compliance Validation** (MANDATORY):

   a) **Verify architecture docs exist**:
      - Existing codebase: Confirm `.gobuildme/docs/technical/architecture/system-analysis.md` exists (YOU created it). If missing → STOP, run `/gbm.architecture` first.
      - New/empty project: Skip global architecture validation.
      - Confirm `$FEATURE_DIR/docs/technical/architecture/feature-context.md` exists.

   b) **Validate spec alignment** (all checks below — fix violations before proceeding):

   | Check | What to Validate |
   |-------|-----------------|
   | Constitutional compliance | Requirements respect architectural boundaries from constitution |
   | Architectural boundaries | No forbidden couplings or layering violations |
   | Technology alignment | Choices align with approved frameworks/libraries |
   | Pattern consistency | Leverages existing patterns from architecture analysis |
   | Security compliance | Aligns with existing auth mechanisms |
   | SLO/SLA consistency | NFRs consistent with existing targets |
   | Dependency validation | New deps justified, no conflicts |

   c) **Flag** any requirements needing constitutional amendments or architectural changes.

   e) **Load Grounding Context and Validate Assumptions & Complexity** (HARD GATE for HIGH risk):

   Load grounding context (module-level → workspace root). If missing: existing codebase → STOP "❌ Run `/gbm.architecture` first"; new/empty → WARN and proceed.

   **Assumptions & Unknowns Table Validation** (GATED for HIGH risk):

   1. **Empty Table Check**: WARN if no rows — add at least "None" row.

   2. **HIGH Risk Items (Assumptions & Unknowns)** (HARD GATE - MUST RESOLVE):
      - Parse spec.md for rows with Risk = "High"/"HIGH". If found, resolve from loaded evidence, locked decisions, targeted research, or the `/gbm.assumptions` gate. In autonomous mode, this is **not** an interview and **not** a phase-boundary pause.
      - Do **not** ask a continuation or review-confirmation question for HIGH-risk rows. Ask only when a true human-action blocker remains after evidence lookup and assumptions-gate routing.

      **Resolution options by type**:

      | Option | Assumption | Unknown | Blocking? |
      |--------|-----------|---------|-----------|
      | Validate/Research now | Validate with mitigation action → "Validated" | Research via `gbm-research-codebase`/`gbm-research`/manually → "Researched: [answer]" (persist to `$FEATURE_DIR/research/`) | BLOCKING until done |
      | Accept risk | Document rationale → "Accepted: [rationale]" | N/A | Non-blocking |
      | Defer to /gbm.clarify | → "Deferred" | → "Deferred" | Non-blocking |
      | Redesign | → "Invalidated", output blocked report, STOP | → "Invalidated", output blocked report, STOP | BLOCKING (re-run /gbm.specify) |

      Update spec.md Assumptions & Unknowns table with resolution for each HIGH risk item.

   3. **Medium/Low Risk Items** (SOFT GATE): Medium → WARN, Low → INFO. Allow proceeding.

   4. **Complexity Budget Validation** (SOFT GATE): WARN if 50%+ over comparable baseline (e.g., baseline 4 files/200 LoC → warn at 6+ files/300+ LoC). Allow proceeding with justification.

   **Gate Summary**: 🔴 HARD GATE = HIGH risk items (must resolve through evidence, targeted research, or `/gbm.assumptions`). 🟡 SOFT GATE = Medium/Low risk, complexity over budget (proceed with awareness). Autonomous mode must keep moving when no true human-action blocker remains.
<!-- DEEP APPENDIX END -->

9. **Completion Report** (MANDATORY - Conditional Format):
   - **CRITICAL**: You MUST provide a status report (format depends on blocking state)

   **If HIGH Risk Items Chose BLOCKING Outcomes** (Redesign or Validate/Research pending):
   - Output: `## ⛔ Specification Blocked` with status, blocking items (`[Type] [ID]: [Statement] - Selected: [outcome]`), and next steps (Redesign → re-run /gbm.specify; pending → provide result). Note: Deferred/Accepted items allow proceeding.
   - Do NOT proceed to standard completion report or step 11.

   **If No Blocking** (all HIGH risk resolved, or no HIGH risk exists):
   - Proceed with standard completion report sections below

   **Standard Completion Report** (only when not blocked):

   | Section | Report |
   |---------|--------|
   | a) Architecture Status | Architecture source (YOUR docs for existing codebase / constitutional principles for new). Feature context path. Key findings (style, stack, patterns, security). Confirm YOU created the docs. |
   | b) Specification Status | SPEC_FILE written with real content (not template). All placeholders replaced. Branch name, spec path, readiness. |
   | c) ACs & Test Specs | AC count by category (Happy/Error/Edge/Perf/Security). Each FR has ACs, all GWT format. Test spec count (unit/integration/contract). Each AC has test case(s). Test file list. |
   | d) Architecture Compliance | Constitutional alignment confirmed. Concerns/conflicts highlighted. No boundary violations. |
   | e) Quality Gates | Flag FRs needing more ACs. Flag sections for /gbm.clarify. Flag ACs without test specs. TDD readiness confirmed. Readiness assessment. **CRITICAL**: checklist items start `[ ]`, mark `[x]` only when verified. |

10. Track command complete and trigger auto-upload:
   - Prepare results JSON per schema `docs/technical/telemetry-schemas.md#gbm-specify` (include error details if command failed)
   - **CRITICAL**: Use the EXACT `command_id` value you captured in step 1. Do NOT use a placeholder or fake UUID.
   - Run `.gobuildme/scripts/bash/post-command-hook.sh --command "gbm.specify" --status "success|failure" --command-id "$command_id" --feature-dir "$FEATURE_DIR" --results "$results_json" --quiet` (add `--error "$error_msg"` if failures occurred)
   - This handles both telemetry tracking AND automatic spec upload (if enabled in config.yaml)
   - If `post-command-hook` exits non-zero, the command failed. Do **not** report success.
   - If track-complete fails with "Command ID not found", you used the wrong command_id. Go back and check step 1 output.
<!-- DEEP APPENDIX START -->
## Delta Spec Generation (Spec Semantics)

**Spec semantics is always enabled.** Generate delta specs from the enriched specification:

1. **Resolve paths** from config.yaml (run from repo root):
   ```bash
   CANONICAL_DIR=$(python3 -c "
   import yaml
   try:
       with open('.gobuildme/config.yaml') as f:
           data = yaml.safe_load(f) or {}
       print(data.get('spec_semantics', {}).get('canonical_dir', 'specs/system'))
   except Exception:
       print('specs/system')
   " 2>/dev/null || echo "specs/system")
   DELTA_DIR_NAME=$(python3 -c "
   import yaml
   try:
       with open('.gobuildme/config.yaml') as f:
           data = yaml.safe_load(f) or {}
       print(data.get('spec_semantics', {}).get('delta_dir_name', 'delta-specs'))
   except Exception:
       print('delta-specs')
   " 2>/dev/null || echo "delta-specs")
   ```

2. Read system specs from `.gobuildme/$CANONICAL_DIR/` to understand existing requirements for each capability.

3. For each capability this feature touches, create `$FEATURE_DIR/$DELTA_DIR_NAME/<capability>/spec.md`
   (`$DELTA_DIR_NAME` = `spec_semantics.delta_dir_name` from config.yaml; default: `delta-specs`)
   with ADDED/MODIFIED/REMOVED/RENAMED sections describing **only what changes**, using this exact format:

   ```markdown
   # Delta Spec: <capability>

   ## ADDED Requirements

   ### Requirement: <New Requirement Name>
   The system SHALL <describe the new required behavior>.

   #### Scenario: <Scenario Name>
   - **GIVEN** <precondition>
   - **WHEN** <action>
   - **THEN** <expected outcome>

   ## MODIFIED Requirements

   ### Requirement: <Requirement Name>
   The system SHALL <describe the updated required behavior>.

   #### Scenario: <Scenario Name>
   - **GIVEN** <precondition>
   - **WHEN** <action that changed>
   - **THEN** <new expected outcome (updated behavior)>

   ## REMOVED Requirements

   ### Requirement: <Removed Requirement Name>

   ## RENAMED Requirements

   ### Requirement: <Old Name> → <New Name>
   ```

   **Section rules**:
   - **Capability has a system spec** → use `## MODIFIED Requirements` for changed requirements, `## ADDED Requirements` for new requirements
   - **Capability has no system spec** → use `## ADDED Requirements` for all requirements (new capability)
   - **Capability was removed** → use `## REMOVED Requirements`
   - **Capability was renamed** → use `## RENAMED Requirements`
   - Include only the sections that apply — omit empty sections

   **Format translation guide** (AC → delta spec):
   | GoBuildMe AC | Delta Spec Format |
   |--------------|-------------------|
   | `### AC-001: User can log in` | `### Requirement: User Authentication` |
   | `- GIVEN registered user` | `#### Scenario: Successful login` |
   | `- WHEN submit credentials` | `- **WHEN** user submits valid credentials` |
   | `- THEN receive token` | `- **THEN** system returns authentication token` |

4. Run `gobuildme harness spec-validate <feature> --phase specify` to check delta format.
5. If validation fails: fix errors and re-run. In `block` mode, this is a hard gate.
6. The standalone `$FEATURE_DIR/spec.md` is enriched (or created if missing) as described in the Specification Creation section above. With spec semantics enabled, `artifact_type` advances to `specify` at this point.

<!-- DEEP APPENDIX END -->
## Persona-Aware Continuation
<!-- DEEP APPENDIX START -->

**Detect persona**: `$GBM_ROOT/.gobuildme/config.yaml` → `$WORKSPACE_ROOT/` fallback → `$CURRENT_PERSONA` (null if not set).

**All personas**: Run `/gbm.checklist` first to validate spec completeness/clarity/consistency/coverage.
## Review Contract

Read `.gobuildme/config.yaml` and inspect `harness.execution_mode` before presenting final routing guidance.

**Autonomous mode**:
- Continue directly into the mandatory next `/gbm.*` phase in the same turn when specify passed and no true blocker class or gate failure exists.
- Do **not** treat "review `spec.md`", advisory `CONCERNS`, or newly locked decisions as approval boundaries in this mode.
- Do **not** invoke `AskUserQuestion`, a native question UI, or a chat-style numbered menu for continuation approval. Invalid prompt topics include: `Stop here; I'll run next phases`, `Continue fully autonomous`, `Continue only to /gbm.plan`, protected `main`, large edit batch, context limits, fresh session, blast radius, partial scaffold, or review-before-implementation.
- If spec-quality returns `CONCERNS` but not `BLOCK`, record the advisory items and continue.
- If HIGH-risk assumptions remain but are resolvable by the assumptions gate, continue immediately to `/gbm.assumptions` in this same turn; do **not** ask whether to continue or review first. Only stop if `/gbm.assumptions` reports `BLOCKED` with a true human-action blocker.
- If the next phase command text is not already loaded by the host, load it yourself from the generated command pack or `.gobuildme/templates/commands/<next>.md` and execute it immediately in this same turn.
- Do **not** claim `/gbm.clarify` or `/gbm.plan` "requires its own invocation", is "too large to continue inline", should wait for a "fresh session", or should stop at a "phase boundary" when no true blocker class or gate failure exists.
- Do **not** ask `Want me to continue?`, `continue or review first?`, or equivalent human-mode confirmation when no true blocker class remains.
- If you stopped incorrectly and the user later says `continue`, resume from the canonical next phase; do **not** rerun `/gbm.specify` unless the specify artifacts are actually invalid and must be rebuilt.
- Route to `/gbm.clarify` only when real ambiguities remain unresolved. Otherwise continue directly to `/gbm.plan`.

**Human-in-the-loop mode**:
- Review `spec.md` before proceeding: do ACs match requirements, are edge cases covered, and are test specs testable?
- Running the next command counts as approval + responsibility acceptance; no extra confirmation prompt is required.

**Persona-Specific Review Focus** (all personas → `/gbm.clarify`):

| Persona | Key Review Focus Areas |
|---------|------------------------|
| backend_engineer | API edge cases, auth/authz, SLAs, DB migrations, error handling |
| frontend_engineer | UX states, WCAG compliance, responsive, browser compat, perf budgets |
| fullstack_engineer | E2E edge cases, contracts, state sync, error boundaries, performance |
| qa_engineer | ALL edge cases, test scenarios per AC, boundary conditions, fixtures |
| architect | Architectural ambiguities, NFR thresholds, integration boundaries |
| product_manager | User story scope, success metrics, MVP priority, business rules |
| data_engineer | Schema edge cases, transformation logic, retry/failure, idempotency |
| ml_engineer | Feature engineering, model thresholds, inference latency, versioning |
| sre | SLO thresholds, alerting, disaster recovery, monitoring, capacity |
| security_compliance | Threat model, security controls, compliance gaps, audit logging |
| data_scientist | Metric definitions, statistical methods, sample size, bias control |
| maintainer | Code quality, tech debt, pattern consistency, test coverage, docs |
| null (not set) | Run `/gbm.persona` first to set role and get personalized guidance |

**For extended guidance**: Read `.gobuildme/templates/reference/persona-next-steps.md`

Note: The script reuses the latest request-only folder as a resume target (request.md present, spec.md missing/empty/`artifact_type: spec`). Lite/quickfix excluded. If no resume target, creates new feature branch.
<!-- DEEP APPENDIX END -->
## Optional: Spec Repository Upload

→ `/gbm.upload-spec` - Upload specs to S3 (*requires AWS credentials; use `--dry-run` first*)

Continuation Routing (always print at the end):

**Core workflow:**
- `/gbm.clarify` only if ambiguities still exist after specify.
- `/gbm.assumptions` is the required intermediate route when unresolved HIGH-risk assumptions must be persisted or gate-checked before planning.
- `/gbm.plan` is the default continuation once the spec is materially settled.

**Optional quality gates**: `/gbm.checklist` (requirements validation) | `/gbm.fact-check` (verify citations) | `/gbm.design` (dedicated design doc)

**Autonomous mode**: report the continuation path briefly and continue; do **not** stop for advisory spec-quality findings or freshly locked decisions when `/gbm.plan` is already mandatory.
- Do **not** tell the user that `/gbm.plan` needs its own slash invocation or separate turn. Load it and continue.
- If `/gbm.assumptions` is needed first, load and run that command immediately; if it reports `READY TO PLAN`, load and run `/gbm.plan` immediately in the same turn.

**Human-in-the-loop mode**: remind the operator that running the next command counts as approval + responsibility acceptance.

**Not ready?** Run `/gbm.clarify`, edit `$FEATURE_DIR/spec.md` manually, or re-run `/gbm.specify`
