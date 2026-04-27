---
description: "Validate spec, plan, and implementation against the effective constitution's principles and policies"
scripts:
  sh: gobuildme policies validate --json
  ps: gobuildme policies validate --json
artifacts:
  - path: "(console output)"
    description: "Policy compliance report with per-principle status"
---

## Output Style Requirements (MANDATORY)

- Compact table output: principle | status | evidence
- One-line per principle, no prose
- Summary line at bottom with pass/warn/fail counts

## Step 0: Track Command Start

1. Track command start:
   - Run `.gobuildme/scripts/bash/get-telemetry-context.sh --track-start --command-name "gbm.validate-policies" --quiet` from repo root.
   - **CRITICAL**: Capture the JSON output and extract the `command_id` field.
   - Initialize error tracking: `script_errors = []`

## Step 1: Load Constitution and Extract Principles

1. **Load the effective constitution** via `get_constitution_path()` (helper resolves policies/ first, memory/ fallback)
2. **Extract all PRINCIPLE tags** with their metadata:
   - `<!-- PRINCIPLE: principle-id -->` — the principle identifier
   - `<!-- enforcement: block|warn|inform -->` — severity level
   - `<!-- applies_to: all|full|full,lite -->` — which modes this applies to
   - `<!-- evidence_required: true|false -->` — whether evidence is needed
   - `<!-- layer: org|tribe|squad|project -->` — origin layer
3. **Determine current workflow mode** from `$FEATURE_DIR/mode.yaml` (full/lite/quickfix). Default to full if not set.
4. **Filter principles by mode**: Only check principles where `applies_to` includes the current mode. Skip principles that don't apply to this mode.

## Step 2: Load Feature Artifacts

Load the following artifacts (skip any that don't exist):

1. `$FEATURE_DIR/spec.md` — check for `## Constitution Alignment` section
2. `$FEATURE_DIR/plan.md` — check for `## Constitution Alignment` section
3. `$FEATURE_DIR/tasks.md` — check for principle-related tasks
4. `$FEATURE_DIR/verification/verification-matrix.json` — check for evidence per principle

## Step 3: Per-Principle Compliance Check

For each applicable principle, run these checks:

### 3a. Traceability Check (all principles)

Is this principle **referenced** in the feature artifacts?

- Check `## Constitution Alignment` section in spec.md for this principle ID
- Check `## Constitution Alignment` section in plan.md for this principle ID
- If referenced: PASS. If not referenced and not marked `N/A <principle-id>`: WARN or FAIL based on enforcement level.

### 3b. Evidence Check — Passive Mode (default)

Does the verification matrix already have evidence for this principle?

- Search `verification-matrix.json` for verification items whose description or `checklist_refs` reference this principle ID
- If evidence exists with `passes: true`: PASS
- If no evidence: WARN or FAIL based on enforcement level

### 3b-active. Active Verification Mode (`--active` flag)

**Note**: `--active` is a marker flag. The CLI produces the same `results[]` structure regardless of this flag. Active verification is **agent-driven** — YOU (the AI agent) perform codebase-level checks using your tools and include your findings in the report output.

When `--active` is set, **do NOT trust existing evidence in the verification matrix**. You MUST verify each principle yourself using your tools.

For each applicable principle:

1. **Read the principle's full text** from the constitution — understand what it requires
2. **Use your tools to verify compliance against the actual codebase**:
   - Use `Grep` to search for patterns that comply with or violate the principle
   - Use `Glob` to find relevant files by pattern
   - Use `Read` to inspect specific files for compliance
   - Use `Bash` to run commands that produce evidence (e.g., run tests, check file counts, verify configurations)
   - Check feature artifacts (spec, plan, tasks) for principle references and compliance documentation
3. **Apply your judgment** — you understand the principle's intent and the codebase. Decide whether the implementation genuinely satisfies the principle, not just whether a keyword appears.
4. **Record findings** with specific `file:line` evidence for every compliance issue or confirmation
5. **Update verification matrix** with structured evidence for each finding

**Rules for active verification**:
- Do NOT just grep for keywords — read and reason about the code
- If a principle says "no hardcoded secrets," actually look for hardcoded values, not just check if someone wrote "passes: true"
- If a principle says "tests required," verify tests exist AND cover the changed code, not just that a tests/ directory exists
- If you find a violation, report the exact file, line, and what's wrong
- If you find compliance, report what you checked and why it passes

**Active mode agent output**: Include findings inline in your report for each principle:

```
| # | Principle | Status | Findings |
|---|-----------|--------|----------|
| 1 | security-requirements | WARN | src/config.py:42 — hardcoded API endpoint; src/auth/handler.py:15 — non-constant-time comparison |
```

### 3c. Passive Spot Check (default mode, blocking principles only)

In **passive mode** (no `--active` flag), the CLI's Python validator runs deterministic traceability and evidence checks. No agent tools needed.

In **active mode**, step 3b-active adds agent-driven codebase verification on top of the CLI checks.

### 3d. Mode-Aware Severity

| `enforcement` | Missing traceability | Missing evidence | Implementation concern |
|---|---|---|---|
| `block` | FAIL | FAIL | FAIL |
| `warn` | WARN | WARN | WARN |
| `inform` | INFO | INFO | INFO |

**Lite mode**: All severities capped at WARN (advisory only), regardless of enforcement level.
**Quickfix mode**: Skip entirely — quickfix doesn't check policies.

## Step 4: Output Report

```
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Policy Compliance Report
Mode: {full|lite}  |  Principles: {N applicable} / {N total}
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

| # | Principle | Layer | Enforcement | Traced | Evidence | Status |
|---|-----------|-------|-------------|--------|----------|--------|
| 1 | security-requirements | org | block | ✓ | ✓ | PASS |
| 2 | test-first | project | warn | ✓ | — | PASS |
| 3 | pr-slicing-rules | org | warn | ✗ | — | WARN |
| 4 | locale-compliance | project | warn | N/A | — | SKIP |

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Summary: {pass} PASS  |  {warn} WARN  |  {fail} FAIL  |  {skip} SKIP
Verdict: {COMPLIANT | NEEDS_ATTENTION | NON_COMPLIANT}
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
```

**Verdict rules**:
- `COMPLIANT`: 0 FAIL, 0 WARN
- `NEEDS_ATTENTION`: 0 FAIL, 1+ WARN
- `NON_COMPLIANT`: 1+ FAIL

**Lite mode**: Verdict is always `COMPLIANT` or `NEEDS_ATTENTION` (never `NON_COMPLIANT` — advisory only).

## Step 5: Track Command Complete

- Prepare results JSON: `{"principles_checked": N, "pass": N, "warn": N, "fail": N, "skip": N, "verdict": "..."}`
- Run `.gobuildme/scripts/bash/post-command-hook.sh --command "gbm.validate-policies" --status "success" --command-id "$command_id" --results "$results_json" --quiet` from repo root.

## When to Use

- **Before `/gbm.review`**: Catch policy gaps early
- **Before `/gbm.push`**: Final policy compliance check
- **After `/gbm.iterate`**: Verify scope changes didn't break policy compliance
- **Standalone**: Audit any feature against the constitution

## Filtering Examples

```bash
# Check all policies against all artifacts
gobuildme policies validate

# Check only org-level policies
gobuildme policies validate --layer org

# Check only security policies against the spec
gobuildme policies validate --area security --stage spec

# Check data/architecture policies against the plan
gobuildme policies validate --area data --stage plan
gobuildme policies validate --area architecture --stage plan

# Check project-level policies only (your custom principles)
gobuildme policies validate --layer project

# JSON output for machine consumption
gobuildme policies validate --json

# Check a specific feature (not current branch)
gobuildme policies validate --feature user-auth
```

**Available areas**: `security`, `architecture`, `data`, `testing`, `compliance`, `engineering`, `reliability`, `i18n`, `ui`, `general`
**Available stages**: `spec`, `plan`, `tasks`, `code`, `review`, `all`
**Available layers**: `org`, `tribe`, `squad`, `project`

## Integration with Other Commands

- `/gbm.review` can invoke this as a pre-review check (advisory)
- `/gbm.push` / `ready-to-push.sh` can invoke this as a push gate (future — when enforcement is configured)
- The three-way integration plan's `gbm-stage-checklists` skill will build on this foundation
