---
description: "End-to-end project review: architecture, conventions, security, tests, and deployment readiness. Updates tasks.md to mark Review phase tasks (RV1-RV4) as complete."
artifacts:
  - path: ".gobuildme/review/<feature>/review-summary.md"
    description: "Concise code review summary with findings, recommendations, and approval decision"
  - path: "$FEATURE_DIR/validation/review-skills.json"
    description: "Machine-readable receipt log for review-skill execution"
  - path: "$FEATURE_DIR/validation/review-skill-selection.json"
    description: "Machine-readable review-stage skill selection contract (always/conditional/reference decisions with reasons)"
  - path: "$FEATURE_DIR/validation/review-checker.json"
    description: "Machine-readable review completion contract: audit decision plus verify-produced governance/spec/freshness results and raw reviewer evidence"
  - path: "$FEATURE_DIR/tasks.md"
    description: "Updated task breakdown with Review phase tasks (RV1-RV4) marked complete"
  - path: ".gobuildme/review/<feature>/review-details.md"
    description: "Full review details: all findings, complete context, code snippets (Tier 2 detail artifact)"
  - path: ".gobuildme/review/<feature>/raw/"
    description: "Per-reviewer raw outputs persisted for traceability when comprehensive cross-check review runs"
  - path: "$FEATURE_DIR/validation/slice-consistency-report.json"
    description: "Slice scope and constitution alignment validation results"
  - path: "$FEATURE_DIR/validation/scope-validation.json"
    description: "Verify-produced scope validation results consumed during review and push readiness"
skills:
  - name: "gbm-quality-review"
    mode_policy: { full: "required", lite: "warn", quickfix: "off" }
  - name: "gbm-security-review"
    mode_policy: { full: "required", lite: "warn", quickfix: "off" }
  - name: "gbm-comprehensive-review"
    mode_policy: { full: "conditional", lite: "off", quickfix: "off" }
    activation: "skill is installed/available in the active environment"
  - name: "gbm-code-simplification"
    mode_policy: { full: "reference", lite: "reference", quickfix: "off" }
  - name: "gbm-visual-design-review"
    mode_policy: { full: "conditional", lite: "conditional", quickfix: "off" }
    activation: "scope contains UI files in active review scope"
  - name: "gbm-codex-review"
    mode_policy: { full: "conditional", lite: "conditional", quickfix: "off" }
    activation: "codex_review.cross_model_review != off AND Codex available"
scripts:
  sh: scripts/bash/comprehensive-review.sh
  ps: scripts/powershell/comprehensive-review.ps1
---

<!-- Workspace overlay: If MODE from preflight context is workspace or monorepo,
     and templates/workspace-partials/review.md exists, include its content. -->
## Output Style Requirements (MANDATORY)

**Review Output**:
- Verdict first: PASS / NEEDS ATTENTION / BLOCKED at top
- 3-5 bullets per category (more only for critical findings)
- Tables for finding lists: severity | file:line | action needed
- No restating what was reviewed - jump to findings

**Finding Format**:
- One-line description with severity prefix
- File path and line number inline
- Action verb (Fix, Add, Remove, Update)
- No explanations of "why this is bad" - link to docs if needed

**Recommendations**:
- Numbered action items only
- One action per item
- No general advice or best practices lectures

**Two-Tier Output Enforcement (Issue #51)**:
- Do NOT paste full code snippets, complete file contents, or verbose analysis to CLI
- Write full findings to: `.gobuildme/review/<feature>/review-details.md`
- CLI shows: top 3 findings per category + "Full details: `<path>`"
- Max 5 items per list; if more → "See `.gobuildme/review/<feature>/review-details.md` for N more"
- Summary artifact (review-summary.md) stays concise; details go to review-details.md
- If `gbm-comprehensive-review` runs, persist each reviewer raw output to `.gobuildme/review/<feature>/raw/<reviewer>.md` and treat `review-details.md` as the cross-check report (severity-first primary section + dimension appendix)

**Persona Context**: Loaded in step 2 with participants support. Multiple personas may be active (driver + participants), and their quality gates are merged.
For complete style guidance, see .gobuildme/templates/_concise-style.md
## Non-Code Artifact Safety (MANDATORY)

- When writing `review-summary.md`, `review-details.md`, raw reviewer notes, or other non-code markdown artifacts, avoid verbatim unsafe call signatures or exploit payload strings.
- Some repos run write-time security hooks on docs as well as code. Describe risks semantically instead, using phrasing like "dynamic code evaluation", "shell-string command execution", "unsanitized HTML rendering", or "unsafe deserialization".
- Do not include literal risky code snippets in these artifacts unless the user explicitly asks for exact tokens.
## Helper Surfaces

- `gobuildme review run --feature-dir "$FEATURE_DIR" --json` is the canonical producer for `validation/review-checker.json`.
- `gobuildme harness schema review-checker --json` is the exact field contract for review-owned payloads.
- `validate-scope-contract.sh`, `validate-constitution-clauses.sh`, `validate-locked-decisions-contract.sh`, and `validate-loc-contract.sh` remain the canonical deterministic validation helpers.
- For repo-local execution, prefer:
  - Bash: `.gobuildme/scripts/bash/gbm-cli.sh review run --feature-dir "$FEATURE_DIR" --json`
  - PowerShell: `.gobuildme/scripts/powershell/gbm-cli.ps1 review run --feature-dir "$FEATURE_DIR" --json`
- Use those helpers instead of hand-refreshing checker heads, raw reviewer outputs, or test-result provenance.
## Carry-Forward Review Check (MANDATORY)

Before approving, read `.gobuildme/config.yaml` -> `workflow_enforcement.carry_forward_review_mode` (default `warn`) and re-review prior outputs: `$FEATURE_DIR/validation/implement-checker.json`, `$FEATURE_DIR/validation/tests-checker.json`, `$FEATURE_DIR/validation/verify-findings.json`, `$FEATURE_DIR/verification/verification-matrix.json`, and unresolved progress notes when present. Treat prior self-review findings, schema warnings, hook errors, and unclosed follow-ups as current review findings until disproven; `block` forbids approval while actionable carry-forward blockers remain, while `warn` surfaces them in the review report.
## Context Load Summary (print at command start)

```json
{
  "command": "/gbm.review",
  "strategy": "full_load",
  "loaded": {
    "artifacts": [
      "constitution",
      "spec.md",
      "plan.md",
      "tasks.md",
      "implement-checker.json",
      "tests-checker.json",
      "policy-validation.json",
      "locked-decisions-validation.json",
      "decisions.md (if present)",
      "dev-environment.md (if present)",
      "scope.json",
      "verification-matrix.json",
      "architecture (if available)"
    ]
  },
  "omitted": ["patterns", "assumptions (consumed by earlier phases)"]
}
```
---
## Step 0: Orientation (MANDATORY — DO THIS FIRST)

Before ANY work, establish context:

```bash
# 1. Resolve repo root (git first, fallback to .gobuildme/manifest.json search)
REPO_ROOT=$(git rev-parse --show-toplevel 2>/dev/null)
if [ -z "$REPO_ROOT" ]; then
  dir="$PWD"
  while [ "$dir" != "/" ]; do
    [ -f "$dir/.gobuildme/manifest.json" ] && REPO_ROOT="$dir" && break
    dir=$(dirname "$dir")
  done
fi
[ -z "$REPO_ROOT" ] && REPO_ROOT="$PWD"
cd "$REPO_ROOT"

# 2. Load context
ls -la "$REPO_ROOT/.gobuildme/specs/" 2>/dev/null || echo "No specs directory yet (run /gbm.request first)"
cat "$FEATURE_DIR/verification/gbm-progress.txt" 2>/dev/null || echo "No progress file yet"
git log --oneline -15 2>/dev/null || echo "Not a git repository"
cat "$FEATURE_DIR/tasks.md" 2>/dev/null | head -100
grep -c "^\- \[ \]" "$FEATURE_DIR/tasks.md" 2>/dev/null || echo "0"
```

**DO NOT proceed** until you understand what was completed, what's next, and any blockers.
- **Progress notes exist**: Resume from previous session. **No notes**: First session — create at end.
---
<!-- DEEP APPENDIX START -->
## Step 0.2: Branch Guard (MANDATORY — Before Any Commits)

Run ONCE at session start — **BLOCKS** if on protected branch (main/master/develop/etc.):

- **Bash**: `.gobuildme/scripts/bash/guard-protected-branch.sh`
- **PowerShell**: `.gobuildme/scripts/powershell/guard-protected-branch.ps1`

**If fails**: Create feature branch (`git checkout -b <feature-name>`) before proceeding.

**Inline usage** (before each commit):
- Bash: `.gobuildme/scripts/bash/guard-protected-branch.sh --quiet || exit 1`
- PowerShell: `.gobuildme/scripts/powershell/guard-protected-branch.ps1 -Quiet; if ($LASTEXITCODE -ne 0) { exit 1 }`
---
## Step 0.3: Architecture Freshness Check (MANDATORY — After Branch Guard)

Run freshness check:
- **Bash**: `.gobuildme/scripts/bash/check-architecture-freshness.sh`
- **PowerShell**: `.gobuildme/scripts/powershell/check-architecture-freshness.ps1`

| Output prefix | Action |
|---|---|
| `CURRENT:<N>` | Proceed silently |
| `STALE:<N>` | Run `/gbm.architecture` before continuing, OR note deferral with justification |
| `UNKNOWN:no_meta_file` | Run `/gbm.architecture` to establish baseline if the repo already has real source files or dependency manifests; otherwise record that the baseline is intentionally deferred for a still-greenfield repo |
| `UNKNOWN:<reason>` | Treat as advisory; note reason and continue |

**If script unavailable**: treat as advisory, continue. Output a one-line summary in review (e.g., "Architecture freshness: CURRENT (3 files changed)").
---
## Step 0.5: Evidence Coverage Check (MANDATORY — After Orientation)

**If `$FEATURE_DIR/verification/verification-matrix.json` does NOT exist**: **BLOCK review**. In full mode this is a required proof-of-truth artifact from `/gbm.tasks`.

**If it exists**, run: `gobuildme harness verify-status <feature> --evidence-check --json`

| Exit code | `evidence_gate` | Action |
|---|---|---|
| 0 (all covered) | any | Continue |
| 2 (uncovered items) | `warn` (default) | List uncovered IDs as advisories; proceed |
| 2 (uncovered items) | `block` | **STOP REVIEW** until evidence added |
| 1 (CLI error) | `warn` | Print error, proceed |
| 1 (CLI error) | `block` | Treat as blocking; investigate |
---
## Step 0.55b: Verify Governance Evidence Check (MANDATORY)

Consume the governance outputs produced by `/gbm.verify`:
- `validation/tests-checker.json`
- `validation/constitution-clause-review.json`
- `validation/constitution-prose-review.json` (when constitution prose review is enabled)
- `validation/runtime-reality.json` (when executable end-state suites were declared)
- `validation/policy-validation.json`
- `validation/locked-decisions-validation.json`
- `validation/locked-decisions-semantic-review.json`
- `validation/ai-slop-validation.json`
- `validation/oss-licensing-validation.json`
- `validation/loc-validation.json`
- `validation/verify-findings.json`

**Interpretation**:
- `constitution_clause_status: passed|warnings` + `policy_verdict: COMPLIANT` or `NEEDS_ATTENTION` + `locked_decisions_status: passed|not_applicable` + `ai_slop_status != failed` + `oss_licensing_status != failed` + `locked_decisions_semantic_status != failed` + `end_state_verification_status: passed` + `verify_findings_status != blocking` + `governance_status: passed` → continue
- `constitution_clause_status: failed` or `policy_verdict: NON_COMPLIANT` or `locked_decisions_status: failed` or `ai_slop_status: failed` or `oss_licensing_status: failed` or `locked_decisions_semantic_status: failed` or `end_state_verification_status: failed` or `verify_findings_status: blocking` or `governance_status: failed` → **BLOCK review**
- If `validation/runtime-reality.json` is missing or any declared executable suite lacks passing runtime proof for the current HEAD, **BLOCK review** and rerun `/gbm.verify`.
- `constitution_prose_status: failed` only blocks when `constitution_prose_review_mode=block`; in `warn` mode it remains advisory verify evidence that review should inspect before approving.

Review may still spot-check constitution/decision drift when findings suggest it, but `/gbm.review` is no longer the authoritative producer of those deterministic governance results.

**If review changes code or tests**:
- Do **not** hand-edit checker heads or freshness fields to match the new commit.
- Re-run the owning upstream phases (`/gbm.implement` and then `/gbm.verify`) so new provenance-bound artifacts are regenerated from the new HEAD before review can complete.
- In autonomous mode, do that reroute in the same turn. Do **not** print `Review Decision: APPROVED`, do **not** ask the user whether to proceed, and do **not** jump straight to `/gbm.push` after review-time code changes.

**If review is BLOCKED**:
- Persist all required `## Review Follow-ups` tasks before leaving the phase.
- In autonomous mode, do **not** stop at `/gbm.review` when the blocker is fixable in-repo.
- Route immediately in this same turn:
  - `/gbm.iterate` when the blocker means request/spec/plan/tasks/scope or locked decisions must change
  - `/gbm.verify` when the blocker is verify-owned evidence/governance drift
  - otherwise `/gbm.implement`, then return through `/gbm.verify` and `/gbm.review`
- Only stop honestly when a true operator-action blocker exists.
---
## Step 0.6: Verify-Owned AI Slop / OSS / Decision Review Consumption

Consume the verify outputs for:
- `ai_slop_status`
- `oss_licensing_status`
- `locked_decisions_semantic_status`
- `loc_constraints_status`
- `verify_findings_status`

Review may spot-check those artifacts and use comprehensive review findings to sharpen judgment, but `/gbm.review` is no longer the first place these checks are produced.
## Step 0.7: Verify Evidence Contract (MANDATORY)

Review is a consumer of verify evidence, not a replacement for it. Treat `/gbm.verify` as the source of truth for end-state verification, scope/governance enforcement, and matrix updates produced during independent verify-phase execution.

Minimum verify checker surface to consume from `validation/tests-checker.json`:

```json
{
  "command": "/gbm.verify",
  "inputs": {
    "implement_checker_sha256": "<sha256>"
  },
  "checks": {
    "scope_validation": "passed|failed|not_applicable",
    "manual_items_auto_passed": false
  },
  "evidence": {
    "local_test_commands": [],
    "matrix_update_mode": "--update-matrix --json"
  }
}
```

- Review MUST treat `manual_items_auto_passed: false` as authoritative. Do **not** auto-mark `verification_method.type = manual` items as passing.
- `local_test_commands` in `tests-checker.json` MUST reflect the exact locally executed verification commands review is approving.
- Preserve exact command spelling for local evidence (for example `uv run --directory backend pytest tests/ -q`). Do **not** rewrite them into a different working-directory variant afterward.
- If verify reports `Command did not emit valid JSON` or `ERROR: verification matrix missing`, review is blocked until `/gbm.verify` is re-run successfully.
- Consume the verify-produced outputs from:
  - `$GBM_ROOT/.gobuildme/scripts/bash/validate-scope-contract.sh`
  - `$GBM_ROOT/.gobuildme/scripts/bash/validate-constitution-clauses.sh`
  - `$GBM_ROOT/.gobuildme/scripts/bash/validate-locked-decisions-contract.sh`
  - `$GBM_ROOT/.gobuildme/scripts/bash/validate-loc-contract.sh`
  - `gobuildme harness spec-validate <feature> --phase tests`
  - `gobuildme harness spec-consistency <feature> --phase tests`
- Consume `validation/runtime-reality.json` as verify-owned proof of executable behavior; review may challenge adequacy, but it must not regenerate runtime truth by hand.
- If scope validation reported not_applicable even though scope.json declares refined scope, treat that as a verify defect and block review until verify is rerun.
- architecture freshness must be CURRENT before /gbm.verify can pass. Run /gbm.architecture, then re-run /gbm.verify.
- If any locked decision or spec constraint explicitly requires screenshot-comparison visual regression, Capturing screenshots or running DOM-only assertions is not sufficient.
- If `post-command-hook.sh` exits non-zero, `/gbm.verify` failed.
- Continuation routing (only after the hook succeeds): continue to `/gbm.push`.
---
## Step 0.55: Slice Scope Consistency Validation (MANDATORY — If scope.json Exists)

**If no `$FEATURE_DIR/scope.json`**: skip.

```bash
if [ -f "$FEATURE_DIR/scope.json" ]; then
    .gobuildme/scripts/bash/validate-slice-consistency.sh --json > /tmp/slice-validation.json 2>&1
    SLICE_STATUS=$?
else
    echo "Scope validation skipped (no scope.json)"; SLICE_STATUS=255
fi
```

| Result | Action |
|---|---|
| SKIP (no scope.json or coarse precision) | Continue — scope tracking not enabled/refined |
| PASS | Continue |
| WARN (non-blocking issues) | Display warnings, continue |
| FAIL (violations found) | **Advisory only** — display violations, suggest updating scope.json or removing out-of-scope changes, continue |

All outcomes are non-blocking; this gate surfaces scope creep for reviewer awareness.
---
## Step 0.6: Verification Status Check (MANDATORY — If Matrix Exists)

**If no verification-matrix.json**: **BLOCK review** and send the flow back to `/gbm.tasks` or `/gbm.verify` to restore the missing proof-of-truth artifact.

```bash
MATRIX_FILE="$FEATURE_DIR/verification/verification-matrix.json"
TOTAL=$(grep -c '"type": "acceptance_criteria"' "$MATRIX_FILE" 2>/dev/null || echo "0")
PASSING=$(grep -c '"passes": true' "$MATRIX_FILE" 2>/dev/null || echo "0")
FAILING=$((TOTAL - PASSING))
echo "Verification Status: $PASSING/$TOTAL ACs verified ($FAILING unverified)"
```

- **ALL VERIFIED**: Proceed.
- **SOME UNVERIFIED**: List unverified ACs. Check `$CONSTITUTION_PATH` for `verification_required_before_review`:
  - `true` (strict): **BLOCK** review
  - `false`/missing (default): **WARN** and continue
- Acceptable reasons for unverified ACs: deferred to future PR, manually tested NFR, infrastructure constraint.
## Step 0.7: Cross-Repo Review Coordination (workspace mode only)

```bash
source ".gobuildme/scripts/bash/common.sh" 2>/dev/null || true
DEPLOYMENT_MODE=$(get_mode 2>/dev/null || echo "single")
```

**Skip** if `$DEPLOYMENT_MODE` is `single` or `monorepo`.

**Workspace mode flow**:
1. Extract `epic_slug` from request.md frontmatter. If empty → skip (not an epic).
2. Locate slice registry at `$GBM_ROOT` or `$WORKSPACE_ROOT` under `.gobuildme/specs/epics/$EPIC_SLUG/slice-registry.yaml`. If not found → warn and skip.
3. Read registry `mode` field. Only proceed if `mode: cross_repo`.
4. **At workspace root** + `cross_repo` → **BLOCK**: review must run from within each repo, not workspace root. List slices requiring review.
5. **Inside a repo** + `cross_repo` → Review normally, plus check:
   - Contract compliance (shared interfaces match epic spec)
   - Breaking changes (exported APIs, event schemas, shared types)
   - Dependency alignment (branch naming `<epic>--<slice_name>`)
   - Sibling awareness (assumptions about sibling slice behavior)
---
<!-- DEEP APPENDIX END -->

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

1. Track command start:
   - Run `.gobuildme/scripts/bash/get-telemetry-context.sh --track-start --command-name "gbm.review" --feature-dir "$FEATURE_DIR" --parameters "$(.gobuildme/scripts/bash/build-telemetry-parameters.sh "$ARGUMENTS")" --quiet` from repo root.
   - **CRITICAL**: Capture the JSON output and extract the `command_id` field. Store this value - you MUST use it in the final step for track-complete.
   - Example: If output is `{"command_id": "abc-123", ...}`, store `command_id = "abc-123"`
   - Initialize error tracking: `script_errors = []`

2. **Load Persona Configuration** (with Participants Support):

   - Read `$FEATURE_DIR/persona.yaml` → extract `feature_persona` (driver) + `participants` list
   - Fallback: `$GBM_ROOT/.gobuildme/config.yaml` → `$WORKSPACE_ROOT/...` → `personas.default_persona`
   - Build `active_personas = [driver] + participants` (participants may be empty)
   - **Merge quality gates**: For each active persona, read `.gobuildme/personas/<id>.yaml` → collect `defaults.quality_gates`. ALL merged gates must pass + standard gates.
   - **Include partials**: For each active persona, include `templates/personas/partials/<id>/review.md` if it exists under `### <Name> Review Criteria`.
   - **Error handling**: Missing participant → skip with warning. Missing driver → fall back to default. No valid personas → standard gates only.

3. **Load Context via Skills Registry** (`$SKILLS_MANIFEST_PATH`, <5KB):
   - **REQUIRED**: `$CONSTITUTION_PATH`, `$FEATURE_DIR/{tasks,plan,spec,request}.md` (load if exist)
   - **ON-DEMAND** (check registry `.exists`): `$FEATURE_DIR/decisions.md`, `.gobuildme/policies/dev-environment.md`, architecture files, `data-model.md`, persona YAML, `.gobuildme/test-results/quality-review.md`, `.docs/implementations/<feature>/implementation-summary.md`, `$FEATURE_DIR/docs/references/`, OSS licensing policy (MANDATORY for AI-generated code)
   - **Architecture**: If codebase exists but no architecture found → **BLOCK** ("Run `/gbm.architecture` first"). Skip for new/empty projects.
   - **SEARCH**: `gobuildme harness search "<query>" --feature <name> --json`
   - **RULE**: Load ONLY what the current task needs.
   - **Locked decision compliance**: Consume `validation/locked-decisions-validation.json` from `/gbm.verify` as the authoritative deterministic result. If findings suggest drift beyond that artifact, block and send work back through `/gbm.implement -> /gbm.verify`.
## Governed Memory Context (memex, optional)

- Load `memex` from either `$SKILLS_DIR/memex/SKILL.md` or `skills/memex/SKILL.md` if present; use it in lookup / inspection mode only.
- Pull review-shaping memory for the current `project` / `project_path`: `reviewer_focus`, `anti_pattern`, `escalation_precedent`, `convention`, `invariant`, and `policy_principle`.
- Use the results to sharpen finding categories and reviewer attention, not to override repo artifacts or current user intent.
- Read `.gobuildme/config.yaml` first and constrain lookup to `project.context.retrieval_scope.memory_namespaces`; do **not** widen scope beyond the namespaces resolved during local bootstrap.
- If bootstrap resolved a personal/solo project, keep memory scope project-local; do **not** infer org/tribe/squad ownership from memory results.
- Ignore unrelated memory entries outside the active retrieval scope or review topic. Summarize only relevant items into review findings.
- In large enterprise contexts, distill memory/policy output to a very short relevant subset for this review. Do **not** dump large rule corpora into review artifacts or the constitution.
- If `$FEATURE_DIR/validation/relevant-context.json` exists, load it as a compact feature-scoped shortlist before broad memory lookup. Use it to focus review attention, but do not treat it as a replacement for the constitution, verify outputs, or current repo evidence.
- `memex` is analysis-only in this command: it MUST NOT create, update, or delete repo files, and it MUST NOT mutate governed memory unless the user explicitly asks.
- Do **not** rewrite `.gobuildme/manifest.json`, `.gobuildme/policies/policies-manifest.yaml`, `.gobuildme/policies/layers/{org,tribe,squad}.md`, or `.gobuildme/memory/project-context.md` in this phase.
- If both skill paths are missing: warn `⚠️  memex skill not found — skipping governed memory lookup` and continue.
- If the memory service is unavailable or unconfigured: note it and continue with local GoBuildMe artifacts only.
## Review Skills (comprehensive, quality, code, security, adversarial)
Run skills against loaded artifacts. All skills are **analysis-only** — MUST NOT create, update, or delete files. The review command persists aggregated findings in review artifacts.

**Skill loading** (try both paths): `$SKILLS_DIR/gbm-comprehensive-review/SKILL.md` or `skills/gbm-comprehensive-review/SKILL.md`, `$SKILLS_DIR/gbm-quality-review/SKILL.md` or `skills/gbm-quality-review/SKILL.md`, `$SKILLS_DIR/gbm-code-review/SKILL.md` or `skills/gbm-code-review/SKILL.md`, `$SKILLS_DIR/gbm-security-review/SKILL.md` or `skills/gbm-security-review/SKILL.md`, `$SKILLS_DIR/gbm-adversarial-review/SKILL.md` or `skills/gbm-adversarial-review/SKILL.md`.

| Skill | Scope | Surfaces | If missing |
|---|---|---|---|
| `gbm-comprehensive-review` | Aggregated internal review outputs + any available external reviewers | Consensus scoring, cross-check synthesis, external reviewer coverage, severity-first merged decision | Full: required when available. Lite: optional. Quickfix: skip. |
| `gbm-quality-review` | All artifacts | Completeness gaps, AC coverage, test traceability | Full: **BLOCK**. Lite: warn. Quickfix: skip. |
| `gbm-code-review` | Implementation files (from scope.json) | Correctness, style, error handling, duplication | Warn and skip |
| `gbm-security-review` | Implementation files | OWASP issues, auth gaps, injection risks (HIGH/CRITICAL) | Full: **BLOCK**. Lite: warn. Quickfix: skip. |
| `gbm-adversarial-review` | Spec ACs + implementation | Edge cases not covered by tests | Warn and skip |

**If missing in full mode**: gbm-quality-review and gbm-security-review skills are required in full mode — BLOCK and emit error if not found. If `gbm-comprehensive-review` is installed in full mode, it is also required. Security review is mandatory because skip-with-warning is not equivalent to review for HIGH/CRITICAL vulnerability detection.

**Comprehensive Review Integration**: If `gbm-comprehensive-review` is present, run it after `gbm-quality-review`, `gbm-code-review`, `gbm-security-review`, and `gbm-adversarial-review`. The comprehensive skill reuses already-produced internal findings and invokes available external plugin reviewers (coderabbit, security-vulnerability-scanner, etc.) via the Skill tool. If external reviewer plugins are unavailable, it marks them `SKIPPED` and continues — missing external tools never block `/gbm.review` on their own. The comprehensive skill returns normalized findings, consensus scores, and a merged gate decision; `/gbm.review` persists the raw outputs to `.gobuildme/review/<feature>/raw/<reviewer>.md`. Persist raw outputs only for reviewers that actually ran; do **not** invent placeholder raw files for optional reviewers that were skipped.

**Quality Review Integration**: Check `.gobuildme/test-results/quality-review.md` and `.gobuildme/test-results/quality-review.txt` for prior test execution results. If `quality_review_passed=true`, integrate findings into review. If failed, require fixes; if missing, suggest `/gbm.verify`.
## Codex Dispatch and Conditional Review Skills

**Codex Review Dispatch** (conditional: when `codex_review.cross_model_review != off` in config.yaml):
If Codex review is enabled, `gbm-comprehensive-review` dispatches `gbm-codex-review` as part of its Tier 1 reviewer roster. The adapter invokes `codex:adversarial-review` internally, saves canonical JSON at `validation/codex-review.json`, and renders markdown at `.gobuildme/review/<feature>/raw/codex-review.md`. There is one Codex invocation, one JSON artifact, one rendered markdown, and one consensus input. The comprehensive skill consumes the rendered markdown like any other raw reviewer output.

**`gbm-code-simplification`** (reference): Available for consultation during review. Load via `Skill` tool (name: `gbm-code-simplification`) or from `$SKILLS_DIR/gbm-code-simplification/SKILL.md` / `skills/gbm-code-simplification/SKILL.md` when the review surfaces over-engineered code, unnecessary abstractions, or complexity that could be reduced. This is analysis-only guidance, not a gate.

**`gbm-visual-design-review`** (conditional: UI files in active scope): If the review scope includes UI files, load `gbm-visual-design-review` via the `Skill` tool (name: `gbm-visual-design-review`) or from `$SKILLS_DIR/gbm-visual-design-review/SKILL.md` / `skills/gbm-visual-design-review/SKILL.md`. Checks implemented UI quality: hierarchy/composition, typography consistency, spacing-system discipline, color coherence, interaction-state completeness, and UI-specific AI-slop patterns. If no UI files are in scope, skip.
## Review Skill Receipts (MANDATORY)

- Before verifying receipts, write the review skill-selection artifact:
  - `.gobuildme/scripts/bash/write-skill-selection.sh --feature-dir "$FEATURE_DIR" --stage "review" --mode "full" --json`
- PowerShell:
  - `.gobuildme/scripts/powershell/write-skill-selection.ps1 --feature-dir "$FEATURE_DIR" --stage "review" --mode "full" --json`
- Persist review-skill execution to `$FEATURE_DIR/validation/review-skills.json` as the skills run. Do **not** wait until the end of the command.
- Use `.gobuildme/scripts/bash/write-skill-receipt.sh` (or PowerShell twin) for every executed / skipped review skill.
- After writing `review-skill-selection.json`, inspect it and write receipts for every selected conditional skill, not just the always-on internal reviewers.
- Required in full mode:
  - `gbm-quality-review`
  - `gbm-security-review`
- Recommended:
  - `memex`
  - `gbm-code-review`
  - `gbm-adversarial-review`
  - `gbm-click-path-audit`
  - `gbm-comprehensive-review` unless it is available in full mode, in which case treat it as required and record `status=ran`
- When a review skill runs, include at least one `--artifact` path:
  - `gbm-quality-review` → `--artifact ".gobuildme/test-results/quality-review.md"`
  - `gbm-security-review` / `gbm-code-review` / `gbm-adversarial-review` → `--artifact ".gobuildme/review/<feature>/raw/<skill>.md"`
  - `gbm-comprehensive-review` → `--artifact ".gobuildme/review/<feature>/review-details.md"` and the generated raw reviewer files
- After receipts are written, verify them:
  - `.gobuildme/scripts/bash/verify-skill-receipts.sh --feature-dir "$FEATURE_DIR" --command "gbm.review" --required-skill "gbm-quality-review" --required-skill "gbm-security-review" --recommended-skill "memex" --recommended-skill "gbm-code-review" --recommended-skill "gbm-adversarial-review" --recommended-skill "gbm-comprehensive-review" --recommended-skill "gbm-click-path-audit" --require-artifacts-for-ran`
## Review Checker (MANDATORY)

Before reporting completion, write `$FEATURE_DIR/validation/review-checker.json` with the shared checker writer. Do **not** hand-author the JSON when the helper is available.

Preferred command:

```bash
.gobuildme/scripts/bash/gbm-cli.sh review run \
  --feature-dir "$FEATURE_DIR" \
  --command-name "/gbm.review" \
  [--review-decision "APPROVED|BLOCKED"] \
  [--phase-outcome "clean_pass|pass_with_warnings|blocked"] \
  [--comprehensive-review-available true|false] \
  [--comprehensive-review-ran true|false] \
  [--raw-output "raw/gbm-quality-review.md"] \
  [--raw-output "raw/gbm-code-review.md"] \
  [--raw-output "raw/gbm-security-review.md"] \
  [--raw-output "raw/gbm-adversarial-review.md"]
```

The helper computes input hashes, mirrors verify-owned governance fields from `tests-checker.json`, records the current review-summary/detail hashes, and writes `validation/review-checker.json`.

Canonical checker contract:
- Inspect the exact schema with `gobuildme harness schema review-checker --json`.
- `gobuildme review run` owns `command`, `status`, `git.head_commit`, and all `inputs.*_sha256` values.
- Minimal shape reminder:
  ```json
  {"status": "completed", "head_commit": "<git-sha>", "tests_checker_sha256": "<sha256>", "policy_json_parsed": true, "architecture_freshness": "CURRENT:<n>|STALE:<n>|UNKNOWN:<reason>|not_applicable", "comprehensive_review_available": true}
  ```
- The review payload only needs the review-owned fields:
  - `review_decision`, `phase_outcome`
  - `comprehensive_review_available`, `comprehensive_review_ran`
  - `evidence.raw_outputs`
- All governance mirror fields (for example `policy_verdict`, `policy_json_parsed`, `architecture_freshness`, `constitution_clause_status`, `end_state_verification_status`, `locked_decisions_status`, `locked_decisions_semantic_status`, `ai_slop_status`, `oss_licensing_status`, `loc_constraints_status`, `verify_findings_status`, `governance_status`) are derived from the current `validation/tests-checker.json`.
- The evidence bundle must include `review-summary.md`, `review-details.md`, `review-summary_sha256`, `review_details_sha256`, `validation/review-skills.json`, and every raw reviewer artifact that actually ran.

- `git.head_commit` MUST match the exact HEAD reviewed in this run.
- `inputs.tests_checker_sha256` MUST hash the current `validation/tests-checker.json`.
- `inputs.spec_sha256` MUST hash the current `spec.md`.
- `inputs.verification_matrix_sha256` MUST hash the current `verification/verification-matrix.json`.
- `inputs.review_summary_inputs_sha256` MUST hash the exact tuple `{spec_sha256, verification_matrix_sha256, tests_checker_sha256}` used to derive the rendered summary.
- `constitution_clause_status`, `constitution_clause_counts`, `constitution_prose_status`, `constitution_prose_counts`, `end_state_verification_status`, `end_state_verification_counts`, `policy_verdict`, `policy_json_parsed`, `locked_decisions_status`, `locked_decisions_semantic_status`, `ai_slop_status`, `oss_licensing_status`, `loc_constraints_status`, `verify_findings_status`, and `governance_status` MUST mirror the current `validation/tests-checker.json`.
- `evidence.review_summary_sha256` and `evidence.review_details_sha256` MUST match the current rendered review artifacts.
- If `policy_verdict` is `NON_COMPLIANT` or `governance_status` is `failed`, `review_decision` MUST be `BLOCKED`.
- If `end_state_verification_status` is `failed`, `review_decision` MUST be `BLOCKED`.
- If `constitution_clause_status` is `failed`, `review_decision` MUST be `BLOCKED`.
- If `constitution_prose_review_mode=block` and `constitution_prose_status` is `failed`, `review_decision` MUST be `BLOCKED`.
- `phase_outcome=clean_pass` means all required review/governance signals were clean.
- `phase_outcome=pass_with_warnings` means review approved the feature but retained non-blocking concerns such as `policy_verdict=NEEDS_ATTENTION` or `architecture_freshness=STALE|UNKNOWN`.
- `phase_outcome=blocked` means review did not actually pass and the checker must not be emitted as a successful completion artifact.
- If `gbm-comprehensive-review` is available in full mode, `comprehensive_review_ran` MUST be `true`.
- `evidence.raw_outputs` must include every raw reviewer artifact that actually ran during the comprehensive review. Optional reviewers that were skipped do not need placeholder raw files.
- Eligible external reviewers dispatched by `gbm-comprehensive-review` continue to run alongside the GoBuildMe skill roster; this example lists the typical internal reviewer set only.
- Do **not** approve review when architecture freshness or spec-semantics gates were skipped without recording an explicit `not_applicable` outcome.
- Do **not** reuse a stale `review-summary.md` or `review-details.md` from an older HEAD or older matrix/spec tuple. If any of those inputs changed, rerender the review artifacts before review can complete.
### In-Place Fix vs Bounce-Back

- Tiny non-behavioral fixes discovered during review may be corrected in place: formatting-only cleanup, comment-only cleanup, or strictly local renames that do **not** change behavior, contracts, or checker provenance.
- Do **not** make code changes beyond those trivial cases inside `/gbm.review`.
- Do **not** hand-edit `review-checker.json`, `tests-checker.json`, raw reviewer outputs, or `.gobuildme/test-results/**` to make the current HEAD look reviewed. Never "sync checker provenance" by editing upstream artifacts after review-time code changes; rerun the owning upstream phases instead.
- Any change affecting behavior, interfaces, data contracts, test evidence, checker inputs, or the reviewed commit must send the flow back through `/gbm.implement` → `/gbm.verify` → `/gbm.review`.

4. Perform end-to-end project review. Execute {SCRIPT} to systematically check all project aspects:
## Architecture-Aware Review Categories
<!-- DEEP APPENDIX START -->
5. **Architecture & Structure Compliance**
   - Global/feature architecture alignment and pattern adherence
   - Technology stack consistency with documented stack
   - Locked feature decisions still honored by implementation, tooling, and layout choices
   - Security architecture compliance
   - Integration point and architectural boundary validation
   - Constitutional compliance and anti-pattern detection
   - Coupling analysis (respect forbidden couplings, maintain loose coupling)

6. **Code Quality & Conventions**
   - Format validation (non-mutating), linting, style guide, type checking
   - **Reuse-First Compliance**: Flag new utilities duplicating existing functionality, patterns diverging from `grounding-context.md` without justification, duplicated logic across modules/repos

7. **Testing & Coverage**
   - Test suite execution, coverage analysis, gap identification
   - **Quality Review Integration**: Check `.gobuildme/test-results/quality-review.md` — if failed, require fixes; if missing, suggest `/gbm.verify`
   - AC validation: all ACs have tests, 100% AC traceability
   - **TDD Guardrail** (full workflow only, skip if `tdd_mode: off`):
     ```bash
     .gobuildme/scripts/bash/validate-tdd-guardrails.sh --phase review
     # PowerShell: .gobuildme/scripts/powershell/validate-tdd-guardrails.ps1 -Phase review
     ```
     `PASS`/`SKIP` → continue | `WARN` → capture justification | `BLOCK` → fail review
     Single source of truth requirement: do not add template-local heuristics after the shared validator.

8. **Security & Compliance**
   - Vulnerability scanning, dependency audit, secrets detection
   - **OSS Licensing**: consume `validation/oss-licensing-validation.json` from `/gbm.verify` as the authoritative verify-time dependency-policy review, then spot-check any suspicious entries before approving.

9. **CI/CD & Deployment**
   - Branch status, merge readiness, CI workflow validation, build/deployment checks
   - DevSpace sanity (optional): if `devspace.yml|yaml` exists, run `devspace print config` to validate; do not mutate config.

10. **Documentation & Maintenance**
    - Documentation completeness, code comments, changelog/version consistency

11. **Research Quality Assessment** (if `$FEATURE_DIR/research/` exists)
    - Load `fact-check-report.md` if present; report quality score (A/B/C/D), source authority, citation quality
    - Advisory only (non-blocking). If no fact-check results, suggest `/gbm.fact-check`.

12. **Lines of Code (LoC) Analysis** (if `loc_constraints.enabled: true` in constitution)
    - Consume `validation/loc-validation.json` from `/gbm.verify` — LoC remains advisory-only in this redesigned flow
    - If limits exceeded, suggest splitting into smaller PRs. Do not recompute LoC here unless the verify artifact is missing or suspect.

13. **Product-Risk Verification** (WARNING severity, advisory only — N/A in spec = accepted)
    - [ ] Failure states match spec (not blank/crashing)
    - [ ] Misuse paths handled (empty input, duplicates, rapid retries)
    - [ ] Data isolation (user A cannot see user B's data)
    - [ ] Secrets/logging (nothing sensitive committed/logged/exposed)
    - [ ] Scale assumptions match spec (pagination, rate limits, resource caps)
    - [ ] Escalation for high-risk domains (payments, medical, children's data)
<!-- DEEP APPENDIX END -->
## Review Output

Generates: executive summary (health score), category findings (severity-tagged), remediation plan, blocking issues, maintainability recommendations.

**Quality Gates per category**: 🟢 Pass | 🟡 Warning (non-blocking) | 🔴 Fail (must resolve). Review fails if any category shows 🔴.

<!-- DEEP APPENDIX START -->
## Task Completion Validation (MANDATORY)

Load `$FEATURE_DIR/tasks.md`. Count total/completed (`[x]`)/incomplete (`[ ]`) tasks.

- 🟢 **PASS** (all `[x]`): Proceed with review.
- 🔴 **FAIL** (any `[ ]`): **BLOCK**. List incomplete tasks, suggest `/gbm.implement`. Output: "Review blocked: X tasks incomplete."

Report: `Task Completion Status: Total X | Completed Y | Incomplete Z | Status: PASS/FAIL`
## Implementation Documentation Validation (MANDATORY)

Verify `.docs/implementations/<feature>/implementation-summary.md` exists and is complete (not placeholders).

**Documentation checklist** (mark `[x]` only when verified):
- [ ] Request summary (ticket refs, stakeholders)
- [ ] Implementation scope (what was/wasn't implemented)
- [ ] Design decisions (architectural/technical choices)
- [ ] Architecture impact
- [ ] Files changed (created/modified/deleted)
- [ ] Testing approach (strategy + actual coverage)
- [ ] Dependencies (new/updated with versions)
- [ ] Configuration (env vars, config changes)
- [ ] Deployment notes (migration steps, verification)
- [ ] Known issues (limitations, tech debt)

**Quality gates**: 🔴 Missing doc or empty sections → must create/complete. 🟡 Incomplete deployment notes, missing ticket refs, missing cross-references → should address.
<!-- DEEP APPENDIX END -->

5. **Mark Review Phase Tasks Complete** (MANDATORY):
   Mark RV1-RV4 as `[x]` in `$FEATURE_DIR/tasks.md` (RV1: architecture compliance, RV2: requirements coverage, RV3: code quality, RV4: documentation completeness). Report: "Marked X Review tasks complete."

6. **Review Follow-ups Persistence** (MANDATORY when verdict is BLOCKED):
   Write all `CRITICAL`/`HIGH` findings to `$FEATURE_DIR/tasks.md` under `## Review Follow-ups` using format: `[ ] [AI-Review][<SEVERITY>] <finding summary>`. Do NOT write follow-up tasks when verdict is APPROVED or NEEDS ATTENTION.
<!-- DEEP APPENDIX START -->
## Persona-Aware Review Focus Areas

**Detecting Persona** (always do this):
1. Read: `$GBM_ROOT/.gobuildme/config.yaml` → check `personas.default_persona` field (repo-level first)
2. If not found, read: `$WORKSPACE_ROOT/.gobuildme/config.yaml` → check `personas.default_persona` field (workspace fallback)
3. Store the value in variable: `$CURRENT_PERSONA`
4. If neither file exists or field not set → `$CURRENT_PERSONA = null`

**All Personas - Recommended First Step**:
- **Review Quality Gates**: Assess whether all quality gates passed (architecture, code quality, testing, security, documentation). If any gates failed, address issues before proceeding.

**Standard Next Step** (for most personas):
- **If quality gates PASS**: Run `/gbm.push` to create pull request
- **If quality gates FAIL**: Return to `/gbm.implement` to address review findings

**Persona-Specific Review Focus Areas**:

**architect**: Ensure all architectural boundary violations are resolved · Verify non-functional requirements (NFRs) are met and validated · Confirm architectural patterns are consistently applied · Validate ADRs reflect actual implementation · Review architecture compliance report for residual risks

**backend_engineer**: Resolve API contract violations or inconsistencies · Address performance budget issues or latency concerns · Fix data model or migration safety issues · Ensure observability (metrics, logs, traces) is properly instrumented · Verify error handling patterns are complete and consistent

**frontend_engineer**: Address accessibility (WCAG 2.1 AA) violations or gaps · Fix performance budget failures (LCP, FID, CLS thresholds) · Resolve UX flow issues or incomplete state handling · Ensure responsive behavior works across all required breakpoints · Verify browser compatibility and cross-browser testing results

**fullstack_engineer**: Resolve API/UI integration issues or contract mismatches · Address end-to-end performance concerns (API latency + UI rendering) · Fix data model changes that impact UI behavior or state synchronization · Ensure error boundaries properly handle API errors in UI · Verify observability spans both frontend and backend layers

**qa_engineer**: Address acceptance criteria (AC) coverage gaps or missing tests · Fix failing tests or flaky test issues · Resolve test quality issues (incomplete TODOs, poor patterns, missing assertions) · Ensure non-functional tests (performance, security, load) are complete · Verify AC traceability matrix shows 100% coverage before pushing

**Exception**: If test gaps remain, return to `/gbm.verify` instead of `/gbm.implement`

**data_engineer**: Resolve data contract violations or schema drift issues · Address data quality rule failures or validation gaps · Fix freshness/latency SLA issues identified in monitoring · Ensure backfill/reprocessing strategy is safe and idempotent · Verify lineage, metadata, and runbooks are complete and accurate

**data_scientist**: Address statistical validity concerns or experimental design flaws · Resolve metric definition inconsistencies or calculation errors · Fix reproducibility issues (missing seeds, data snapshots, environment specs) · Ensure hypothesis testing results are properly documented with uncertainty · Verify bias considerations and caveats are clearly communicated

**Exception**: If methodology issues found, return to `/gbm.analyze` instead of `/gbm.implement`

**ml_engineer**: Resolve training/serving skew or feature parity issues · Address offline/online evaluation metric regressions · Fix model reproducibility issues (missing lineage, versions, artifacts) · Ensure drift/skew monitoring and alerting is properly configured · Verify rollback and canary deployment strategy is safe and tested

**sre**: Resolve CI/CD pipeline failures or environment drift issues · Address missing or incomplete runbooks and on-call documentation · Fix SLO/alert configuration issues or noisy/absent alerts · Ensure rollout/rollback procedures are safe and tested · Verify capacity planning and resource estimates are accurate

**security_compliance**: Resolve security vulnerabilities or dependency audit failures · Address secrets detection issues or sensitive data leaks · Fix authentication/authorization gaps or access control issues · Ensure threat model reflects actual implementation and controls · Verify compliance mapping and residual risk documentation is complete

**product_manager**: Ensure implementation matches acceptance criteria and user stories · Verify success metrics and measurement approach are ready for production · Confirm business requirements and constraints are fully addressed · Review risk assessment and ensure mitigation strategies are in place · Validate stakeholder sign-off is obtained before pushing to production

**Exception**: If scope issues found, return to `/gbm.specify` instead of `/gbm.implement`

**maintainer**: Resolve CI failures, flaky tests, or build issues before merge · Ensure release notes, version bumps, and changelog are complete · Address code quality issues (linting, formatting, type checking) · Verify ownership metadata (CODEOWNERS, issue labels) is updated · Confirm PR checklist items are satisfied and reviewers are assigned

**No persona set** ($CURRENT_PERSONA = null):
- Suggested: Run `/gbm.persona` first to set your role and get personalized guidance
- Default: Follow the standard next step above
<!-- DEEP APPENDIX END -->

$ARGUMENTS

- **CRITICAL**: Use the EXACT `command_id` value you captured in step 1. Do NOT use a placeholder or fake UUID.
18. Track command complete and trigger auto-upload:
    - Prepare results JSON per schema `docs/technical/telemetry-schemas.md#gbm-review` (include error details if command failed)
    - Run `.gobuildme/scripts/bash/post-command-hook.sh --command "gbm.review" --status "success|failure" --command-id "$command_id" --feature-dir "$FEATURE_DIR" --results "$results_json" --quiet` (add `--error "$error_msg"` if failures occurred)
    - This handles both telemetry tracking AND automatic spec upload (if enabled in config.yaml)
    - If track-complete fails with "Command ID not found", you used the wrong command_id. Go back and check step 1 output.
    - If `post-command-hook.sh` exits non-zero, `/gbm.review` failed. Do **not** print `Review Decision: APPROVED` or any success summary after that point.
## Capture Lessons Learned (Optional - High-Impact Features Only)

**Skip** for routine implementations, trivial fixes, standard CRUD. **Capture** (max 3, HIGH/MEDIUM only) for: significant estimate variance, reusable pattern/anti-pattern discovery, important architectural decisions, implementation-affecting edge cases.

```bash
source .gobuildme/scripts/bash/common.sh
LESSONS_PATH=$(get_lessons_learned_path || true)
# If missing, create from template in first architecture dir
if [[ -z "$LESSONS_PATH" ]] || [[ ! -f "$LESSONS_PATH" ]]; then
    FIRST_ARCH_DIR=$(get_architecture_dirs | head -1)
    [[ -z "$FIRST_ARCH_DIR" ]] && FIRST_ARCH_DIR="$(get_gobuildme_root)/.gobuildme/docs/technical/architecture" && mkdir -p "$FIRST_ARCH_DIR"
    LESSONS_PATH="$FIRST_ARCH_DIR/lessons-learned.md"
    [[ ! -f "$LESSONS_PATH" ]] && cp .gobuildme/templates/lessons-learned-template.md "$LESSONS_PATH"
fi
```

Append using table format: Date | Feature | Phase (review) | Type (Pattern/Anti-Pattern/Complexity/Decision) | What Happened | Impact | Evidence | Recommendation | Promote? | Status.

**Non-blocking**: If capture fails, continue.
## Spec Consistency Gate (Spec Semantics)

1. Run `gobuildme harness spec-consistency <feature> --phase review` — verify spec.md ACs and delta requirements are consistent (presence check + capability-mention heuristic).
2. Run `gobuildme harness spec-validate <feature> --phase review` — verify no delta format ERRORs (uses review-phase mode override).
3. The `--phase review` flag is passed to both commands — it ensures `phase_overrides.review` is honored (falls back to `spec_semantics.mode`, then `"warn"`).
4. In `block` mode, failures here **prevent review completion** — resolve all issues before proceeding.
5. In `warn` mode, show warnings but allow review to continue.
## Persona-Aware Continuation

<!-- Persona already detected in "Persona-Aware Review Focus Areas" above — reuse $CURRENT_PERSONA -->

**Pre-check**: All review checklists completed, no blocking issues, documentation updated.

Read `.gobuildme/config.yaml` and inspect `harness.execution_mode` before presenting final routing guidance.

**Autonomous mode**:
- Continue directly to `/gbm.push` in the same turn when review passed and no true blocker class or gate failure exists.
- Do **not** ask the user to run `/gbm.push` manually when it is already the mandatory continuation.
- If the next phase command text is not already loaded by the host, load it yourself from the generated command pack or `.gobuildme/templates/commands/<next>.md` and execute it immediately in this same turn.
- Do **not** claim `/gbm.push` "requires its own invocation", is "too large to continue inline", should wait for a "fresh session", or should stop at a "phase boundary" when no true blocker class or gate failure exists.
- If you stopped incorrectly and the user later says `continue`, resume from the canonical next phase; do **not** rerun `/gbm.review` unless the review artifacts are actually invalid and must be rebuilt.
- If review introduced any code or test changes, `/gbm.push` is **not** the mandatory continuation. The mandatory continuation is back through `/gbm.implement` and `/gbm.verify` first.
- Do **not** end with human-mode phrasing such as `Next (human-in-the-loop ...)`, `Run /gbm.push when ready`, `Would you like me to continue`, or any `when ready` wording in this mode.

**Human-in-the-loop mode**:
- **Next Command**: `/gbm.push` (all personas). Focus varies — see `.gobuildme/templates/reference/persona-next-steps.md`.

If `$CURRENT_PERSONA = null`: suggest `/gbm.persona` first, default to `/gbm.push`.
## Final Review Wrap-Up (MANDATORY)

- In autonomous mode, report the continuation path briefly and continue; do **not** turn `/gbm.push` into a user prompt when no blocker exists.
- In human-in-the-loop mode, remind the operator that running the next command counts as approval + responsibility acceptance.
- Keep state clean before stopping: no undocumented findings, no stale review artifacts, no outdated progress notes.
- Update `$FEATURE_DIR/verification/gbm-progress.txt` with the Review session entry and, when available, write:
  ```bash
  gobuildme harness progress-checkpoint <feature> \
    --command-name gbm.review --next-command gbm.push --persona <persona>
  ```
- Optional: after RV1-RV4 are complete, `/gbm.upload-spec` may publish the spec directory for centralized analysis.
- If review is not ready, use `/gbm.iterate` for scope changes; otherwise address findings and rerun `/gbm.implement` or `/gbm.verify` before returning to `/gbm.review`. In autonomous mode, do that reroute immediately in the same turn instead of stopping at the review boundary.
## Terminal Review Decision Contract (MANDATORY)

Always emit:

```
Review Decision: APPROVED | BLOCKED
```

- `APPROVED`: no blocking CRITICAL/HIGH findings remain.
- `BLOCKED`: one or more blocking CRITICAL/HIGH findings remain.
