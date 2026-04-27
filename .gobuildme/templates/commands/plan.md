---
description: Execute the implementation planning workflow using the plan template to generate design artifacts.
scripts:
  sh: scripts/bash/setup-plan.sh --json
  ps: scripts/powershell/setup-plan.ps1 -Json
skills:
  - name: "memex"
    mode_policy: { full: "recommended", lite: "optional", quickfix: "off" }
  - name: "gbm-research-codebase"
    mode_policy: { full: "recommended", lite: "off", quickfix: "off" }
  - name: "gbm-research"
    mode_policy: { full: "recommended", lite: "off", quickfix: "off" }
  - name: "gbm-design-quality"
    mode_policy: { full: "required", lite: "recommended", quickfix: "off" }
  - name: "gbm-plan-review"
    mode_policy: { full: "required", lite: "recommended", quickfix: "off" }
  - name: "gbm-visual-ideation"
    mode_policy: { full: "conditional", lite: "off", quickfix: "off" }
    activation: "request.md or spec.md declares browser-visible UI routes, layouts, screens, dashboards, modals, wizards, or other explicit visual direction work"
  - name: "gbm-api-interface-design"
    mode_policy: { full: "conditional", lite: "conditional", quickfix: "off" }
    activation: "spec references API work (endpoints, contracts, interface definitions)"
  - name: "gbm-deprecation-migration"
    mode_policy: { full: "conditional", lite: "conditional", quickfix: "off" }
    activation: "spec references migration, deprecation, or backward-compatibility work"
artifacts:
  - path: "$FEATURE_DIR/plan.md"
    description: "Implementation plan with technology stack, architecture decisions, and task breakdown approach. Metadata is automatically recorded for audit trail (created timestamp, author, artifact path)."
  - path: "$FEATURE_DIR/research.md"
    description: "Technical research, decisions, constraints, and trade-offs (Phase 0)"
  - path: "$FEATURE_DIR/data-model.md"
    description: "Entity definitions, relationships, and data model design (Phase 1)"
  - path: "$FEATURE_DIR/contracts/"
    description: "API endpoint specifications and contract definitions (Phase 1)"
  - path: "$FEATURE_DIR/quickstart.md"
    description: "Integration scenarios and example usage patterns (Phase 1)"
  - path: "$FEATURE_DIR/scope.json"
    description: "Refined scope definition with allowed_files, allowed_patterns, and scope_precision for enforcement"
  - path: "$FEATURE_DIR/research/codebase/"
    description: "Codebase investigation findings with file:line citations (from Step 0a.1)"
  - path: "$FEATURE_DIR/research/external/"
    description: "External research findings with URL citations (from Step 0a.1)"
  - path: "$FEATURE_DIR/validation/plan-skills.json"
    description: "Machine-readable receipts for plan-phase skill execution decisions"
  - path: "$FEATURE_DIR/validation/plan-skill-selection.json"
    description: "Machine-readable plan-stage skill selection contract (always/conditional/reference decisions with reasons)"
  - path: "$FEATURE_DIR/validation/relevant-context.json"
    description: "Feature-scoped shortlist of relevant policy and governed-memory context, refined only when planning research materially changes relevance"
  - path: ".gobuildme/policies/dev-environment.md"
    description: "Project-level runtime policy finalized when the plan makes tooling or execution conventions concrete"
---

<!-- Workspace overlay: If MODE from preflight context is workspace or monorepo,
     and templates/workspace-partials/plan.md exists, include its content. -->
## Output Style Requirements (MANDATORY)

<!-- OUTPUT STYLE: 3-5 bullets per section, tables over prose, one-sentence intros,
     no restating instructions. Code: max 1 comment per 10 LOC. See _concise-style.md for details. -->

NO implementation code (all modes): no function/class bodies in plan.md.
Allowed: function/class signatures, data shapes ≤5 lines, pseudo-code ≤5 lines for novel algorithms only.

**Diagram rule (Mermaid)**:
- When the planned change materially affects request-visible flows, state transitions, deployment/runtime topology, integration sequencing, or component boundaries, include at least one Mermaid diagram in `plan.md` or explicitly cite the current authoritative architecture diagram file that already covers the unchanged flow.
- Do not describe a new multi-step flow only in prose when a compact Mermaid sequence/flow/state diagram would make the plan materially clearer.
## Non-Code Artifact Safety (MANDATORY)

- When writing `plan.md`, `research.md`, `data-model.md`, contract docs, quickstart notes, or other non-code markdown artifacts, avoid verbatim unsafe call signatures or exploit payload strings.
- Some repos run write-time security hooks on docs as well as code. Describe risks semantically instead, using phrasing like "dynamic code evaluation", "shell-string command execution", "unsanitized HTML rendering", or "unsafe deserialization".
- Do not include literal risky code snippets in these artifacts unless the user explicitly asks for exact tokens.
## Branch Handoff (MANDATORY)

- `/gbm.plan` may run on the current branch, including a protected branch, using the request-time feature slug and feature directory. Do **not** create or switch to a feature branch just to satisfy planning.
- Feature-branch enforcement begins at `/gbm.implement` and later mutating delivery phases.
## Context Load Summary (print at command start)
<!-- DEEP APPENDIX START -->
```json
{
  "command": "/gbm.plan",
  "strategy": "full_load",
  "loaded": {
    "artifacts": [
      "constitution",
      "request.md",
      "spec.md",
      "assumptions.md (if available)",
      "patterns.md (if available)",
      "architecture (if available)",
      "project-context.md (if present)"
    ],
    "skills": ["memex", "gbm-design-quality", "gbm-plan-review"]
  },
  "omitted": ["tasks (not yet created)"]
}
```
<!-- DEEP APPENDIX END -->
## Helper Surfaces

- `setup-plan.sh` / `.ps1` owns plan bootstrap, plan-checker scaffolding, and planning-stage contract setup.
- `relevant-context.sh` / `.ps1` owns `validation/relevant-context.json` when planning research materially changes relevance.
- `sync-dev-environment.sh` / `.ps1` owns plan-time updates to `.gobuildme/policies/dev-environment.md`.
- `write-skill-selection.sh`, `write-skill-receipt.sh`, and `verify-skill-receipts.sh` own planning skill evidence.
- `/gbm.tasks` seeds `verification-matrix.json` `policy_items` early via `gobuildme policies validate --stage code --active --update-matrix --json`; do not defer first policy evidence surfacing to `/gbm.review`.
## AskUserQuestion Elicitation Protocol (plan phase)

**Phase budget**: No normal feature-owned question rounds. The request-stage approval window is already closed. Continue until ALL of the following are true:
- All unclear or contradictory assumptions that affect the design are surfaced and resolved or explicitly blocked
- All high-stakes architectural decisions are already locked or defensibly resolved from evidence
- All key design choices that materially affect the plan structure are locked through prior decisions or planning judgment
<!-- DEEP APPENDIX START -->
**Context-first answer rule (MANDATORY)**:
- First, try to answer using ALL loaded artifacts: `constitution`, architecture docs, grounding context, lessons learned, `decisions.md`, `assumptions.md`, `patterns.md`, references.
- If context fully and unambiguously answers a question: do NOT ask — record as `context_answerable` in decisions.md.
- If context is absent, partial, or contradictory: resolve it via source precedence and targeted research. Do **not** reopen feature-owned questions in `/gbm.plan`.
- In both `human_in_the_loop` and `autonomous`, later phases continue to resolve ambiguity from evidence; execution mode only changes whether the next phase auto-runs.

**Autonomous judgment-call policy (MANDATORY when `execution_mode=autonomous`)**:
- Treat ambiguity and contradictions as reasoning work, not automatic stop conditions.
- Resolve with this precedence order: current user instruction -> locked `decisions.md` records -> repo reality/runtime constraints/tests -> constitution/policies -> governed memory/project context/lessons -> internal references -> external/provider docs -> weak request/spec prose.
- Before escalating, do targeted research against codebase, memory/internal resources, and external/provider docs when the needed fact is not already grounded locally.
- For agent-made or `context_answerable` decisions, record `options_considered`, `evidence`, `confidence`, and `revisit_when` in `decisions.md`.
- Stop only for true blocker classes: conflict with explicit user intent or locked decisions, visible/destructive external actions requiring consent, missing credentials/access/resources, security/privacy/legal/compliance risk with no safe default, or no defensible option remaining after research.

**Escalation quality rules**:
- Resolve Category A/B/C items from evidence first. Do **not** reopen feature-owned design questions here.
- Max 1 blocker summary when a true human-action stop remains. Never re-ask decisions already locked in `decisions.md`.
- Checkpoint type required for a stop: `human-action`.
- If the active agent exposes a native structured question UI, it may use it for the blocker.
- Otherwise, stop in concise plain text and do **not** emulate `A)` / `B)` / `Select all that apply` widget prose in chat.
- Do **not** over-infer implementation mechanisms from high-level constraints. If the spec says "session-scoped in-memory state", that does not authorize inventing cookie/session middleware or storage internals without explicit grounding.

**Mandatory answer schema** (persist to `$FEATURE_DIR/decisions.md` using the canonical record format):
```markdown
## Decision: <short title>
status: resolved|locked|deferred
decision: <selected option>
rationale: <why>
owner: user|agent
phase: plan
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

**Development environment policy sync**: Before concluding `/gbm.plan`, reconcile `.gobuildme/policies/dev-environment.md` with the selected approach. Finalize project-level tooling/runtime/framework choices and replace any remaining placeholders for package manager, service architecture, layering, deployment model, and install/run/test/build/lint commands when the plan now makes them knowable.

**End-state verification planning (MANDATORY)**:
- Populate `## End-State Verification Plan` in `plan.md`.
- Reuse the `EST-*` identifiers from `spec.md -> ## End-State Verification Outcomes` as the suite IDs in that table.
- Declare one suite row for every `EST-*` outcome in `spec.md`; no declared end-state outcome may be omitted from the plan.
- Mark every declared suite `Required = Yes` because every `EST-*` outcome must be proven before merge.
- Declare at least one suite with the exact local command `/gbm.verify` must run later.
- If the feature changes UI/browser behavior, include a required `ui_e2e` suite and prefer Playwright unless the repo already standardizes another browser runner.
- Frontend/browser-facing feature definitions or `scope.json` entries are treated as requiring at least one declared `ui_e2e` suite during `/gbm.verify`.
- Every `ui_e2e`/`browser` suite must declare exact user-facing `Surface Paths` and an `Environment` profile (`clean`, `fixture`, or `custom`).
- For UI/browser features, at least one required `ui_e2e`/`browser` suite must use `Environment = clean`.
- If `request.md` or `spec.md` names explicit route paths like `/admin` or `/blog`, the clean UI/browser suites must cover those exact paths.
- Every `ui_e2e`/`browser` suite command should target explicit browser test files or directories so `/gbm.verify` can audit the exact `browser_evidence.test_targets` used as proof.
- Treat `Environment = clean` as the normal user-like startup path. Do not plan clean suites around inline env overrides, forced feature flags, or stub-only startup commands.
- Add explicit `Visual Assertions` metadata for every `ui_e2e`/`browser` suite using one of `none`, `dom`, `text`, or `screenshot_compare`.
- If request/spec asks for visual regression or screenshot comparison coverage, declare `Visual Assertions = screenshot_compare` on at least one required browser-facing suite instead of relying on prose alone.
- If a route is intentionally gated or should fail in the default environment, declare that as its own negative-path suite instead of quietly testing only the enabled path.
- Do not leave this as generic prose; it must be a concrete suite table that downstream `/gbm.tasks` and `/gbm.verify` can follow.
- Add an explicit AC coverage pass: every `AC-*`, `AC-E*`, `AC-B*`, `AC-P*`, `AC-S*`, and `AC-R*` item in `spec.md` must map to at least one planned proof path in the plan (unit/integration/contract/ui/manual/end-state). If an AC lacks a proof path, stop and fix the spec or plan instead of carrying the gap forward.
- If a UI/browser AC asserts a concrete interaction semantic, the plan must carry a matching UI proof path. If no such UI proof can be planned, the AC is too specific or ungrounded and must be revised before `/gbm.plan` completes.

**Deterministic sync step**: Before concluding the command, run:
- Bash: `$GBM_ROOT/.gobuildme/scripts/bash/sync-dev-environment.sh --feature-dir "$FEATURE_DIR" --source-phase plan --json`
- PowerShell: `$GBM_ROOT/.gobuildme/scripts/powershell/sync-dev-environment.ps1 --feature-dir "$FEATURE_DIR" --source-phase plan --json`
<!-- DEEP APPENDIX END -->

**Design + plan checker loop** (max_iterations=3):
- Mode policy: `design-quality` and `plan-generation-reviewer` — full=required, lite=required, quickfix=off.
- Run `gbm-design-quality` first (analysis-only); if `DESIGN_NEEDS_REVISION`, revise and re-run before `gbm-plan-review`.
<!-- DEEP APPENDIX START -->
- Use the `Skill` tool first for both `gbm-design-quality` and `gbm-plan-review`. If the active agent does not expose `Skill`, fall back to `$SKILLS_DIR/<skill>/SKILL.md` or `skills/<skill>/SKILL.md`.
- `gbm-design-quality` is analysis-only and MUST NOT create, update, or delete files.
- Persist canonical gate artifacts with:
  `gobuildme harness design-quality "$BRANCH" --mode "$MODE" --enforcement <enforce|advisory> --json`
  - Use `--enforcement enforce` for `full` and `lite` modes.
  - Use `--enforcement advisory` for `quickfix`.
- After each design-quality disposition, write/update a plan receipt:
  - Bash: `$GBM_ROOT/.gobuildme/scripts/bash/write-skill-receipt.sh --feature-dir "$FEATURE_DIR" --command "gbm.plan" --phase "phase2" --skill "gbm-design-quality" --required true --mode-policy "required" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|missing|failed>" --summary "<one-line outcome>" --artifact "$FEATURE_DIR/plan.md" --artifact "$FEATURE_DIR/validation/design-quality.json" --json`
  - PowerShell: `$GBM_ROOT/.gobuildme/scripts/powershell/write-skill-receipt.ps1 --feature-dir "$FEATURE_DIR" --command "gbm.plan" --phase "phase2" --skill "gbm-design-quality" --required true --mode-policy "required" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|missing|failed>" --summary "<one-line outcome>" --artifact "$FEATURE_DIR/plan.md" --artifact "$FEATURE_DIR/validation/design-quality.json" --json`
- If harness `design-quality` returns `DESIGN_NEEDS_REVISION`, revise and re-run before invoking `gbm-plan-review`.
- Then run `gbm-plan-review` on the revised draft when mode policy is `required` or `recommended`.
- `gbm-plan-review` is analysis-only and MUST NOT create, update, or delete files.
- If the skill returns issues, revise and re-check (up to 3 total iterations).
- After each plan-review disposition, write/update a plan receipt:
  - Bash: `$GBM_ROOT/.gobuildme/scripts/bash/write-skill-receipt.sh --feature-dir "$FEATURE_DIR" --command "gbm.plan" --phase "phase2" --skill "gbm-plan-review" --required true --mode-policy "required" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|missing|failed>" --summary "<one-line outcome>" --artifact "$FEATURE_DIR/plan.md" --json`
  - PowerShell: `$GBM_ROOT/.gobuildme/scripts/powershell/write-skill-receipt.ps1 --feature-dir "$FEATURE_DIR" --command "gbm.plan" --phase "phase2" --skill "gbm-plan-review" --required true --mode-policy "required" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|missing|failed>" --summary "<one-line outcome>" --artifact "$FEATURE_DIR/plan.md" --json`
<!-- DEEP APPENDIX END -->
- **Convergence**: plan is accepted when checker returns no blocking findings.
- On convergence, persist the canonical plan checker through the harness runtime (replace `<n>` with the actual converged iteration count):
  - Bash: `$GBM_ROOT/.gobuildme/scripts/bash/gbm-harness.sh write-stage-checker plan --feature-dir "$FEATURE_DIR" --command-name "/gbm.plan" --iterations <n> --json`
  - PowerShell: `$GBM_ROOT/.gobuildme/scripts/powershell/gbm-harness.ps1 write-stage-checker plan --feature-dir "$FEATURE_DIR" --command-name "/gbm.plan" --iterations <n> --json`
  - This canonical write produces `$FEATURE_DIR/validation/plan-checker.json` with `status:"passed"`, `remaining_issues:[]`, `evidence.plan_skill_receipts:"validation/plan-skills.json"`, `evidence.research_summary:"research.md"`, and `next_action:"Proceed to /gbm.tasks"`.
<!-- DEEP APPENDIX START -->
- **Failure contract**: if max_iterations reached without convergence, prepare a temporary JSON payload with the remaining issues and persist it through the same canonical writer:
  ```json
  {"status":"failed","iterations":3,"remaining_issues":[{"id":"<check_id>","severity":"ERROR","message":"<text>"}],"evidence":{"plan_skill_receipts":"validation/plan-skills.json","research_summary":"research.md"},"next_action":"Resolve remaining issues then re-run /gbm.plan"}
  ```
  Then call:
  - Bash: `$GBM_ROOT/.gobuildme/scripts/bash/gbm-harness.sh write-stage-checker plan --feature-dir "$FEATURE_DIR" --command-name "/gbm.plan" --payload-file "<temp-json>" --json`
  - PowerShell: `$GBM_ROOT/.gobuildme/scripts/powershell/gbm-harness.ps1 write-stage-checker plan --feature-dir "$FEATURE_DIR" --command-name "/gbm.plan" --payload-file "<temp-json>" --json`
  The canonical writer still owns `$FEATURE_DIR/validation/plan-checker.json`; stop after that failed write. Do not proceed to `/gbm.tasks`.
- If mode is `full` and both `$SKILLS_DIR/gbm-plan-review/SKILL.md` and `skills/gbm-plan-review/SKILL.md` are missing, emit failure JSON and stop:
  ```json
  {"status":"failed","reason":"missing_required_skill","skill":"gbm-plan-review","next_action":"Install/create either $SKILLS_DIR/gbm-plan-review/SKILL.md or skills/gbm-plan-review/SKILL.md before /gbm.tasks"}
  ```
- If mode is `full` and both `$SKILLS_DIR/gbm-design-quality/SKILL.md` and `skills/gbm-design-quality/SKILL.md` are missing, emit failure JSON and stop:
  ```json
  {"status":"failed","reason":"missing_required_skill","skill":"gbm-design-quality","next_action":"Install/create either $SKILLS_DIR/gbm-design-quality/SKILL.md or skills/gbm-design-quality/SKILL.md before /gbm.tasks"}
  ```
<!-- DEEP APPENDIX END -->
---

The user input to you can be provided directly by the agent or as a command argument - you **MUST** consider it before proceeding with the prompt (if not empty).

User input:

$ARGUMENTS

Given the implementation details provided as an argument, do this:

**Slash-command guardrail**: You are already executing `/gbm.plan`. Do **not** call `Skill(gbm.plan)` or any other `/gbm.*` slash command via the `Skill` tool. Use the `Skill` tool only for actual GoBuildMe skills listed in the frontmatter.

**Script Output Variables**: The `{SCRIPT}` output above provides key paths. Parse and use these values:
- `FEATURE_DIR` - Feature directory path (e.g., `.gobuildme/specs/<feature>/` or `.gobuildme/specs/epics/<epic>/<slice>/`)
- `FEATURE_SPEC` - Path to spec.md
- `IMPL_PLAN` - Path to plan.md
- `BRANCH` - Current git branch (feature identifier for harness commands)
- `MODE` - Resolved workflow mode (`full|lite|quickfix`)
- `SKILLS_DIR` - Agent-specific skills directory (e.g., `.claude/skills` for Claude, `.augment/skills` for Auggie)

1. Track command start:
   - Run `.gobuildme/scripts/bash/get-telemetry-context.sh --track-start --command-name "gbm.plan" --feature-dir "$FEATURE_DIR" --parameters "$(.gobuildme/scripts/bash/build-telemetry-parameters.sh "$ARGUMENTS")" --quiet` from repo root.
   - **CRITICAL**: Capture the JSON output and extract the `command_id` field. Store this value - you MUST use it in the final step for track-complete.
   - Example: If output is `{"command_id": "abc-123", ...}`, store `command_id = "abc-123"`
   - Initialize error tracking: `script_errors = []`

2. **Load Persona Configuration** (with Participants Support):

   - Read `$FEATURE_DIR/persona.yaml` for `feature_persona` (driver) and `participants` list. Fallback: `personas.default_persona` from `$GBM_ROOT/.gobuildme/config.yaml` (then workspace).
   - Active personas = [driver] + participants. Merge `required_sections["/plan"]` from each. Include persona partials if they exist.
<!-- DEEP APPENDIX START -->
   **Build active personas list**:
   - Active personas = [driver] + participants
   - Example: If driver=`backend_engineer` and participants=`[security_compliance, sre]`
   - Then active_personas = `[backend_engineer, security_compliance, sre]`
   - If participants empty or missing: active_personas = [driver] only

   **Merge required sections for /plan**:
   - For each persona in active_personas:
     * Read `.gobuildme/personas/<persona_id>.yaml`
     * Extract `required_sections["/plan"]` (may not exist for all personas)
     * Collect all sections into merged list
   - Ensure ALL merged sections are incorporated into plan.md

   **Include persona partials**:
   - For each persona in active_personas:
     * If `templates/personas/partials/<persona_id>/plan.md` exists:
       - Include its content under a `### <Persona Name> Considerations` section
   - If no persona files exist, proceed as generalist

   **Error Handling**:
   - Skip missing participant personas with warning; fallback to default_persona if driver missing; proceed as generalist if no valid personas.

   **Validation**:
   - Validate final plan contains all merged sections.
<!-- DEEP APPENDIX END -->

3. Run `{SCRIPT}` from the repo root and parse JSON for FEATURE_SPEC, IMPL_PLAN, FEATURE_DIR, BRANCH. All future file paths must be absolute.
   - For single quotes in args like "I'm Groot", use escape syntax: e.g 'I'\''m Groot' (or double-quote if possible: "I'm Groot").

3a. **Prerequisite Validation** (MANDATORY):
- **BLOCK** if `FEATURE_SPEC` doesn't exist → "Run /gbm.specify first"
- **WARN** if `## Clarifications` section missing or clearly incomplete:
  - Preferred remediation: run `/gbm.clarify`
  - If the remaining gap is low risk and can be resolved from existing evidence, document the judgment call and continue
  - Do **not** ask the user for a late override from `/gbm.plan`
- **WARN** if spec contains vague adjectives, unresolved choices, or incomplete ACs

3b. **Cross-Repo Readiness Re-Validation** (applies only to epic slices — branch pattern `<epic>--<slice>`):

If the current branch matches `<epic>--<slice>`:
- Locate the slice registry at `.gobuildme/specs/epics/<epic>/slice-registry.yaml`
- If registry is absent: **BLOCK** — `❌ Cross-repo epic registry missing. Run /gbm.request on the epic branch to create it before planning.`
<!-- DEEP APPENDIX START -->
- If registry exists, for each repo listed in the registry's `repos:` list:
  - Verify `.gobuildme/docs/technical/architecture/` is non-empty in that repo
  - If architecture is missing: **BLOCK** — `❌ Architecture missing for cross-repo participant '<repo>'. Run /gbm.architecture in that repo before planning the epic slice.`
- **Rationale**: Plan-phase BLOCK (vs. specify-phase WARN) enforces that all participating repos are fully set up before a plan is locked down — preventing integration surprises mid-implementation.
<!-- DEEP APPENDIX END -->

4. **Load Context via Skills Registry**:
   a. Read `$SKILLS_MANIFEST_PATH` (compact registry, <5KB)
   b. **REQUIRED**: `$CONSTITUTION_PATH`, `$FEATURE_DIR/request.md`, `$FEATURE_DIR/spec.md` (check `artifact_type` and `workflow_mode` frontmatter — BLOCK if minimal/lite/quickfix spec).
   c. **ON-DEMAND**: architecture, entities, persona guidance, external references, project-context, decisions.md, assumptions.md, patterns.md.
   d. **SEARCH**: `gobuildme harness search "<query>" --feature <name> --json`
   e. **RULE**: Load ONLY what the current task needs.
   f. **Context Load Confirmation** (print after loading — MANDATORY): emit confirmed summary with actual resolved paths.
<!-- DEEP APPENDIX START -->
   **b. REQUIRED details** (load only if they exist):
      - `$CONSTITUTION_PATH` — governance rules
      - `$FEATURE_DIR/request.md` — original user request
      - `$FEATURE_DIR/spec.md` — feature specification (REQUIRED). After loading, check YAML frontmatter:
        * **artifact_type check**:
          - If `artifact_type: spec` → minimal prospective spec (not yet enriched). **BLOCK**: `❌ spec.md is still a minimal prospective artifact (artifact_type: spec). Run /gbm.specify to expand it to full specification before planning.`
          - If `artifact_type` missing → legacy spec, proceed normally (backward compatible)
          - If `artifact_type: specify` → enriched, continue to workflow_mode check below
        * **workflow_mode check** (only when `artifact_type: specify`):
          - If `workflow_mode: lite` or `workflow_mode: quickfix` in spec frontmatter → this spec was enriched by a lite/quickfix workflow and lacks full-template sections. **BLOCK**: `❌ spec.md was created in lite/quickfix mode and lacks full specification structure. Run /gbm.specify to expand it to full specification before planning.`
          - If `workflow_mode: full` or `workflow_mode` missing → proceed normally

   **c. ON-DEMAND details** (check registry `.exists` before loading):
      - Architecture → check `gobuildme-architecture` skill, load specific file needed
      - Entities → check `gobuildme-feature-specs` for `data-model.md`
      - Persona guidance → load active persona YAML from `gobuildme-personas`
      - External references → `$FEATURE_DIR/docs/references/` (if exists, non-blocking)
      - Project context → load `.gobuildme/memory/project-context.md` if present (active epics, tech debt, live integration constraints)
      - Decisions → load `$FEATURE_DIR/decisions.md` if present (locked decisions from request/specify; treat as hard constraints)
      - Assumptions → load `$FEATURE_DIR/assumptions.md` if present (surfaced assumptions from /gbm.assumptions)
      - Patterns → load `$FEATURE_DIR/patterns.md` if present (codebase patterns from /gbm.patterns)

      **Architecture** (when needed for this command):
      - Check `gobuildme-architecture` skill exists in registry
      - If exists: load needed files via `gobuildme harness search "architecture" --json`
      - **BLOCKING**: If codebase exists but no architecture files found → Stop and display: "❌ Architecture required. Run `/gbm.architecture` first."

   **f. Context Load Confirmation details**:

   After attempting to load all required and on-demand context, emit a confirmed summary showing actual resolved paths and skipped files:

   ```
   Context Loaded (confirmed):
     constitution   : <resolved path or "not found — skipped">
     request.md     : <resolved path or "not found — skipped">
     spec.md        : <resolved path or "not found — skipped (REQUIRED — run /gbm.specify)">
     architecture   : <resolved path or "not found — skipped">
     patterns.md    : <resolved path or "not found — skipped">
     assumptions.md : <resolved path or "not found — skipped">
     decisions.md   : <resolved path or "not found — skipped">
     project-context: <resolved path or "not found — skipped">
   Strategy: selective_load
   ```

   This is not a static template — print actual resolved absolute paths for found files and `not found — skipped` for absent ones. This confirms what the agent actually loaded, not what it intended to load.
<!-- DEEP APPENDIX END -->
### Step 4a: Design Session (Solution Architect Mode)

Lock key design decisions before writing the plan. Uninformed plans lead to rework.

**0. Brainstorm approaches** (MANDATORY — do before committing to any design):
<!-- DEEP APPENDIX START -->
**Step 0a — Pull in all prior research findings**:
- Load `architecture-index.json` first (if exists); use for targeted section loading below (D8 index-first)
- Load and re-read: `spec.md` (ACs and constraints), `assumptions.md` (surfaced assumptions), `decisions.md` (pre-locked decisions), `patterns.md` (codebase patterns), external references in `docs/references/`, `research/codebase/*.md` (codebase investigations from `/gbm.specify`), `research/external/*.md` (external research from `/gbm.specify`), lessons learned (keyword-matched to feature slug)
- For architecture context: query `architecture-index.json` for sections relevant to the feature (by keywords from spec.md); load ONLY matched D14 shards, not full architecture docs
- For each loaded research artifact: check YAML frontmatter `gate_status`; if FAIL, note caveat
- Explicitly note any research findings from `/gbm.specify` or `/gbm.assumptions` that constrain the design — treat pre-locked decisions as hard constraints

**Step 0a.1 — Targeted Research for Approach Evaluation** (full mode recommended, lite/quickfix off):

Before brainstorming approaches, identify investigation needs from the loaded spec, assumptions, and architecture context:

1. **Codebase investigation needs** -- existing subsystems this feature must integrate with but whose internals aren't clear from architecture docs:
   - Use the `Skill` tool first (name: `gbm-research-codebase`). If the active agent does not expose `Skill`, fall back to `$SKILLS_DIR/gbm-research-codebase/SKILL.md` or `skills/gbm-research-codebase/SKILL.md`
   - Run with each specific question (e.g., "How does the event bus dispatch?")
   - Record findings in `$FEATURE_DIR/research/codebase/` (create dir if needed)
   - If no codebase investigation is needed, write a receipt with `status=not_needed`

2. **External research needs** -- libraries, patterns, or best practices to evaluate before choosing an approach:
   - Use the `Skill` tool first (name: `gbm-research`). If the active agent does not expose `Skill`, fall back to `$SKILLS_DIR/gbm-research/SKILL.md` or `skills/gbm-research/SKILL.md`
   - Run with each specific topic (e.g., "Redis Streams vs Kafka for our throughput")
   - `gbm-research` searches web **and** authenticated providers (Jira, Confluence, Slack, Linear, GitHub, Google Workspace, ClickUp) via `gbm-connectors` — use for both external best practices and internal team decisions/context
   - Record findings in `$FEATURE_DIR/research/external/` (create dir if needed)
   - When citing framework, SDK, or provider docs, record bullet lines with the primary-source URL and explicit version or release context so `ai-documentation-research` has a machine-checkable citation trail.
   - If no external research is needed, write a receipt with `status=not_needed`
   - External research is REQUIRED, not optional, when any of the following are true and the answer is not already grounded in repo artifacts:
     - the user or locked decisions specify a framework, runtime, library, hosting model, auth stack, queue/storage technology, or testing tool
     - the feature requires browser, visual-regression, or cross-browser verification
     - the feature depends on an external provider capability or an internal team decision recorded in Jira/Confluence/Slack/Linear/GitHub/Google Workspace/ClickUp
   - If you skip external research in one of those cases, stop and persist the research or emit a concrete blocker before choosing the approach.

3. **Governed memory context** -- prior project/team memory that should influence approach selection:
   - Use the `Skill` tool first (name: `memex`). If the active agent does not expose `Skill`, fall back to `$SKILLS_DIR/memex/SKILL.md` or `skills/memex/SKILL.md`
   - Run it in lookup / inspection mode before comparing approaches
   - Pull relevant prior `lesson`, `anti_pattern`, `reviewer_focus`, `escalation_precedent`, `convention`, and `invariant` entries for the current `project` / `project_path`
   - Read `.gobuildme/config.yaml` first and constrain lookup to `project.context.retrieval_scope.memory_namespaces`; do **not** widen scope beyond the namespaces resolved during local bootstrap
   - If bootstrap resolved a personal/solo project, keep memory scope project-local; do **not** infer org/tribe/squad ownership from memory results
   - Ignore unrelated memory entries outside the active retrieval scope or feature topic. Persist only relevant conclusions into `research.md` or research artifacts
   - In large enterprise contexts, distill memory/policy output to a very short relevant subset for this feature. Do **not** dump large rule corpora into `research.md`, `plan.md`, or the constitution
   - Treat the result as advisory context for approach evaluation, not as a replacement for repo artifacts or current user intent
   - If the skill is missing or the memory service is unavailable/unconfigured: warn and continue with local GoBuildMe artifacts only
   - `memex` is analysis-only in this command: it MUST NOT create, update, or delete repo files, and it MUST NOT mutate governed memory unless the user explicitly asks
   - Do **not** rewrite `.gobuildme/manifest.json`, `.gobuildme/policies/policies-manifest.yaml`, `.gobuildme/policies/layers/{org,tribe,squad}.md`, or `.gobuildme/memory/project-context.md` in this phase

4. If no investigation needs identified: skip to Step 0b

**Mode enforcement**: full=recommended, lite=off (lite uses architecture context + agent judgment), quickfix=off
**If skills not found**: warn and rely on architecture context + agent judgment
**Skills are analysis-only**: MUST NOT create/update/delete files. This command owns persistence to `$FEATURE_DIR/research/`.
**Gate status propagation**: Prepend YAML frontmatter with `gate_status` from each skill's `## Validation Summary` when persisting.
**Receipt rule**: write/update receipts for `memex`, `gbm-research-codebase`, and `gbm-research` immediately after the disposition using the shared `write-skill-receipt` wrappers. Valid statuses here are `ran|not_needed|service_unavailable|missing|failed`.
- Whenever one of these skills uses `status=ran`, include at least one `--artifact` pointing at the persisted evidence file(s) or summary that the skill informed.
- Use `--artifact "$FEATURE_DIR/research/codebase/<question>.md"` for `gbm-research-codebase`, `--artifact "$FEATURE_DIR/research/external/<topic>.md"` for `gbm-research`, and `--artifact "$FEATURE_DIR/research.md"` for `memex` when its advisory context materially changed approach selection.
- Do **not** write that an API, library, provider capability, or team decision was "verified via docs", "confirmed by research", or "team-standard" unless a persisted research or governed-memory artifact actually supports the claim.
- If the feature still has meaningful UI-direction ambiguity after research, load `gbm-visual-ideation` via the `Skill` tool (name: `gbm-visual-ideation`) or from `$SKILLS_DIR/gbm-visual-ideation/SKILL.md` / `skills/gbm-visual-ideation/SKILL.md` before locking the chosen approach.
- Use `gbm-visual-ideation` to compare 2-3 materially different UI directions, choose one, and carry that choice into `research.md`, `plan.md`, and `decisions.md` when it becomes a real implementation constraint.
- If the host agent offers a browser/image companion and seeing the options would materially help, offer it once and require explicit user consent before using it. If the user declines or the host lacks that capability, continue text-only. This is non-blocking.

**Step 0b — Generate 2-3 distinct approaches**:
For each approach, state:
- Name (e.g., "Extend existing auth middleware", "New standalone service", "Adapter pattern over existing SDK")
- 2 pros and 2 cons relative to loaded codebase context and constraints
- Which lessons learned or grounding patterns support or warn against it
- Whether it conflicts with any pre-locked decision in `decisions.md`

**Step 0c — Surface blockers without reopening feature questions**:
Do **not** use `/gbm.plan` to ask the user which design path to take. If two or more approaches remain equally viable after targeted research, or a pre-locked decision eliminates all reasonable approaches, stop only when a true blocker class remains and emit the blocker plus the canonical remediation path. Otherwise choose the lowest-regret approach from the loaded evidence.

**Step 0d — Record**:
Write the evaluated approaches to `$FEATURE_DIR/research.md`. This file is the plan-phase approach evaluation summary; it may reference persisted targeted research, but it must not pretend that local design reasoning is external/internal research.

**Step 0e — Materialize active principles before final alignment**:
- Run `gobuildme policies validate --stage plan --active --json` after the draft plan exists.
- This must write/update `$FEATURE_DIR/validation/active-principles.json`.
- Treat `validation/active-principles.json` as the authoritative merged principle set for the current constitution sha.
- If the artifact is missing, unreadable, or its recorded constitution sha does not match the current merged constitution, rerun the command before finalizing `## Constitution Alignment`.

**Step 0f — Refine relevant-context only when planning research materially changed relevance**:
- Load `$FEATURE_DIR/validation/relevant-context.json` if it exists.
- Treat it as the current feature-scoped shortlist, not as a replacement for the constitution or architecture docs.
- If targeted research, clarified scope, or newly loaded governed memory materially changes which items are relevant, rewrite the artifact with the shared helper:
  - Bash: `"$GBM_ROOT/.gobuildme/scripts/bash/relevant-context.sh" write --feature-dir "$FEATURE_DIR" --generated-by "/gbm.plan" --manifest-path "$GBM_ROOT/.gobuildme/manifest.json" --constitution-path "$CONSTITUTION_PATH" --input-file "<temp-json>" --json`
  - PowerShell: `& "$GBM_ROOT/.gobuildme/scripts/powershell/relevant-context.ps1" write --feature-dir "$FEATURE_DIR" --generated-by "/gbm.plan" --manifest-path "$GBM_ROOT/.gobuildme/manifest.json" --constitution-path "$CONSTITUTION_PATH" --input-file "<temp-json>" --json`
- If you rewrite the artifact, rerun the helper so it refreshes the managed `spec.md -> ## Relevant Context` block. Do not hand-edit the managed bullets.
- If no material change occurred, preserve the existing artifact and do not churn it.

Required structure:
- `## Evidence Sources`
- `## Approaches Considered`
- `## Selected Approach`
- `## Follow-ups`

Evidence-source rules:
- If no targeted `gbm-research-codebase` or `gbm-research` artifacts were needed, include this exact sentence under `## Evidence Sources`:
  `No targeted codebase or external research was required; this document records local design reasoning based on request.md, spec.md, decisions.md, constitution, and loaded context.`
- If `memex` was unavailable or unconfigured, say so explicitly rather than implying internal precedent was consulted.
- Do **not** label a choice as "best practice", "team standard", or "researched recommendation" unless a persisted research or governed-memory artifact actually supports that claim.
- If you introduce a concrete mechanism (for example, session cookies, middleware choice, storage internals, queue technology, or auth plumbing) that is not directly grounded in request/spec/decisions/architecture, either:
  - run targeted research and persist the evidence, or
  - keep the choice clearly labeled as local design reasoning inside `research.md`.
<!-- DEEP APPENDIX END -->

**Conditional Skill Activation** (check spec.md before proceeding):

- **`gbm-api-interface-design`** (conditional: API work): If `spec.md` references API endpoints, contracts, interface definitions, or service boundaries, load the skill via the `Skill` tool (name: `gbm-api-interface-design`) or from `$SKILLS_DIR/gbm-api-interface-design/SKILL.md` / `skills/gbm-api-interface-design/SKILL.md`. Use it to inform contract-first planning — API shape, versioning, error contracts, and backward compatibility. If not applicable, record `status=not_needed`.
  - Receipt: `write-skill-receipt.sh --feature-dir "$FEATURE_DIR" --command "gbm.plan" --phase "phase1" --skill "gbm-api-interface-design" --required false --mode-policy "conditional" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|not_needed|missing|failed>" --summary "<one-line outcome>" --artifact "$FEATURE_DIR/plan.md" --json`

- **`gbm-deprecation-migration`** (conditional: migration work): If `spec.md` references deprecation, migration, backward-compatibility transitions, or version upgrades, load the skill via the `Skill` tool (name: `gbm-deprecation-migration`) or from `$SKILLS_DIR/gbm-deprecation-migration/SKILL.md` / `skills/gbm-deprecation-migration/SKILL.md`. Use it to plan migration steps, deprecation notices, and rollback safety. If not applicable, record `status=not_needed`.
  - Receipt: `write-skill-receipt.sh --feature-dir "$FEATURE_DIR" --command "gbm.plan" --phase "phase1" --skill "gbm-deprecation-migration" --required false --mode-policy "conditional" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|not_needed|missing|failed>" --summary "<one-line outcome>" --artifact "$FEATURE_DIR/plan.md" --json`

**Codex-Driven Planning Flow** (conditional: when `codex_review.codex_driven_planning: true` in config.yaml):

Read `codex_review.codex_driven_planning` from `.gobuildme/config.yaml`. This is only meaningful when `codex_review.cross_model_review` is not `off`. If `codex_review.cross_model_review` is `off`, `codex_driven_planning` is always `false` regardless of stored value.

When `codex_driven_planning: true`:
```
Step A: Claude drafts a rapid plan
Step B: Codex challenges that early draft via adversarial review; findings saved to validation/codex-plan-challenge.json
Step C: Claude integrates the challenge using full GoBuildMe context
Step D: The normal planning-stage Codex review still runs on the integrated plan
```

- Codex remains a challenger, not the authoritative plan writer. Claude owns the final `plan.md`.
- If Codex is unavailable at runtime during Step A:
  - `required` cross-model mode: BLOCK (consistent with Codex review boundary rules)
  - `advisory` cross-model mode: skip Step A, proceed to standard Claude-driven planning

When `codex_driven_planning: false` (default): proceed with normal planning flow.

**1. Classify the feature** from the spec to identify what's open:
- **Data-centric** (new entities/schema) → entity design, ORM choice, migration strategy
- **API/service** (new endpoints) → HTTP patterns, request/response shape, auth, versioning
- **Integration** (external services) → client patterns, retry/fallback, error mapping, auth flow
- **UI/workflow** (user-facing) → component structure, state management, loading/error/empty states
- **Background/infra** → scheduling, idempotency, failure handling, observability model

A feature may span multiple types. Identify the **3-5 most impactful open decisions** for this specific feature — not a generic checklist.

**2. Present gray areas internally**:
List the 3-5 feature-specific open decisions in `research.md` and `plan.md`, then resolve them from evidence and locked decisions. Do **not** ask the user which ones to lock during `/gbm.plan`.

**3. For each area** — evaluate 2-3 concrete options with trade-offs and record the chosen path in `decisions.md` or `research.md`.

Quality bar:
- ❌ Skip: Spec or architecture docs make one answer obvious
- ✅ Ask: 2+ valid paths with meaningfully different implementation consequences

**4. Write `## Key Judgment Calls` section in plan.md**:
- Summarize the 3-7 non-obvious calls that materially shape the plan.
- Each bullet must name the call, the chosen direction, and what kind of pushback or new evidence would reopen it.
- Place this section at the very end of `plan.md` as the final reviewer-facing section so someone can scroll straight to it.
- Reflect:
  - **Locked** calls the user explicitly chose
  - **Agent judgment** calls the user left to planning judgment
  - **Deferred** calls only when the omission materially shapes current scope
- This section is a reviewer-facing summary, not the canonical record. `decisions.md` remains the source of truth for formally locked decisions.
- Omit trivial mechanical choices; include only calls a reasonable reviewer might challenge.

**SCOPE GUARDRAIL**: Design discussions clarify HOW to implement what's already in the spec. If user suggests new capabilities → "That's its own feature — I'll note it as a follow-on."

5. **Plan Generation with Metadata Frontmatter** (MANDATORY):
<!-- DEEP APPENDIX START -->
   - When creating plan.md, ADD this YAML frontmatter structure at the top:
   - **System-derived metadata**: Capture these values before writing the artifact and reuse them exactly:
     - Bash: `PLAN_CREATED_AT="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"` and `PLAN_CREATED_BY="$(git config user.name 2>/dev/null || echo "unknown")"`
     - PowerShell: `$PLAN_CREATED_AT = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")` and `$PLAN_CREATED_BY = (git config user.name 2>$null); if (-not $PLAN_CREATED_BY) { $PLAN_CREATED_BY = "unknown" }`
     - Do **not** invent, guess, or "pretty print" these metadata values inside Markdown.

   ```markdown
   ---
   description: "[One-line summary of technical approach/implementation plan]"
   metadata:
     feature_name: "[BRANCH_NAME from specification, without special chars]"
     artifact_type: plan
     created_timestamp: "<PLAN_CREATED_AT>"
     created_by_git_user: "<PLAN_CREATED_BY>"
     input_summary:
       - "[Key architectural decision 1]"
       - "[Key technical approach 1]"
       - "[Technology choice 1]"
       - "[Continue with 5-10 total key decisions/approaches]"
   ---

	   # [Feature Name] Technical Plan

	   [Rest of plan content...]
	   ```

   **PR Slice Sections (MANDATORY — PR-Friendly Incremental Delivery)**:
   - Ensure `plan.md` includes an explicit slice-scoped section near the top:
     * `## Epic & PR Slice Context (Incremental Delivery)`
     * Include: Epic Link/Name (optional), PR Slice (`standalone` or `N/M`), and “This PR Delivers”
   - Add: `## Deferred to Future PRs (Out of Scope)`:
     * List PR-2/PR-3 scope (high level) and dependencies
     * **Rule**: Do NOT plan implementation details for deferred work in this slice’s plan/tasks
   - If the spec/request indicates multiple PR slices, this plan MUST describe PR-1 only (slice-scoped).

   **Metadata Field Details:**
   - `feature_name`: Extract from BRANCH_NAME (must match request.md and specify.md)
   - `created_timestamp`: Reuse `PLAN_CREATED_AT` exactly as captured above
   - `created_by_git_user`: Reuse `PLAN_CREATED_BY` exactly as captured above
   - `input_summary`: **CRITICAL - Extract 5-10 key points ONLY from the USER INPUT (not from plan content):**
     * Extract ONLY what the user explicitly asked for in their plan request
     * Example: If user specified "vanilla JavaScript only" → extract "Vanilla JavaScript frontend (no frameworks)"
     * **IF user provided NO input to plan**: Set `input_summary: []` (empty array) or reference spec.md input_summary
<!-- DEEP APPENDIX END -->

6. **Load Grounding Context & Find Closest Implementations** (MANDATORY):
<!-- DEEP APPENDIX START -->

   a) Load grounding context using get_grounding_context_path() helper:
      ```bash
      source .gobuildme/scripts/bash/common.sh
      GROUNDING_CONTEXT=$(get_grounding_context_path || true)
      if [[ -z "$GROUNDING_CONTEXT" ]]; then
        .gobuildme/scripts/bash/is-existing-codebase.sh \
          && { echo "❌ Grounding context required. Run /gbm.architecture first."; exit 1; }
        echo "⚠️  WARNING: No grounding context — baselines unavailable for complexity validation"
      fi
      ```

   b) **Load Lessons Learned (non-blocking)**:
      ```bash
      source .gobuildme/scripts/bash/common.sh
      LESSONS_LEARNED=$(get_lessons_learned_path || true)
      ```
      If lessons found, extract keywords from feature slug (lowercase, non-alphanumeric split, drop <3-char stop-words), match against lesson 'Feature'/'What Happened' fields. Surface max 3 (highest overlap). Apply to: complexity estimate, alternatives, risks.

   c) Identify closest existing implementations:
      - Search codebase for features similar to current requirement
      - Extract file references, complexity metrics from grounding context
      - Document reusable patterns

   c) Create "Closest Existing Implementations" section in plan.md:
      | Feature Name | Files | Similarity | Reusable Patterns |
      |--------------|-------|------------|-------------------|
      | [Name] | [file:line] | 80% | [List patterns] |

      **If 70%+ similarity found: BLOCK** — before proceeding, document in the alternatives table (step d below) one of:
      - **Extending existing**: explain which files/patterns you will extend and why this is the right approach
      - **New implementation justified**: provide explicit rationale for why duplication is preferable (e.g., different lifecycle, intentional isolation, incompatible interface)
      A new implementation alongside 70%+ similar code with no documented rationale is not acceptable.

   d) Document alternatives considered:
      | Decision Point | Options Considered | Chosen Approach | Rationale |
      |----------------|-------------------|-----------------|-----------|
      | [Question] | 1. [Option A]<br>2. [Option B]<br>3. [Option C] | [Chosen] | [Why chosen over others] |

   e) Validate complexity estimate:
      - Compare planned implementation against spec.md complexity budget
      - **Planned Complexity**: Files to change, Estimated LoC, Complexity assessment
      - **Budget Comparison**: Budget from spec.md, Actual from plan, Variance percentage
      - **If >50% over budget**: WARN and require justification or scope reduction
<!-- DEEP APPENDIX END -->

7. Generate or load the Codebase Profile before Phase 0:
   - If the repo is an existing codebase, or a previously greenfield repo now has real source files or dependency manifests, run `scripts/bash/analyze-architecture.sh` from repo root.
   - If the repo is still greenfield with no source/manifests, record `Architecture baseline deferred until first real code/manifests exist` in the plan instead of generating empty architecture artifacts.
   - When architecture runs, record the `$GBM_ROOT/.gobuildme/docs/technical/architecture/data-collection.md` file path and reference it in the plan's Architecture Alignment Check.

8. Validate architecture boundaries prior to design commitments:
   - Run `scripts/bash/validate-architecture.sh`.
   - If validation fails, either (a) revise the approach to comply, or (b) document justification + mitigation in "Complexity Tracking" and stop if risks are unacceptable.

9. DevSpace context (optional, non-destructive):
   - If the target project contains `devspace.yaml|yml` and the DevSpace CLI is installed, run `.gobuildme/scripts/bash/devspace-sanity.sh --json`.
<!-- DEEP APPENDIX START -->
   - If you are executing from a CLI/templates repo (not the target project root), provide the target path via `--repo <path>` or `GOBUILDME_TARGET_REPO=/abs/path`.
   - If `has_cli=true` and `has_config=true`, also run `devspace print config` and list:
     * available profiles
     * services/components and exposed ports
     * sync paths of interest
   - Record any detected runtime details in the plan's Research/Quickstart sections for awareness. Do not modify `devspace.yaml`.
<!-- DEEP APPENDIX END -->

> ⚠️ No code bodies in plan. Write a signature or pseudo-code sketch instead.

10. Execute the implementation plan template:
   - Load `templates/plan-template.md` (already copied to IMPL_PLAN path)
   - Set Input path to FEATURE_SPEC
   - Run the Execution Flow (main) function steps 1-9
   - The template is self-contained and executable
   - Follow error handling and gate checks as specified, including the Architecture Alignment Check
   - Fill `## Secure by Design` with explicit `Trust Boundaries`, `Threats`, and `Mitigations` entries; keyword-only prose is not enough for the design-quality gate
   - Let the template guide artifact generation in $FEATURE_DIR:
     * Phase 0 generates research.md
     * Phase 1 generates data-model.md, contracts/, quickstart.md
     * Phase 2 DESCRIBES the task generation approach; tasks.md is created by `/gbm.tasks`
   - Incorporate user-provided details from arguments into Technical Context: {ARGS}
   - Update Progress Tracking as you complete each phase
   - **CRITICAL**: All checklist items in plan.md start as `[ ]` - mark as `[x]` ONLY when actually completed

9a. **Scope Refinement** (MANDATORY for epic slices, recommended for all features):

   Refine scope to file-level (`allowed_files`/`allowed_patterns`) in `$FEATURE_DIR/scope.json` using `json-update.sh`. For epic slices, check cross-slice overlap and update slice-registry metadata from the finished plan.

   - Extract candidate files/patterns from the generated `plan.md` and normalize them to the correct path basis:
     - `local`: repo-relative
     - `cross_module`: module-relative
     - `cross_repo`: workspace-relative
   - Determine epic context from `$FEATURE_DIR/request.md` frontmatter (`epic_slug`, `slice_name`). For epic slices, locate the registry in repo root first, then workspace root.
   - Create/update `$FEATURE_DIR/scope.json` with one batched `json-update.sh` transaction. For optional fields with no value, use bare JSON `null` via `--set "field=null"`. Never write the string `"null"` and never leave placeholder text like `"<slice_name or null>"` in the saved JSON.
   - `json-update.sh` deduplicates repeated `--append` entries. Do not hand-edit duplicates back into the file.
   - Prefer one consolidated `json-update.sh` invocation per `scope.json` update transaction. Do not call it once per path/pattern unless you are intentionally doing a follow-up refinement.

   ```bash
   SCOPE_JSON="$FEATURE_DIR/scope.json"
   .gobuildme/scripts/bash/json-update.sh "$SCOPE_JSON" --init \
     --set "feature=<branch_name or epic--slice>" \
     --set "scope_source=plan" \
     --set "scope_precision=refined" \
     --set "slice_name=null" \
     --set "epic_slug=null" \
     --set "registry_mode=<local|cross_module|cross_repo>" \
     --append "allowed_files=src/auth/handler.py" \
     --append "allowed_patterns=src/auth/**/*.py" \
     --append "excludes=**/*.lock" \
     --append "excludes=**/.env" \
     --append "excludes=**/.env.local" \
     --append "excludes=**/.env.*.local" \
     --append "excludes=**/secrets/**"
   ```

   ```json
   {
     "scope_source": "plan",
     "scope_precision": "refined",
     "slice_name": null,
     "epic_slug": null,
     "allowed_files": ["src/auth/handler.py"],
     "allowed_patterns": ["src/auth/**/*.py"],
     "excludes": ["**/*.lock", "**/.env", "**/.env.local", "**/.env.*.local", "**/secrets/**"]
   }
   ```

   - Always include standard exclusions `**/*.lock`, `**/.env`, `**/.env.local`, `**/.env.*.local`, and `**/secrets/**`; do not exclude `.env.example`, which is the canonical safe template file.
   - Print a scope summary with source, precision, file count, pattern count, exclude count, and scope.json path.
   - For epic slices, compare this refined scope against other refined slice scopes in the same registry and warn on exact file or obvious pattern overlap.
   - For epic slices, parse `## Constitution Alignment` in `plan.md`, extract the bold principle IDs, filter out `N/A ...`, and write the resulting list to the current slice's `constitution_refs` entry in the registry.

11. Verify execution completed:
   - Check Progress Tracking shows all phases complete
   - Ensure all required artifacts were generated
   - Confirm no ERROR states in execution
   - Verify scope.json was created with `scope_precision: refined`

11a. Verify plan skill receipts before success:
- First write the plan skill-selection artifact:
  - Bash: `$GBM_ROOT/.gobuildme/scripts/bash/write-skill-selection.sh --feature-dir "$FEATURE_DIR" --stage "plan" --mode "full" --json`
  - PowerShell: `$GBM_ROOT/.gobuildme/scripts/powershell/write-skill-selection.ps1 --feature-dir "$FEATURE_DIR" --stage "plan" --mode "full" --json`
- Bash: `$GBM_ROOT/.gobuildme/scripts/bash/verify-skill-receipts.sh --feature-dir "$FEATURE_DIR" --command "gbm.plan" --required-skill "gbm-design-quality" --required-skill "gbm-plan-review" --recommended-skill "memex" --recommended-skill "gbm-research-codebase" --recommended-skill "gbm-research" --require-artifacts-for-ran --json`
- PowerShell: `$GBM_ROOT/.gobuildme/scripts/powershell/verify-skill-receipts.ps1 --feature-dir "$FEATURE_DIR" --command "gbm.plan" --required-skill "gbm-design-quality" --required-skill "gbm-plan-review" --recommended-skill "memex" --recommended-skill "gbm-research-codebase" --recommended-skill "gbm-research" --require-artifacts-for-ran --json`
- Verify skill-selection after receipts (`$GBM_ROOT/.gobuildme/scripts/skill-selection.py verify --feature-dir "$FEATURE_DIR" --stage "plan" --mode "full" --json` on Bash; `python $GBM_ROOT/.gobuildme/scripts/skill-selection.py verify --feature-dir "$FEATURE_DIR" --stage "plan" --mode "full" --json` on PowerShell); if a selected conditional skill lacks a receipt, write the missing `ran`, `failed`, or explicit `not_needed` receipt before `plan-checker.json`.
   - If verification fails, do not report success. Fix the missing or invalid disposition(s) first.

12. Report results with branch name, file paths, and generated artifacts.

- **CRITICAL**: Use the EXACT `command_id` value you captured in step 1. Do NOT use a placeholder or fake UUID.
13. Track command complete and trigger auto-upload:
   - Prepare results JSON per schema `docs/technical/telemetry-schemas.md#gbm-plan` (include error details if command failed)
   - Run `.gobuildme/scripts/bash/post-command-hook.sh --command "gbm.plan" --status "success|failure" --command-id "$command_id" --feature-dir "$FEATURE_DIR" --results "$results_json" --quiet` (add `--error "$error_msg"` if failures occurred)
   - This handles both telemetry tracking AND automatic spec upload (if enabled in config.yaml)
   - If `post-command-hook` exits non-zero, the command failed. Do **not** report success.
   - If track-complete fails with "Command ID not found", you used the wrong command_id. Go back and check step 1 output.
## Early Artifact Validation (MANDATORY)

**After plan.md is finalized**, run Bash `.gobuildme/scripts/bash/validate-early-artifacts.sh --phase plan --feature-dir "$FEATURE_DIR"` or PowerShell `.gobuildme/scripts/powershell/validate-early-artifacts.ps1 -Phase plan -FeatureDir "$FEATURE_DIR"`.
Honor `plan_quality_gate` (`off|warn|block`). This validator checks unresolved placeholders, oversized fenced blocks, and clarification staleness.
## Persona-Aware Continuation

Read repo-level `.gobuildme/config.yaml` first, then workspace fallback. Recommend `/gbm.checklist` before the next mutating phase.
- Engineering personas: `/gbm.tasks` then `/gbm.analyze`
- `qa_engineer`: `/gbm.qa.tasks` then `/gbm.qa.generate-fixtures`
- `product_manager`: `/gbm.pm.handoff`
- no persona set: `/gbm.persona` then `/gbm.tasks`
- For persona-specific focus areas, read `.gobuildme/templates/reference/persona-next-steps.md`.

Use absolute paths with the repository root for all file operations to avoid path issues.

**Spec Semantics**: check system-spec coverage before planning with `gobuildme harness spec-status` and `gobuildme harness spec-validate <feature>`.

**Mode-aware routing**:

```
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Next Action:
  Full mode:  /gbm.tasks (decompose plan into tasks)
  Lite mode:  /gbm.lite.implement (tasks are inline in plan for lite)
  Unsure?     /gbm.discover — emits next_best_action based on artifact state
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
```
## Optional: Spec Repository Upload
→ `/gbm.upload-spec` - Upload specs to S3 for cross-project analysis and centralized storage

Continuation Routing (always print at the end):

Read `.gobuildme/config.yaml` and inspect `harness.execution_mode` before presenting final routing guidance.

**Autonomous mode**:
- Continue directly into the mandatory next `/gbm.*` phase in the same turn when plan passed and no true blocker class or gate failure exists.
- Post-command-hook, checker, validator, schema, receipt-selection, `scope.json`, and `plan-checker.json` errors are not optional ceremony. In autonomous mode, repair the producing plan artifact(s), rerun the failing validator/hook, and do not proceed to implementation or print a final delivery summary until `/gbm.plan` passes.
- Do **not** say you "chose to stop chasing" schema checks, validator findings, or post-hook errors in favor of delivering code. A failed plan gate is a phase failure, not a discretionary quality note.
- Do **not** treat a reminder to review `plan.md` as an approval boundary in this mode.
- If the next phase command text is not already loaded by the host, load it yourself from the generated command pack or `.gobuildme/templates/commands/<next>.md` and execute it immediately in this same turn.
- Do **not** claim `/gbm.tasks` "requires its own invocation", is "too large to continue inline", should wait for a "fresh session", or should stop at a "phase boundary" when no true blocker class or gate failure exists.
- If you stopped incorrectly and the user later says `continue`, resume from the canonical next phase; do **not** rerun `/gbm.plan` unless the plan artifacts are actually invalid and must be rebuilt.
- Honor the persona/mode routing above. In the standard full engineering flow this is `/gbm.tasks`.

**Human-in-the-loop mode**:
- Review the generated plan for alignment, completeness, and correctness before running the next command.
- Running the next command counts as approval + responsibility acceptance; no extra confirmation prompt is required.

**Not ready?**
- Run `/gbm.clarify` to resolve specification ambiguities first
- Manually edit `$FEATURE_DIR/plan.md` to adjust technical decisions
- Re-run `/gbm.plan` with refined approach or different technology choices
