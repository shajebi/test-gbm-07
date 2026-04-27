---
description: "Capture a lite request for small changes (3-5 files, ≤500 LoC)."
scripts:
  sh: .gobuildme/scripts/bash/create-request.sh --json --template .gobuildme/templates/request-lite-template.md {ARGS}
  ps: .gobuildme/scripts/powershell/create-request.ps1 -Json -Template .gobuildme/templates/request-lite-template.md {ARGS}
skills:
  - name: "gbm-workflow"
    mode_policy: { full: "reference", lite: "reference", quickfix: "reference" }
  - name: "gbm-assumption-extractor"
    mode_policy: { full: "recommended", lite: "required", quickfix: "off" }
  - name: "gbm-connectors"
    mode_policy: { full: "optional", lite: "optional", quickfix: "off" }
  - name: "gbm-idea-refine"
    mode_policy: { full: "conditional", lite: "conditional", quickfix: "off" }
    activation: "discovery_requested == true"
  - name: "gbm-context-probe"
    mode_policy: { full: "conditional", lite: "conditional", quickfix: "off" }
    activation: "discovery_requested == true"
artifacts:
  - path: "$FEATURE_DIR/request.md"
    description: "Compact lite request document (3-5 sentences)"
  - path: "$FEATURE_DIR/mode.yaml"
    description: "Workflow mode tracking file (mode: lite)"
  - path: "$FEATURE_DIR/spec.md"
    description: "Prospective traceability artifact for spec semantics"
  - path: "$FEATURE_DIR/docs/references/PRD.md"
    description: "Lightweight shared PRD when discovery is requested"
  - path: "$FEATURE_DIR/validation/prd-provenance.json"
    description: "Canonical PRD provenance for request-authored or PM-authored PRDs"
  - path: "$FEATURE_DIR/validation/lite-request-skills.json"
    description: "Machine-readable receipts for lite-request skill execution decisions"
  - path: "$FEATURE_DIR/validation/lite-request-skill-selection.json"
    description: "Machine-readable lite-request skill selection contract (always/conditional/reference decisions with reasons)"
---

## Output Style Requirements (MANDATORY)

- Request doc: 3-5 sentences max, no sections - just What/Why/Scope/Files
- No prose explanations - bullets only
- File list: absolute max 5 files
- Total scope: ≤500 lines of code changes

## Non-Code Artifact Safety (MANDATORY)

- When writing lite `request.md`, prospective `spec.md`, reference notes, or other non-code markdown artifacts, avoid verbatim unsafe call signatures or exploit payload strings.
- Some repos run write-time security hooks on docs as well as code. Describe risks semantically instead, using phrasing like "dynamic code evaluation", "shell-string command execution", "unsanitized HTML rendering", or "unsafe deserialization".
- Do not include literal risky code snippets in these artifacts unless the user explicitly asks for exact tokens.

You are handling a lite workflow request. This is for small changes that don't need the full SDD ceremony.

**Slash-command guardrail**: You are already executing `/gbm.lite.request`. Do **not** call `Skill(gbm.lite.request)` or any other `/gbm.*` slash command via the `Skill` tool. Use the `Skill` tool only for actual GoBuildMe skills such as `gbm-workflow`, `gbm-assumption-extractor`, or `gbm-connectors`.

## Step 0: Track Command Start

1. Track command start:
   - Run `.gobuildme/scripts/bash/get-telemetry-context.sh --track-start --command-name "gbm.lite.request" --parameters "$(.gobuildme/scripts/bash/build-telemetry-parameters.sh "$ARGUMENTS")" --quiet` from repo root.
   - **CRITICAL**: Capture the JSON output and extract the `command_id` field. Store this value - you MUST use it in the final step for track-complete.
   - Example: If output is `{"command_id": "abc-123", ...}`, store `command_id = "abc-123"`
   - Initialize error tracking: `script_errors = []`

## Lite Workflow Scope Limits

**HARD LIMITS** (if exceeded, suggest full workflow instead):
- Files: 3-5 (use `/gbm.quickfix` for 1-2 files, `/gbm.request` for 6+)
- Lines of code: ≤500
- Complexity: Single concern, no architectural changes
- Dependencies: No new dependencies
- Schema: No database migrations

## User Input

**Arguments**: $ARGUMENTS

Parse the request description from arguments.

## Prerequisites

**CRITICAL**: local bootstrap must already be complete. `gobuildme init --here` creates:
- Constitution (project principles)
- Persona configuration
- Architecture documentation

If these don't exist, instruct user: "Run `gobuildme init --here` first to bootstrap the repo, or `/gbm.setup` for compatibility repair."

## AskUserQuestion Elicitation Protocol (lite.request phase)

**Phase budget**: One normal opening intake checkpoint only. If the user must answer it, wait once, then close the feature-owned question window for the rest of `/gbm.lite.request`.

- Batch normal lite-request questions into that opening intake checkpoint before writing `request.md`, `mode.yaml`, or the prospective `spec.md`.
- The opening checkpoint may include: workflow scale, execution mode, discovery opt-in, PR slicing (`one PR` vs `multiple PRs`) in human-in-the-loop mode, up to 2-3 genuinely consequential unknowns, and any additional references.
- After the opening checkpoint is answered, continue and resolve the rest from request context, repo reality, and targeted research. Do **not** open a second late lite-request interview.
- Later lite phases must not reopen feature-owned questions. `/gbm.lite.plan` and `/gbm.lite.implement` consume the locked intake decisions and continue.

**Workflow Scale and Execution Mode Checkpoint (MANDATORY)**:
- Load `gbm-workflow` first as reference context before optional discovery skills or lite request artifact writes.
- Use it to confirm lite is the smallest correct workflow. If the request is quickfix-sized, full-sized, QA, or PM-shaped, route explicitly instead of silently continuing.
- Include execution mode in the same opening checkpoint: `human_in_the_loop` or `autonomous`.
- Persist the answer with `gobuildme config harness --execution-mode <mode>` when the user answers. If that CLI surface is unavailable, record the answer in the lite request artifacts and report the config-sync gap.
- Even when the user chooses `autonomous`, ask whether to run structured idea refinement, brainstorming, and context probing before request capture, or proceed full-autonomous without optional discovery.
- If the user already supplied explicit execution-mode or discovery instructions in the prompt, treat those fields as answered, record the source, and do not re-ask.

## Your Task

### Step 1: Verify Setup Complete

Before running the setup script, verify prerequisites exist:
```bash
source .gobuildme/scripts/bash/common.sh
CONSTITUTION_PATH=$(get_constitution_path)
ARCH_DIR="$(get_gobuildme_root)/.gobuildme/docs/technical/architecture"

if [[ ! -f "$CONSTITUTION_PATH" ]] || [[ ! -d "$ARCH_DIR" ]]; then
  echo "❌ Project bootstrap incomplete. Run gobuildme init --here first (or /gbm.setup for compatibility repair)."
  exit 1
fi
```

### Step 2: Load Context via Skills Registry
   a. Read `$SKILLS_MANIFEST_PATH` (compact registry, <5KB)
   b. **REQUIRED** (load only if they exist):
      - `$CONSTITUTION_PATH` — governance rules (if exists)
   c. **ON-DEMAND**: Use `gobuildme harness search "<query>" --feature <name> --json` for additional context
   d. **RULE**: Load ONLY what the current task needs.

### Step 2.5: Resolve Persona (advisory)

1. Read `$FEATURE_DIR/persona.yaml` -> `feature_persona` (fallback: `driver`)
2. If not found: read `$GBM_ROOT/.gobuildme/config.yaml` -> `personas.default_persona` (repo-level first)
3. If not found: read `$WORKSPACE_ROOT/.gobuildme/config.yaml` -> `personas.default_persona` (workspace fallback)
4. If no persona resolved: proceed as generalist (no error)
5. Store resolved persona in `$CURRENT_PERSONA`

**Persona priorities** (advisory -- shapes scope framing, not blocking):
- `backend_engineer`: Focus on API contracts, data models, service boundaries
- `frontend_engineer`: Focus on UI components, state management, user flows
- `fullstack_engineer`: Balance frontend and backend scope equally
- `qa_engineer`: Focus on testability, acceptance criteria completeness
- `data_engineer`: Focus on data pipeline scope, schema changes
- `sre`: Focus on deployment impact, observability, reliability
- `security_compliance`: Focus on auth/access control, data classification
- `architect`: Focus on system boundaries, integration points, NFRs

### Step 3: Derive Branch Slug

Before running the setup script, derive a clean branch slug from the request description:

1. Read the full description (from `$ARGUMENTS`, or the content of any `@file` reference).
2. Produce a **2-3 word kebab-case slug** that captures the feature's essence:
   - Lowercase, hyphens only
   - Lead with the core noun or noun-verb pair (e.g., `calculator-app`, `dark-mode-toggle`, `fastapi-memory-api`)
   - Avoid generic filler: `feature`, `add`, `create`, `update`, `fix`, `implement`, `build`, `make`, `name`, `type`, `title`, `app` (unless truly distinctive)
3. Pass it as the **first line** of the description argument to `{SCRIPT}`, using the `slug:` inline syntax:

```bash
.gobuildme/scripts/bash/create-request.sh --json --template ... "slug: fullstack-calculator
Build a full-stack calculator with FastAPI Python backend and vanilla JS frontend"
```

`create-request.sh` parses `slug: <value>` lines out of the description and strips them before saving `request.md`.

### Step 4: Run Setup Script

The script `{SCRIPT}` creates:
- Feature directory at `$FEATURE_DIR`
- Feature branch (if on protected branch)
- Seeded request.md from lite template

Parse the JSON output for paths:
```json
{
  "BRANCH_NAME": "feature-name",
  "REQUEST_FILE": "/path/to/request.md",
  "FEATURE_DIR": "/path/to/feature/dir",
  "GBM_ROOT": "/path/to/gobuildme/root",
  "WORKSPACE_ROOT": "/path/to/workspace/root"
}
```

### Step 5: Validate Lite Scope

Before proceeding, mentally estimate:
- How many files will this touch? (Must be 3-5)
- How many lines of code? (Must be ≤500)
- Does it involve new dependencies, schema changes, or architectural decisions?

**If scope is too small** (1-2 files): Suggest `/gbm.quickfix` instead.
**If scope is too large** (6+ files): Suggest `/gbm.request` for full workflow.

### Step 6: Create mode.yaml

Write `$FEATURE_DIR/mode.yaml`:
```yaml
mode: lite
created: "{ISO 8601 timestamp}"
estimated_files: {N}
estimated_loc: {N}
```

### Step 7: Load Architecture as Reference

If architecture docs exist (from `ARCHITECTURE_DIRS` in JSON output), load them as context (but don't validate).

Read architecture summary if available for quick context.

**Architecture freshness gate** — read `workflow_enforcement.architecture_gate_mode` from the nearest project config (`<gbm_root>/.gobuildme/config.yaml`, default `warn`):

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

| Result | `off` | `warn` | `block` |
|--------|-------|--------|---------|
| `CURRENT:*` | ✅ proceed | ✅ proceed | ✅ proceed |
| `STALE:*` | proceed silently | ⚠️ warn, proceed | ❌ Block — run `/gbm.architecture` first |
| `UNKNOWN:*` | proceed | ⚠️ caution note, proceed | ⚠️ caution note, proceed |

- If `off`: Skip this check entirely.
- If `warn` or `block`: Run `.gobuildme/scripts/bash/check-architecture-freshness.sh` and apply the table above.
- If `block` and result is `STALE:*`: **STOP.** Print: `"❌ Architecture docs are stale (gate mode: block). Run /gbm.architecture to refresh before this feature proceeds."` Do not continue.

### Step 7.5: Opening Intake Checkpoint (lite mode)

Use one opening intake checkpoint only. Batch together anything that still requires user input before artifact writing:

- discovery opt-in
- PR slicing when the user did not already specify `one PR` vs `multiple PRs`
- up to 2-3 genuinely consequential unknowns that would materially change the lite implementation approach
- any additional references the user wants carried into planning

Do **not** split these into separate later questions inside `/gbm.lite.request`.

**Discovery prompt**: `Would you like to run structured idea refinement and context probing? This surfaces prior lessons, memory, and codebase context. (yes/no)`

**PR-slicing rule**:
- If the user already clearly specified the delivery shape, do not re-ask.
- In `human_in_the_loop`, otherwise ask in the same opening checkpoint whether to keep the change in one PR or split it into multiple PRs.
- In `autonomous`, do not ask for PR slicing unless a true blocker class remains. Auto-decide from explicit user intent, repo topology, lite scope limits, and locked decisions; record the selected shape with options_considered, evidence, confidence, and revisit_when.
- Record the decision in `request.md` / `spec.md` language as part of the lite request summary.

If the active agent exposes a native structured question UI, use it. Otherwise, ask in concise plain text without fake widget prose.

**Record the answers**:
- `{"discovery_requested": true|false}`
- the PR-slicing decision (when applicable)
- any consequential constraints and references gathered in the opening checkpoint

**If `discovery_requested: true`**:
- **Run `gbm-idea-refine`**: Use the `Skill` tool first (name: `gbm-idea-refine`). Fall back to `$SKILLS_DIR/gbm-idea-refine/SKILL.md` or `skills/gbm-idea-refine/SKILL.md`. Run against the user's raw request. The skill is analysis-only.
  - Write receipt: `write-skill-receipt.sh --feature-dir "$FEATURE_DIR" --command "gbm.lite.request" --phase "phase0" --skill "gbm-idea-refine" --required false --mode-policy "conditional" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|missing|failed>" --summary "<one-line outcome>" --artifact "$FEATURE_DIR/request.md" --json`
- **Run `gbm-context-probe`**: Use the `Skill` tool first (name: `gbm-context-probe`). Fall back to `$SKILLS_DIR/gbm-context-probe/SKILL.md` or `skills/gbm-context-probe/SKILL.md`. Run lightweight probe: scoped memory, lessons, connectors, codebase existence, policy reminders.
  - Write receipt: `write-skill-receipt.sh --feature-dir "$FEATURE_DIR" --command "gbm.lite.request" --phase "phase0" --skill "gbm-context-probe" --required false --mode-policy "conditional" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|missing|failed>" --summary "<one-line outcome>" --artifact "$FEATURE_DIR/request.md" --json`
- **Write the lightweight shared PRD** at `$FEATURE_DIR/docs/references/PRD.md` and matching provenance at `$FEATURE_DIR/validation/prd-provenance.json`:
  - `prd_source: "request"`
  - `prd_depth: "lightweight"`
  - `prd_path: "docs/references/PRD.md"`
  - `produced_by: "/gbm.lite.request"`

**If `discovery_requested: false`**:
- Write receipts with `status=not_needed` for both skills.
- Do not fabricate a PRD when the user declined discovery.

### Step 8: Fill Request Document

Edit `$FEATURE_DIR/request.md` with a COMPACT request:

**Template** (≤10 lines total):
```markdown
# Lite Request

**What**: {one sentence describing the change}

**Why**: {one sentence explaining the motivation}

**Scope**: 3-5 files, ≤500 lines

**Files likely affected**:
- {file1}
- {file2}
- {file3}
```

**CRITICAL**: Do NOT add additional sections. Keep it minimal.

### Step 8a: Apply Opening Intake Answers

Do **not** open a new question round here.

- If the opening intake checkpoint surfaced consequential unknowns, fold the answers into `request.md`.
- If the opening intake checkpoint provided references, add `## References` to `request.md`.
- If the opening intake checkpoint established PR slicing, reflect that in the lite request summary and downstream notes.
- If the opening intake checkpoint found no non-obvious unknowns or references, continue without inventing new questions.

**Do NOT fetch content** — `/gbm.lite.plan` uses recorded references as context when building the plan.

**Provider preflight** (optional): If the opening intake checkpoint supplied external URLs or issue tracker identifiers, load `gbm-connectors` skill via the `Skill` tool (name: `gbm-connectors`) or from `$SKILLS_DIR/gbm-connectors/SKILL.md` / `skills/gbm-connectors/SKILL.md` in **classification mode only** — classify providers and surface access/tool blockers for the supplied references. Do NOT fetch content here, and do **not** run `gbm-connectors` as a generic readiness probe when no provider-backed references were supplied.

### Step 8c: Record Lite Request Skill Receipts (MANDATORY)

Use the `Skill` tool first when available. If the active agent does not expose a `Skill` tool, fall back to direct `SKILL.md` loading from `$skills_dir/<skill>/SKILL.md` or `skills/<skill>/SKILL.md`.

- `gbm-workflow`:
  - Load first as reference context for workflow scale, execution-mode, and discovery posture.
  - Record it through `$FEATURE_DIR/validation/lite-request-skill-selection.json` with `classification=reference`.
  - Record the corresponding `$FEATURE_DIR/validation/lite-request-skills.json` receipt: `status=ran` when loaded, `status=failed` if loading failed, or `status=not_needed` with `applicability.reason` if explicitly skipped. Do **not** invent `status=ran` if the skill was not actually loaded.
- `gbm-assumption-extractor`:
  - Required in strict lite. If the change is truly mechanical, use `/gbm.quickfix` instead of lite mode.
  - If the skill file is missing at both paths, treat that as a blocking contract failure for `/gbm.lite.request`; do not continue to planning.
- `gbm-connectors`:
  - If references include provider-backed URLs or issue IDs, run classification mode and record `status=ran`
  - If you invoke `gbm-connectors` for any supplied reference, the receipt must record `status=ran`; `status=not_needed` is valid only when the skill was not invoked at all
  - If there are no external references, record `status=not_needed`

**Receipt evidence rule**:
- Whenever a receipt uses `status=ran`, include at least one `--artifact` path pointing to the file whose content was materially informed by that skill.
- For lite request, default to `--artifact "$FEATURE_DIR/request.md"`. Add `--artifact "$FEATURE_DIR/spec.md"` as well when the prospective spec changed from the skill output.

Write/update the receipt after each disposition:
- Bash: `.gobuildme/scripts/bash/write-skill-receipt.sh --feature-dir "$FEATURE_DIR" --command "gbm.lite.request" --phase "phase1" --skill "<skill>" --required <true|false> --mode-policy "<required|optional>" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|not_needed|missing|failed>" --summary "<one-line outcome>" --artifact "$FEATURE_DIR/request.md" --json`
- PowerShell: `.gobuildme/scripts/powershell/write-skill-receipt.ps1 --feature-dir "$FEATURE_DIR" --command "gbm.lite.request" --phase "phase1" --skill "<skill>" --required <true|false> --mode-policy "<required|optional>" --invocation-method "SkillTool|PathFallback|Skipped" --status "<ran|not_needed|missing|failed>" --summary "<one-line outcome>" --artifact "$FEATURE_DIR/request.md" --json`

### Step 9: Spec Semantics — Write spec.md

1. Add `spec_semantics: true` to the YAML frontmatter of `$FEATURE_DIR/request.md` (informational traceability marker).

2. Write `$FEATURE_DIR/spec.md` now — a prospective traceability artifact capturing intent at request time.
   `/gbm.lite.plan` will enrich this file with acceptance criteria and API contract once the approach is locked.

   **Before writing**: resolve `canonical_dir` from config.yaml (use `$GBM_ROOT` from Step 5 JSON output) and check for existing capability specs:
   ```bash
   CANONICAL_DIR=$(python3 -c "
   import yaml, sys
   try:
       with open('$GBM_ROOT/.gobuildme/config.yaml') as f:
           data = yaml.safe_load(f) or {}
       print(data.get('spec_semantics', {}).get('canonical_dir', 'specs/system'))
   except Exception:
       print('specs/system')
   " 2>/dev/null || echo "specs/system")
   ```
   - List directories under `$GBM_ROOT/.gobuildme/$CANONICAL_DIR/` (each directory name is a capability slug)
   - If a matching capability exists (e.g., request touches `auth/` → check for `.gobuildme/$CANONICAL_DIR/auth/`):
     - Use the **exact existing capability slug** in `## Capability Area`
     - ACs must only describe what this feature **adds or modifies** relative to the existing spec — do NOT duplicate requirements that already exist in the system spec
     - Prefix delta-ACs with intent: `"[ADDS]"` for new behavior, `"[MODIFIES]"` for changed behavior
   - If no matching capability exists: this feature introduces a new capability — ACs describe it fully

   **Load the lite spec template** from `$GBM_ROOT/.gobuildme/templates/spec-lite-template.md` (or `templates/spec-lite-template.md` in the GoBuildMe source). The template has frontmatter with `artifact_type: spec` and `spec_semantics: true`. Fill in all placeholders using request.md context and the requirements interview.
   - Write `## Summary` as one sentence combining the lite request's `What` and `Why`
   - Do **not** add a separate `## Goals` section in lite mode — keep the spec compact

   **If the capability already exists** in `.gobuildme/$CANONICAL_DIR/` (e.g., `auth/`, `payment-processing/`):
   - Use the **exact existing capability slug** in `## Capability Area`
   - ACs must only describe what this feature **adds or modifies** — do NOT duplicate existing system spec requirements
   - Prefix delta-ACs with `[ADDS]` for new behavior, `[MODIFIES]` for changed behavior

   **AC Rules**:
   - Every AC MUST have an ID (AC-001, AC-E01, AC-B01) — the spec-semantics engine requires these for traceability
   - Every AC MUST use Given-When-Then format — this is what verification-matrix items derive from
   - Derive ACs only from what's in request.md and the requirements interview — do NOT invent new requirements
   - Include at least: 2+ happy path ACs, 1+ error handling AC, 1+ edge case AC
   - Keep total file ≤50 lines; compact but spec-semantics-compatible
   - `/gbm.lite.plan` will enrich this with API contract and lock ACs once the approach is designed
   - `/gbm.lite.implement` Step 6a generates the archivable capability deltas (`$FEATURE_DIR/<delta_dir_name>/<capability>/spec.md`, with `<delta_dir_name>` from `spec_semantics.delta_dir_name`) — those are what `gobuildme harness spec-archive` processes

### Step 10: Display Completion Summary

```
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
✅ Lite Request Created
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

Branch:     {branch_name}
Request:    {request_file_path}
Mode:       lite (3-5 files, ≤500 LoC)

Estimated scope:
  Files:    {N}
  LoC:      ~{N}

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
📋 Next Steps
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

1. Review request.md - edit if needed
2. Run: /gbm.lite.plan

Lite workflow: request → plan → implement → push (4 commands total)
```

## Step 11: Track Command Complete

Before verifying receipts, write the lite-request skill-selection artifact:
- Bash: `.gobuildme/scripts/bash/write-skill-selection.sh --feature-dir "$FEATURE_DIR" --stage "lite-request" --mode "lite" --signal "discovery_requested=<true|false>" --json`
- PowerShell: `.gobuildme/scripts/powershell/write-skill-selection.ps1 --feature-dir "$FEATURE_DIR" --stage "lite-request" --mode "lite" --signal "discovery_requested=<true|false>" --json`

Before reporting success, verify lite-request receipts:
- Bash: `.gobuildme/scripts/bash/verify-skill-receipts.sh --feature-dir "$FEATURE_DIR" --command "gbm.lite.request" --required-skill "gbm-assumption-extractor" --recommended-skill "gbm-connectors" --require-artifacts-for-ran --json`
- PowerShell: `.gobuildme/scripts/powershell/verify-skill-receipts.ps1 --feature-dir "$FEATURE_DIR" --command "gbm.lite.request" --required-skill "gbm-assumption-extractor" --recommended-skill "gbm-connectors" --require-artifacts-for-ran --json`

If verification fails, fix the missing disposition(s) first. Silent skipping is not valid.

- **CRITICAL**: Use the EXACT `command_id` value you captured in Step 0. Do NOT use a placeholder or fake UUID.
- Prepare results JSON: `{"branch_name": "<branch>", "feature_dir": "<feature_dir>", "estimated_files": <N>, "estimated_loc": <N>, "spec_semantics": true|false}`
- Run `.gobuildme/scripts/bash/post-command-hook.sh --command "gbm.lite.request" --status "success" --command-id "$command_id" --feature-dir "$FEATURE_DIR" --results "$results_json" --quiet`.
- If an error occurred during execution, use `--status "failure"` and add `--error "$error_msg"`.

## Scope Escalation

If during request capture you realize scope is larger than expected:

**Escalate to Full Workflow**:
```
⚠️  Scope appears larger than lite limits (3-5 files, ≤500 LoC)

Recommend switching to full workflow:
  → /gbm.request "{same description}"

Continue with lite anyway? The plan step will validate scope again.
```
