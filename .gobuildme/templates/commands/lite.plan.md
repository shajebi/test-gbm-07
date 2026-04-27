---
description: "Create compact implementation plan and tasks for lite workflow."
scripts:
  sh: .gobuildme/scripts/bash/get-feature-mode.sh
  ps: .gobuildme/scripts/powershell/get-feature-mode.ps1
skills:
  - name: "memex"
    mode_policy: { full: "recommended", lite: "required", quickfix: "off" }
  - name: "gbm-connectors"
    mode_policy: { full: "optional", lite: "optional", quickfix: "off" }
  - name: "gbm-design-quality"
    mode_policy: { full: "required", lite: "required", quickfix: "off" }
  - name: "gbm-plan-review"
    mode_policy: { full: "required", lite: "required", quickfix: "off" }
  - name: "gbm-spec-quality"
    mode_policy: { full: "required", lite: "required", quickfix: "off" }
  - name: "gbm-api-interface-design"
    mode_policy: { full: "conditional", lite: "conditional", quickfix: "off" }
    activation: "spec references API work (endpoints, contracts, interface definitions)"
  - name: "gbm-deprecation-migration"
    mode_policy: { full: "conditional", lite: "conditional", quickfix: "off" }
    activation: "spec references migration, deprecation, or backward-compatibility work"
artifacts:
  - path: "$FEATURE_DIR/plan.md"
    description: "Compact implementation plan"
  - path: "$FEATURE_DIR/tasks.md"
    description: "Task checklist (≤5 tasks)"
  - path: "$FEATURE_DIR/spec.md"
    description: "Compact delta spec for spec semantics archiving"
  - path: "$FEATURE_DIR/scope.json"
    description: "Compact but canonical scope contract for lite delivery"
  - path: "$FEATURE_DIR/verification/verification-matrix.json"
    description: "Compact proof/policy matrix for lite delivery"
  - path: "$FEATURE_DIR/verification/verification-matrix.lock.json"
    description: "Tamper-evident AC lock for lite verification matrix"
  - path: "$FEATURE_DIR/validation/lite-plan-skills.json"
    description: "Machine-readable receipts for lite-plan skill execution decisions"
  - path: "$FEATURE_DIR/validation/lite-plan-skill-selection.json"
    description: "Machine-readable lite-plan skill selection contract (always/conditional/reference decisions with reasons)"
  - path: "$FEATURE_DIR/validation/relevant-context.json"
    description: "Compact feature-scoped shortlist of relevant policy and governed-memory context for strict-lite planning"
---

## Output Style Requirements (MANDATORY)

- plan.md: Summary, Files, [Design Decisions], Approach, Notes sections only
- tasks.md: ≤5 tasks, single flat list, no phases
- No prose — bullets only
- One-line descriptions per file/task

## Non-Code Artifact Safety (MANDATORY)

- When writing lite `plan.md`, `tasks.md`, compact `spec.md`, reference notes, or other non-code markdown artifacts, avoid verbatim unsafe call signatures or exploit payload strings.
- Some repos run write-time security hooks on docs as well as code. Describe risks semantically instead, using phrasing like "dynamic code evaluation", "shell-string command execution", "unsanitized HTML rendering", or "unsafe deserialization".
- Do not include literal risky code snippets in these artifacts unless the user explicitly asks for exact tokens.

You are creating a compact plan for a lite workflow change.

**Skills execution rule**: This command uses `memex`, `gbm-design-quality`, `gbm-plan-review`, `gbm-spec-quality`, and conditional `gbm-connectors` lookups (see frontmatter). Use the `Skill` tool first whenever available. If the active agent does not expose `Skill`, fall back to direct `SKILL.md` loading at either path (`$skills_dir/<skill>/SKILL.md` or `skills/<skill>/SKILL.md`). In strict lite, these are required wherever the corresponding skill is available and applicable, and you MUST leave an explicit receipt for every bound skill disposition.
**Slash-command guardrail**: You are already executing `/gbm.lite.plan`. Do **not** call `Skill(gbm.lite.plan)` or any other `/gbm.*` slash command via the `Skill` tool. Use the `Skill` tool only for actual GoBuildMe skills.

## Step 0: Track Command Start

1. Track command start:
   - Run `.gobuildme/scripts/bash/get-telemetry-context.sh --track-start --command-name "gbm.lite.plan" --quiet` from repo root.
   - **CRITICAL**: Capture the JSON output and extract the `command_id` field. Store this value - you MUST use it in the final step for track-complete.
   - Example: If output is `{"command_id": "abc-123", ...}`, store `command_id = "abc-123"`
   - Initialize error tracking: `script_errors = []`

## Prerequisites

- `$FEATURE_DIR/request.md` must exist
- `$FEATURE_DIR/mode.yaml` must have `mode: lite`

## Product-Risk Escalation Check

Before planning, scan request.md for any of these concerns. If present, escalate to full mode instead of opening a late question round:
- User data isolation or privacy (who sees what data)
- Payments, medical data, children's data, or regulated workflows
- Secrets, credentials, or sensitive logging boundaries

- **Single-repo**: redirect to `/gbm.request` (full mode)
- **Cross-repo epics**: redirect to the full cross-repo epic flow via `/gbm.request` with slice registry and `gobuildme workspace review`
- Do **not** keep planning in lite mode once one of these concerns is present.
- Feature-owned questions remain closed in `/gbm.lite.plan`; do **not** reopen product/workflow interviews after intake.

## Your Task

### Step 1: Verify Mode and Resolve Paths

Run `{SCRIPT} --json` to get mode and all paths. Parse the JSON output:
- `mode` - Workflow mode (must be `lite`)
- `feature_dir` - Resolved feature directory path
- `branch` - Current branch name
- `gbm_root` - GoBuildMe root directory
- `architecture_dirs` - Colon-separated list of architecture directories
- `skills_dir` - Agent-specific skills directory (e.g., `.claude/skills` for Claude, `.augment/skills` for Auggie)

If mode is not `lite`, suggest the correct command:
- `full` → `/gbm.plan`
- `quickfix` → No plan needed, use `/gbm.quickfix` directly

Use `feature_dir` from the JSON output for all file operations. This ensures correct path resolution for:
- Epic--slice branches (e.g., `my-epic--my-slice` → `specs/epics/my-epic/my-slice/`)
- Workspace/monorepo environments

### Step 2: Load Context via Skills Registry
   a. Read `$SKILLS_MANIFEST_PATH` (compact registry, <5KB)
   b. **REQUIRED** (load only if they exist):
      - `$CONSTITUTION_PATH` — governance rules
      - `$FEATURE_DIR/request.md` — original user request
   c. **ON-DEMAND**: Use `gobuildme harness search "<query>" --feature <name> --json` for additional context
   d. **RULE**: Load ONLY what the current task needs.

### Step 2.5: Resolve External References (if present)

If `$FEATURE_DIR/request.md` contains a `## References` section with external URLs or issue tracker identifiers:

1. Load `gbm-connectors` skill via the `Skill` tool (name: `gbm-connectors`) or from `$skills_dir/gbm-connectors/SKILL.md` / `skills/gbm-connectors/SKILL.md`. Use it to classify each reference by provider and resolve via the authenticated connector path.
2. Save resolved content to `$FEATURE_DIR/docs/references/<sanitized-title>.md`.
3. Resolution failure: note provider and blocker — continue (non-blocking in lite mode).
4. If the skill is unavailable, fall back to `WebFetch` directly.
5. Write/update a `gbm-connectors` receipt after the disposition:
   - Bash: `.gobuildme/scripts/bash/write-skill-receipt.sh --feature-dir "$FEATURE_DIR" --command "gbm.lite.plan" --phase "phase2" --skill "gbm-connectors" --required false --mode-policy "optional" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|not_needed|missing|failed>" --summary "<one-line outcome>" --json`
   - PowerShell: `.gobuildme/scripts/powershell/write-skill-receipt.ps1 --feature-dir "$FEATURE_DIR" --command "gbm.lite.plan" --phase "phase2" --skill "gbm-connectors" --required false --mode-policy "optional" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|not_needed|missing|failed>" --summary "<one-line outcome>" --json`

If no provider-backed references exist, record `gbm-connectors` with `status=not_needed`.

### Step 2.6: Resolve Persona (advisory)

1. Read `$FEATURE_DIR/persona.yaml` -> `feature_persona` (fallback: `driver`)
2. If not found: read `$GBM_ROOT/.gobuildme/config.yaml` -> `personas.default_persona` (repo-level first)
3. If not found: read `$WORKSPACE_ROOT/.gobuildme/config.yaml` -> `personas.default_persona` (workspace fallback)
4. If no persona resolved: proceed as generalist (no error)

**Persona priorities** (advisory -- shapes approach evaluation, not blocking):
- `backend_engineer`: Favor approaches with clean API contracts, data access patterns
- `frontend_engineer`: Favor approaches with component reuse, state management clarity
- `sre`: Favor approaches with rollback safety, observability, deployment simplicity
- `security_compliance`: Favor approaches that minimize attack surface, enforce auth boundaries
- `architect`: Favor approaches that respect system boundaries and integration contracts
- Other personas: use as general analysis lens for relevant dimensions

### Step 2.7: Governed Memory Lookup

If `gbm-agentd` governed memory is available for this repo:

1. Load `memex` from either `$skills_dir/memex/SKILL.md` or `skills/memex/SKILL.md`.
2. Run it in lookup / inspection mode only.
3. Pull relevant `project` / `project_path` memory before drafting the lite plan: `lesson`, `anti_pattern`, `reviewer_focus`, `convention`, and `invariant`.
4. Use the result to avoid repeating known bad patterns or missing previously established decisions.
5. Read `.gobuildme/config.yaml` first and constrain lookup to `project.context.retrieval_scope.memory_namespaces`; do **not** widen scope beyond the namespaces resolved during local bootstrap.
6. If bootstrap resolved a personal/solo project, keep memory scope project-local; do **not** infer org/tribe/squad ownership from memory results.
7. Ignore unrelated memory entries outside the active retrieval scope or feature topic. Persist only relevant conclusions into `plan.md` / `spec.md`.
8. In large enterprise contexts, distill memory/policy output to a very short relevant subset for this feature. Do **not** dump large rule corpora into `plan.md`, `spec.md`, or the constitution.
9. `memex` is analysis-only and MUST NOT create, update, or delete repo files, and it MUST NOT mutate governed memory unless the user explicitly asks.
10. Do **not** rewrite `.gobuildme/manifest.json`, `.gobuildme/policies/policies-manifest.yaml`, `.gobuildme/policies/layers/{org,tribe,squad}.md`, or `.gobuildme/memory/project-context.md` in this phase.
11. If both skill paths are missing: stop and emit `❌ memex skill is required for strict-lite planning when governed memory is in scope. Install/create $skills_dir/memex/SKILL.md (or skills/memex/SKILL.md) and re-run /gbm.lite.plan.`
12. If the memory service is unavailable or unconfigured: record `status=not_needed` and continue with local GoBuildMe artifacts only.
13. When a required skill legitimately lands on `status=not_needed`, make the `--summary` the concrete applicability reason and, when useful, pass `--applicability not_needed --applicability-reason "<why>"`. Required skills do **not** rely on hidden allowlists.
14. Write/update the receipt immediately after the disposition:
   - Bash: `.gobuildme/scripts/bash/write-skill-receipt.sh --feature-dir "$FEATURE_DIR" --command "gbm.lite.plan" --phase "phase2" --skill "memex" --required true --mode-policy "required" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|not_needed|missing|failed>" --summary "<one-line outcome or explicit not_needed reason>" [--applicability not_needed --applicability-reason "<why governed memory was not applicable>"] --artifact "$FEATURE_DIR/plan.md" --artifact "$FEATURE_DIR/spec.md" --json`
   - PowerShell: `.gobuildme/scripts/powershell/write-skill-receipt.ps1 --feature-dir "$FEATURE_DIR" --command "gbm.lite.plan" --phase "phase2" --skill "memex" --required true --mode-policy "required" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|not_needed|missing|failed>" --summary "<one-line outcome or explicit not_needed reason>" [--applicability not_needed --applicability-reason "<why governed memory was not applicable>"] --artifact "$FEATURE_DIR/plan.md" --artifact "$FEATURE_DIR/spec.md" --json`

### Step 2.7b: Materialize Relevant Context Artifact

- Lite mode has no separate specify phase, so this command MUST write `$FEATURE_DIR/validation/relevant-context.json`.
- Build at most 5 items per category: `constitution_clauses`, `policy_rules`, `lessons`, and `memory_items`.
- Every shortlisted item must have a one-line `summary` and one-line `relevance`.
- Only mark `lessons[*].verification_candidate=true` when the lesson implies a concrete proof obligation for this feature; whenever you do, include one-line `proof_shape`.
- The JSON passed to the helper must contain the real shortlisted items for this feature. Do not leave it as an empty stub unless nothing materially relevant applies.
- Use a temporary JSON draft and the shared helper:
  - Bash: `"$GBM_ROOT/.gobuildme/scripts/bash/relevant-context.sh" write --feature-dir "$FEATURE_DIR" --generated-by "/gbm.lite.plan" --manifest-path "$GBM_ROOT/.gobuildme/manifest.json" --constitution-path "$CONSTITUTION_PATH" --input-file "<temp-json>" --json`
  - PowerShell: `& "$GBM_ROOT/.gobuildme/scripts/powershell/relevant-context.ps1" write --feature-dir "$FEATURE_DIR" --generated-by "/gbm.lite.plan" --manifest-path "$GBM_ROOT/.gobuildme/manifest.json" --constitution-path "$CONSTITUTION_PATH" --input-file "<temp-json>" --json`
- Even when governed memory is unavailable or irrelevant, still write the artifact with empty categories.
- The helper also syncs `spec.md -> ## Relevant Context` as a managed block:
  - heading required: `## Relevant Context`
  - keep the `<!-- GBM-MANAGED-START: relevant-context -->` / `<!-- GBM-MANAGED-END: relevant-context -->` markers intact
  - max 10 bullets
  - one line per bullet
  - format: `- [TYPE] SUMMARY — RELEVANCE`
- `spec.md` must also declare `## User-Facing Routes` with `Route | Kind | Notes` rows so browser coverage is driven by structured `page` routes, not prose.
- Keep `plan.md` compact. Mention only the relevant-context items that materially changed the chosen approach.

### Step 2.8: Conditional Skill Activation

- **`gbm-api-interface-design`** (conditional: API work): If `spec.md` references API endpoints, contracts, or interface definitions, load via `Skill` tool (name: `gbm-api-interface-design`) or from `$skills_dir/gbm-api-interface-design/SKILL.md` / `skills/gbm-api-interface-design/SKILL.md`. Use for contract-first planning. If not applicable, record `status=not_needed`.
  - Receipt: `.gobuildme/scripts/bash/write-skill-receipt.sh --feature-dir "$FEATURE_DIR" --command "gbm.lite.plan" --phase "phase2" --skill "gbm-api-interface-design" --required false --mode-policy "conditional" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|not_needed|missing|failed>" --summary "<one-line outcome>" --artifact "$FEATURE_DIR/plan.md" --json`

- **`gbm-deprecation-migration`** (conditional: migration work): If `spec.md` references deprecation, migration, or backward-compatibility transitions, load via `Skill` tool (name: `gbm-deprecation-migration`) or from `$skills_dir/gbm-deprecation-migration/SKILL.md` / `skills/gbm-deprecation-migration/SKILL.md`. Use for migration planning and rollback safety. If not applicable, record `status=not_needed`.
  - Receipt: `.gobuildme/scripts/bash/write-skill-receipt.sh --feature-dir "$FEATURE_DIR" --command "gbm.lite.plan" --phase "phase2" --skill "gbm-deprecation-migration" --required false --mode-policy "conditional" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|not_needed|missing|failed>" --summary "<one-line outcome>" --artifact "$FEATURE_DIR/plan.md" --json`

**Codex-Driven Planning** (conditional: when `codex_review.codex_driven_planning: true` in config.yaml and `codex_review.cross_model_review != off`):

When enabled, Claude drafts a rapid plan, Codex challenges it (findings at `validation/codex-plan-challenge.json`), Claude integrates findings, then the normal Codex review runs on the integrated plan. If Codex is unavailable: `required` mode blocks, `advisory` mode skips to standard flow.

### Step 3: Load Architecture Reference

Resolve architecture directories (module → root) and load context if available:

```bash
source .gobuildme/scripts/bash/common.sh
ARCH_DIRS=$(get_architecture_dirs)

# Check for grounding context
GROUNDING_CONTEXT=$(get_grounding_context_path)
if [[ -z "$GROUNDING_CONTEXT" ]]; then
    echo "⚠️  WARNING: Grounding context not found"
    echo "   Patterns/complexity validation will be limited"
    echo "   Consider running /gbm.architecture for better guidance"
else
    echo "✓ Grounding context found: $GROUNDING_CONTEXT"
fi
```

For each directory in `ARCH_DIRS`:
- Prefer `architecture-summary.md` for quick context
- If grounding context exists: Load patterns and complexity baselines
- Optionally skim `system-analysis.md` and `technology-stack.md` for patterns

Use architecture and grounding (if available) to inform:
- File locations
- Existing patterns to follow — identify reuse candidates before proposing new code
- Integration points
- Relative complexity (compare against baselines if available)

**Reuse-first check**: If architecture/grounding docs reveal existing implementations that cover ≥70% of the planned work, prefer extending them over creating new code. Document the rationale in the plan.

<!-- Research skills (gbm-research-codebase, gbm-research) are available for
     ad-hoc investigation but are not part of the default compact lite path.
     If the change needs targeted research to stay safe or correct, stop and
     escalate to /gbm.request (full workflow) instead of guessing. -->

**Architecture freshness gate** — read `workflow_enforcement.architecture_gate_mode` from the nearest project config (`<gbm_root>/.gobuildme/config.yaml`, default `warn`). **Only applies when architecture docs exist** (if `ARCH_DIRS` is empty or no architecture files are found, skip this entire block regardless of gate mode):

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

# Only run freshness check if architecture docs exist AND gate is not off
ARCH_EXISTS=false
for dir in $(echo "$ARCH_DIRS" | tr ':' ' '); do
    if [ -d "$dir" ] && [ -n "$(ls -A "$dir" 2>/dev/null)" ]; then
        ARCH_EXISTS=true; break
    fi
done

if [[ "$ARCH_EXISTS" == "true" && "$ARCH_GATE" != "off" ]]; then
    FRESHNESS=$(.gobuildme/scripts/bash/check-architecture-freshness.sh 2>/dev/null || echo "UNKNOWN:no-script")
    STATUS="${FRESHNESS%%:*}"
    if [[ "$STATUS" == "STALE" ]]; then
        if [[ "$ARCH_GATE" == "block" ]]; then
            echo "❌ Architecture docs are stale (gate mode: block). Run /gbm.architecture before planning."
            exit 1
        else
            echo "⚠️  Architecture docs are stale. Consider /gbm.architecture before implementing."
        fi
    elif [[ "$STATUS" == "UNKNOWN" ]]; then
        echo "⚠️  Architecture freshness unknown; continue cautiously."
    fi
fi
```

**IMPORTANT**: Strict lite does not lower architecture or grounding rigor. Respect `architecture_gate_mode`; if grounding or architecture freshness is required for safe planning, stop rather than downgrading the issue to advisory narration.

### Step 3a: Design Check (1 Round Max)

**Skip entirely if**: the change is mechanical (a constant, a config tweak, an obvious bug in existing code with no design choices).

**If the change touches APIs, data shapes, or integration points**:

1. Identify the 2-3 most impactful open decisions from request.md, then resolve them from request-stage decisions, repo evidence, and targeted research. Do **not** run a late AskUserQuestion round from `/gbm.lite.plan`.

   Record each locked decision (agent-resolved or already user-locked): `decision`, `rationale`, `owner: user|agent`.

2. **Pre-draft risk scan with `gbm-design-quality`** (run when skill file exists):

   - Load `gbm-design-quality` from either `$skills_dir/gbm-design-quality/SKILL.md` or `skills/gbm-design-quality/SKILL.md` (`$skills_dir` from Step 1 JSON output); run it against request.md and spec.md to surface early design risks.
- This pre-draft run is analysis-only and MUST NOT create, update, or delete files.
- If the skill returns `DESIGN_NEEDS_REVISION`: stop and revise the plan before continuing. Strict lite does not treat design-quality failures as advisory.
- If both skill paths are missing: stop and emit `❌ gbm-design-quality is required in strict lite. Install/create $skills_dir/gbm-design-quality/SKILL.md (or skills/gbm-design-quality/SKILL.md) and re-run /gbm.lite.plan.`
- Write/update the receipt immediately after the disposition:
  - Bash: `.gobuildme/scripts/bash/write-skill-receipt.sh --feature-dir "$FEATURE_DIR" --command "gbm.lite.plan" --phase "phase2" --skill "gbm-design-quality" --required true --mode-policy "required" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|missing|failed>" --summary "<one-line outcome>" --artifact "$FEATURE_DIR/plan.md" --artifact "$FEATURE_DIR/spec.md" --json`
  - PowerShell: `.gobuildme/scripts/powershell/write-skill-receipt.ps1 --feature-dir "$FEATURE_DIR" --command "gbm.lite.plan" --phase "phase2" --skill "gbm-design-quality" --required true --mode-policy "required" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|missing|failed>" --summary "<one-line outcome>" --artifact "$FEATURE_DIR/plan.md" --artifact "$FEATURE_DIR/spec.md" --json`

**SCOPE GUARDRAIL**: Lite changes are 3-5 files. If design discussion reveals more scope, escalate to `/gbm.request` (full workflow) rather than expanding the plan.

### Step 4: Create plan.md

Write `$FEATURE_DIR/plan.md` using this template:

```markdown
# Lite Plan: {feature-name}

## Change Summary
{2-3 sentences describing the change}

## Files to Modify
- `path/to/file1.ts` - {one-line description}
- `path/to/file2.ts` - {one-line description}
- `path/to/file3.ts` - {one-line description}

## Design Decisions
<!-- ONLY include this section when Step 4a locked ≥1 decision. Omit entirely for mechanical changes. -->
- **{Decision topic}**: {chosen option} — {one-line rationale} (owner: user|agent)

## Approach
- {Step 1: specific action}
- {Step 2: specific action}
- {Step 3: specific action}

## Risks/Notes
- {Risk or note 1, or "None"}
```

Keep the plan compact and reviewer-oriented. Omit `## Design Decisions` entirely for mechanical changes (no design choices). Do NOT add any other sections.

### Step 4a: Design + Plan Review

**Run `gbm-design-quality` after writing `plan.md`** (run when skill file exists; required in strict lite):

- Load `gbm-design-quality` from either `$skills_dir/gbm-design-quality/SKILL.md` or `skills/gbm-design-quality/SKILL.md` (`$skills_dir` from Step 1 JSON output); run it against `request.md`, `spec.md`, and the generated `plan.md`.
- `gbm-design-quality` is analysis-only and MUST NOT create, update, or delete files.
- Persist canonical reports with:
  `gobuildme harness design-quality "$branch" --mode lite --enforcement block --json`
- If `gobuildme harness design-quality` returns `DESIGN_NEEDS_REVISION`: stop and fix the plan before continuing.
- If both skill paths are missing: stop and emit `❌ gbm-design-quality is required in strict lite. Install/create $skills_dir/gbm-design-quality/SKILL.md (or skills/gbm-design-quality/SKILL.md) and re-run /gbm.lite.plan.`
- Refresh the `gbm-design-quality` receipt after the post-draft blocking run so the final receipt reflects the last disposition.

**Run `gbm-plan-review` skill** after writing plan.md (run when skill file exists; required in strict lite):

- Load `gbm-plan-review` from either `$skills_dir/gbm-plan-review/SKILL.md` or `skills/gbm-plan-review/SKILL.md` if present; run it against the plan.md just written.
- `gbm-plan-review` is analysis-only and MUST NOT create, update, or delete files.
- If the skill returns `PLAN_NEEDS_REVISION`: stop and revise the plan. Strict lite does not allow plan-review failures to pass as warnings.
- If both skill paths are missing: stop and emit `❌ gbm-plan-review is required in strict lite. Install/create $skills_dir/gbm-plan-review/SKILL.md (or skills/gbm-plan-review/SKILL.md) and re-run /gbm.lite.plan.`
- Write/update the receipt immediately after the disposition:
  - Bash: `.gobuildme/scripts/bash/write-skill-receipt.sh --feature-dir "$FEATURE_DIR" --command "gbm.lite.plan" --phase "phase2" --skill "gbm-plan-review" --required true --mode-policy "required" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|missing|failed>" --summary "<one-line outcome>" --artifact "$FEATURE_DIR/plan.md" --json`
  - PowerShell: `.gobuildme/scripts/powershell/write-skill-receipt.ps1 --feature-dir "$FEATURE_DIR" --command "gbm.lite.plan" --phase "phase2" --skill "gbm-plan-review" --required true --mode-policy "required" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|missing|failed>" --summary "<one-line outcome>" --artifact "$FEATURE_DIR/plan.md" --json`

### Step 5: Create tasks.md (≤5 tasks)

Write `$FEATURE_DIR/tasks.md` using this EXACT template:

```markdown
# Tasks: {feature-name}

- [ ] {Task 1: specific action}
- [ ] {Task 2: specific action}
- [ ] {Task 3: specific action}
- [ ] Run tests and fix any failures
- [ ] Self-review changes
```

**HARD LIMITS**:
- Maximum 5 tasks
- Single flat list (no phases, no nesting)
- No sub-tasks
- Must include "Run tests" task

**NOTE**: Strict lite MUST generate compact-but-canonical execution-governance artifacts:
- `$FEATURE_DIR/scope.json`
- `$FEATURE_DIR/verification/verification-matrix.json`
- `$FEATURE_DIR/verification/verification-matrix.lock.json`
- Keep them compact, but do not omit them.

### Step 5a: Enrich spec.md (Spec Semantics Only)

`$FEATURE_DIR/spec.md` was created by `/gbm.lite.request` Step 9 with the initial capability area and ACs from the request. Now enrich it with plan context:

1. Open existing `$FEATURE_DIR/spec.md`.
2. **Update `## Acceptance Criteria`** — replace placeholder ACs with concrete, testable criteria derived from the locked approach in Step 4a. Use `AC-001`, `AC-002` etc. format for each criterion (Given-When-Then). Add one AC per locked design decision. If the capability already exists in `.gobuildme/$CANONICAL_DIR/` (resolve `canonical_dir` from `$GBM_ROOT/.gobuildme/config.yaml`, default: `specs/system`), keep ACs scoped to the delta only (`[ADDS]`/`[MODIFIES]` prefix); do not duplicate requirements already present in the system spec.
3. **Add `## API Contract` section** — if Step 4a locked any API or data-shape decisions, document the resulting contract here (endpoints, request/response shapes, entity fields). Otherwise write `N/A — no API changes`.
4. **Advance `artifact_type`**: Update frontmatter `artifact_type` from `spec` → `specify`. This signals to `/gbm.resume` and downstream commands that the spec has been enriched.
5. **Do NOT change** `description`, other `metadata` fields, `## Capability Area`, or `## Non-Goals` unless the plan revealed the initial values were wrong.

**If spec.md is missing** (request was run before this step was added): create it now using the template from `/gbm.lite.request` Step 10, enriched with plan context.

**Rules**:
- ACs must be concrete and testable — derived from request.md constraints and the plan approach, not invented
- Every AC MUST have an ID (AC-001, AC-E01, AC-B01) and use Given-When-Then format — spec-semantics requires these
- Maintain the three-section structure: Happy Path, Error Handling, Edge Cases
- Ensure at least: 2+ happy path ACs, 1+ error handling AC, 1+ edge case AC
- Keep the file compact but spec-semantics-compatible
- The capability area determines which system spec gets updated after merge (e.g., `$CANONICAL_DIR/calculator-core/spec.md`)
- Note: this file IS archived by `gobuildme harness spec-archive` as part of the entire `$FEATURE_DIR/` copy. The archivable capability deltas (`$FEATURE_DIR/<delta_dir_name>/<capability>/spec.md`, with `<delta_dir_name>` from `spec_semantics.delta_dir_name`) are generated retrospectively by `/gbm.lite.implement` Step 6a **only when the implementation introduces behavioral changes to a capability's requirements** — if the change has no external requirements impact, Step 6a produces no delta specs and no system spec merge is needed at archive time.

### Step 5b: Spec-quality pass

- Run `gbm-spec-quality` after enriching `spec.md` when the skill file exists. In strict lite this is required, not advisory, and it must still leave a receipt.
- Use the `Skill` tool first (name: `gbm-spec-quality`). If unavailable, fall back to `$skills_dir/gbm-spec-quality/SKILL.md` or `skills/gbm-spec-quality/SKILL.md`.
- If the skill returns `BLOCK` or unresolved `CONCERNS`, stop and fix the spec before continuing.
- If both skill paths are missing: stop and emit `❌ gbm-spec-quality is required in strict lite. Install/create $skills_dir/gbm-spec-quality/SKILL.md (or skills/gbm-spec-quality/SKILL.md) and re-run /gbm.lite.plan.`
- Write/update the receipt immediately after the disposition:
  - Bash: `.gobuildme/scripts/bash/write-skill-receipt.sh --feature-dir "$FEATURE_DIR" --command "gbm.lite.plan" --phase "phase2" --skill "gbm-spec-quality" --required true --mode-policy "required" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|missing|failed>" --summary "<one-line outcome>" --artifact "$FEATURE_DIR/spec.md" --artifact "$FEATURE_DIR/plan.md" --json`
  - PowerShell: `.gobuildme/scripts/powershell/write-skill-receipt.ps1 --feature-dir "$FEATURE_DIR" --command "gbm.lite.plan" --phase "phase2" --skill "gbm-spec-quality" --required true --mode-policy "required" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|missing|failed>" --summary "<one-line outcome>" --artifact "$FEATURE_DIR/spec.md" --artifact "$FEATURE_DIR/plan.md" --json`

### Step 6: Validate Scope

Count files in plan. If more than 5 files:

```
⚠️  Plan exceeds lite workflow limits

Files in plan: {N} (limit: 5)

Options:
  A. Reduce scope - remove less critical files
  B. Escalate to full workflow: /gbm.plan
  C. Continue anyway (not recommended)

Recommendation: [A or B based on analysis]
```

### Step 7: Display Completion Summary

```
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
✅ Lite Plan Created
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

Plan:       {plan_file_path} (lines: {N}/{50 if no Design Decisions section, else 55})
Tasks:      {tasks_file_path} (tasks: {N}/5)
Spec:       {spec_file_path}
Files:      {N}

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
📋 Next Steps
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

1. Review plan.md and tasks.md
2. Run: /gbm.lite.implement

⚠️  Running next command = approval of this plan.
```

## Step 8: Track Command Complete

Before verifying receipts, write the lite-plan skill-selection artifact:
- Bash: `.gobuildme/scripts/bash/write-skill-selection.sh --feature-dir "$FEATURE_DIR" --stage "lite-plan" --mode "lite" --json`
- PowerShell: `.gobuildme/scripts/powershell/write-skill-selection.ps1 --feature-dir "$FEATURE_DIR" --stage "lite-plan" --mode "lite" --json`

Before reporting success, verify lite-plan receipts:
- Bash: `.gobuildme/scripts/bash/verify-skill-receipts.sh --feature-dir "$FEATURE_DIR" --command "gbm.lite.plan" --required-skill "memex" --recommended-skill "gbm-connectors" --required-skill "gbm-design-quality" --required-skill "gbm-plan-review" --required-skill "gbm-spec-quality" --json`
- PowerShell: `.gobuildme/scripts/powershell/verify-skill-receipts.ps1 --feature-dir "$FEATURE_DIR" --command "gbm.lite.plan" --required-skill "memex" --recommended-skill "gbm-connectors" --required-skill "gbm-design-quality" --required-skill "gbm-plan-review" --required-skill "gbm-spec-quality" --json`

If verification fails, fix the missing or invalid disposition(s) first.

Then persist the canonical lite-plan checker through the harness runtime:
- Bash: `.gobuildme/scripts/bash/gbm-harness.sh write-stage-checker plan --feature-dir "$FEATURE_DIR" --command-name "/gbm.lite.plan" --iterations 1 --json`
- PowerShell: `.gobuildme/scripts/powershell/gbm-harness.ps1 write-stage-checker plan --feature-dir "$FEATURE_DIR" --command-name "/gbm.lite.plan" --iterations 1 --json`
- This canonical write produces `$FEATURE_DIR/validation/plan-checker.json` equivalent to:
  `{"status":"passed","iterations":1,"remaining_issues":[],"evidence":{"plan_skill_receipts":"validation/lite-plan-skills.json"},"next_action":"Proceed to /gbm.lite.implement"}`

If lite planning fails to converge, prepare a temporary JSON payload and pass it to the same canonical writer:

```json
{"status":"failed","iterations":<n>,"remaining_issues":[{"id":"<check_id>","severity":"ERROR","message":"<text>"}],"evidence":{"plan_skill_receipts":"validation/lite-plan-skills.json"},"next_action":"Resolve remaining issues then re-run /gbm.lite.plan"}
```
- Bash: `.gobuildme/scripts/bash/gbm-harness.sh write-stage-checker plan --feature-dir "$FEATURE_DIR" --command-name "/gbm.lite.plan" --payload-file "<temp-json>" --json`
- PowerShell: `.gobuildme/scripts/powershell/gbm-harness.ps1 write-stage-checker plan --feature-dir "$FEATURE_DIR" --command-name "/gbm.lite.plan" --payload-file "<temp-json>" --json`
- The canonical writer still owns `$FEATURE_DIR/validation/plan-checker.json` on failure.

- **CRITICAL**: Use the EXACT `command_id` value you captured in Step 0. Do NOT use a placeholder or fake UUID.
- Prepare results JSON: `{"feature_dir": "<feature_dir>", "plan_lines": <N>, "task_count": <N>, "file_count": <N>}`
- Run `.gobuildme/scripts/bash/post-command-hook.sh --command "gbm.lite.plan" --status "success" --command-id "$command_id" --feature-dir "$FEATURE_DIR" --results "$results_json" --quiet`.
- If an error occurred during execution, use `--status "failure"` and add `--error "$error_msg"`.

## Error Handling

- **Request missing**: "Run `/gbm.lite.request` first to create request.md"
- **Wrong mode**: "This feature uses {mode} workflow. Use `/gbm.{mode}.plan` instead."
- **Scope exceeded**: Offer escalation to full workflow
