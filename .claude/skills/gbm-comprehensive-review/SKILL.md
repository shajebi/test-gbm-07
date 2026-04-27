---
name: gbm-comprehensive-review
description: >
  Cross-check review orchestrator for GoBuildMe projects. Dispatches
  internal GBM review skills (gbm-code-review, gbm-security-review,
  gbm-adversarial-review, gbm-quality-review, gbm-click-path-audit) as
  subagents and invokes external plugin reviewers (coderabbit:review,
  security-vulnerability-scanner, code-quality-analyzer, code-review:code-review,
  pr-review-toolkit:review-pr) via the Skill tool. Scores consensus across
  independent reviewers, normalizes severities, and returns a severity-first
  merged report with dimension appendix. Hybrid: invoked by /gbm.review or
  directly by user.
user-invocable: true
allowed-tools:
  - Read
  - Glob
  - Grep
  - Agent
  - Skill
  - Bash
---

## GoBuildMe Context

> **Role**: Hybrid review orchestrator for `/gbm.review` and standalone use.
> Dispatches internal GBM review skills as subagents (Agent tool) and invokes
> external plugin reviewers via the Skill tool, then correlates findings into one
> merged decision without anchoring on a single reviewer's bias.
> `/gbm.review` owns persistence of `review-summary.md`, `review-details.md`,
> and raw reviewer artifacts under `.gobuildme/review/<feature>/raw/`.
> In standalone mode, outputs to console only.

**Path resolution (workspace-aware):**
- Use preflight-resolved variables when available: `GBM_ROOT`, `ARCHITECTURE_DIRS`, `CONSTITUTION_PATH`, `FEATURE_DIR`.
- Architecture search order is module-level then root-level via `ARCHITECTURE_DIRS`.
- Fall back to nearest `.gobuildme/` only when preflight variables are unavailable.

Load before executing (skip silently if not found):

| Resource | Path |
|----------|------|
| Session state | `$GBM_ROOT/.gobuildme/session-state.md` |
| Constitution | `$CONSTITUTION_PATH` |
| Architecture meta | `<arch_dir>/.architecture-meta.yaml` for each `<arch_dir>` in `ARCHITECTURE_DIRS` |
| Architecture summary | `<arch_dir>/architecture-summary.md` |
| Security architecture | `<arch_dir>/security-architecture.md` |
| Grounding context | `<arch_dir>/grounding-context.md` |
| Lessons learned | `<arch_dir>/lessons-learned.md` |
| Feature request | `$FEATURE_DIR/request.md` |
| Feature spec | `$FEATURE_DIR/spec.md` |
| Feature plan | `$FEATURE_DIR/plan.md` |
| Feature tasks | `$FEATURE_DIR/tasks.md` |
| Feature scope | `$FEATURE_DIR/scope.json` |
| Locked decisions | `$FEATURE_DIR/decisions.md` |
| Verification matrix | `$FEATURE_DIR/verification/verification-matrix.json` |
| Prior review summary | `.gobuildme/review/<feature>/review-summary.md` |
| Prior review details | `.gobuildme/review/<feature>/review-details.md` |
| Prior raw reviewer outputs | `.gobuildme/review/<feature>/raw/*.md` |

**Feature dir resolution**: Use preflight-provided `FEATURE_DIR` when available. Otherwise read `Feature directory:` from session-state.md. If unresolved, emit:
`"⚠️ FEATURE_DIR unresolved — comprehensive review scope confidence is reduced."`
and continue (non-blocking).

---

## Skill: Comprehensive Review Orchestration

Purpose: produce one cross-checked review decision from multiple independent reviewer perspectives.

### Prerequisite checks

#### Internal GBM skills (required)

Verify these exist (check both `$SKILLS_DIR/<name>/SKILL.md` and `skills/<name>/SKILL.md`):

| Skill | If missing |
|-------|-----------|
| `gbm-code-review` | Warn and skip (matches `/gbm.review` policy at review.md:304) |
| `gbm-security-review` | **BLOCK** when running `/gbm.review` or strict-lite `/gbm.lite.push`; do not downgrade missing security review to a lite warning |
| `gbm-adversarial-review` | Warn and skip |
| `gbm-quality-review` | **BLOCK** when running `/gbm.review` or strict-lite `/gbm.lite.push`; do not downgrade missing quality review to a lite warning |
| `gbm-click-path-audit` | Skip silently (conditional, frontend only) |

#### External Claude Code plugins (recommended, not required)

Before dispatching external reviewers, check availability. If a plugin is missing, emit a one-time guidance message and mark the reviewer `SKIPPED`.

| Plugin | Provides | Install command | Guidance message |
|--------|----------|----------------|-----------------|
| `coderabbit` | `coderabbit:review` | `/install-plugin coderabbit` | `"ℹ️ coderabbit plugin not installed — external AI review skipped. Install: /install-plugin coderabbit (also requires: coderabbit auth login)"` |
| `code-review` | `code-review:code-review` | `/install-plugin code-review` | `"ℹ️ code-review plugin not installed — PR compliance review skipped. Install: /install-plugin code-review"` |
| `pr-review-toolkit` | `pr-review-toolkit:review-pr` | `/install-plugin pr-review-toolkit` | `"ℹ️ pr-review-toolkit plugin not installed — specialized PR analysis skipped. Install: /install-plugin pr-review-toolkit"` |
| `security-guidance` | `security-vulnerability-scanner` | `/install-plugin security-guidance` | `"ℹ️ security-guidance plugin not installed — CVE/secrets scanning skipped. Install: /install-plugin security-guidance"` |
| (built-in skill) | `code-quality-analyzer` | Available as a Claude Code skill | `"ℹ️ code-quality-analyzer skill not available — complexity/duplication analysis skipped."` |

**Detection heuristic**: Attempt to invoke the skill/command. If it fails with "skill not found" or similar, treat as unavailable.

**Behavior**:
- Emit guidance messages in Coverage Notes section of the report (not inline during dispatch)
- Group all missing plugin messages together under a `### Missing External Plugins` subsection
- Never emit the same guidance twice in one run
- Never block the review due to missing external plugins

### Reviewer inventory and dispatch table

Each reviewer is dispatched independently. **No reviewer sees another's output before synthesis.**

#### Tier 1 — Always run

| Reviewer | Type | Dispatch method | Input | Output capture |
|----------|------|----------------|-------|---------------|
| `gbm-code-review` | GBM skill | Agent tool: subagent reads `$SKILLS_DIR/gbm-code-review/SKILL.md` (fallback: `skills/gbm-code-review/SKILL.md`), runs against scope files | `scope.json` file list or git diff | Subagent returns `CODE_REVIEW: PASS\|NEEDS_ATTENTION\|BLOCKED` + findings |
| `gbm-security-review` | GBM skill | Agent tool: subagent reads `$SKILLS_DIR/gbm-security-review/SKILL.md` (fallback: `skills/gbm-security-review/SKILL.md`), runs against scope files | `scope.json` file list or git diff | Subagent returns `SECURITY_REVIEW: PASS\|NEEDS_ATTENTION\|BLOCKED` + findings |
| `gbm-adversarial-review` | GBM skill | Agent tool: subagent reads `$SKILLS_DIR/gbm-adversarial-review/SKILL.md` (fallback: `skills/gbm-adversarial-review/SKILL.md`), runs against spec + implementation | `spec.md`, `plan.md`, implementation files | Subagent returns `ADVERSARIAL_REVIEW: PASS\|NEEDS_ATTENTION\|BLOCKED` + findings |
| `coderabbit:review` | External plugin | Skill tool: invoke `coderabbit:review` | Current branch changes | Skill output with findings and severity |
| `security-vulnerability-scanner` | External skill | Skill tool: invoke `security-vulnerability-scanner` | Project root | Skill output with CVE, secrets, config findings |

#### Standalone-only (dispatched in fresh mode, reused in integration mode)

| Reviewer | Type | Dispatch method | Input | Output capture |
|----------|------|----------------|-------|---------------|
| `gbm-quality-review` | GBM skill | Agent tool: subagent reads `$SKILLS_DIR/gbm-quality-review/SKILL.md` (fallback: `skills/gbm-quality-review/SKILL.md`), runs against all artifacts | All feature artifacts (spec, plan, tasks, implementation) | Subagent returns `QUALITY_REVIEW: PASS\|NEEDS_ATTENTION` + findings (no BLOCKED status; orchestrator escalates HIGHs to blocking) |

In `/gbm.review` integration mode, `gbm-quality-review` is already run by the harness — reuse its output. In standalone fresh mode, this orchestrator dispatches it directly.

#### Tier 2 — Conditional

| Reviewer | Type | Dispatch method | Condition | Detection heuristic |
|----------|------|----------------|-----------|-------------------|
| `code-quality-analyzer` | External skill | Skill tool: invoke `code-quality-analyzer` | Complexity/duplication concerns | Scope includes 5+ modified files, or any file > 300 lines changed |
| `code-review:code-review` | External plugin | Skill tool: invoke `code-review:code-review` | PR exists | `gh pr view --json state 2>/dev/null` succeeds (confirms actual open PR, not just pushed branch) |
| `pr-review-toolkit:review-pr` | External plugin | Skill tool: invoke `pr-review-toolkit:review-pr` | PR exists | Same as above |
| `gbm-click-path-audit` | GBM skill | Agent tool: subagent reads `$SKILLS_DIR/gbm-click-path-audit/SKILL.md` (fallback: `skills/gbm-click-path-audit/SKILL.md`), runs against frontend scope files | Frontend files from `scope.json` or git diff | Subagent returns `CLICK_PATH_AUDIT: PASS\|NEEDS_ATTENTION\|BLOCKED\|SKIPPED` + findings |
| Codex (cross-model) | External | Agent tool: invoke `gbm-codex-review` | `cross_model_review != "off"` AND Codex available | `validation/codex-review.json` + `.gobuildme/review/<feature>/raw/codex-review.md` |

If a reviewer is unavailable (plugin not installed, skill not found, subagent errors), mark it `SKIPPED` with reason and continue. Missing external tools never block by themselves.

### Dispatch protocol

#### Step 1: Determine execution context and agent capabilities

```text
1. Check agent_capabilities from $SKILLS_MANIFEST_PATH (preflight-provided):
   - has_subagents: true → parallel subagent dispatch available
   - has_subagents: false → sequential inline mode only
   - has_skills: true → Skill tool invocations available
   - has_skills: false → external plugins unavailable

2. Check invocation context:
   IF invoked by /gbm.review AND internal skills already ran:
     → Integration mode: reuse internal outputs, dispatch only external reviewers
   ELSE:
     → Fresh mode: dispatch ALL Tier 1 + standalone-only tier + eligible Tier 2 reviewers
```

#### Step 2: Dispatch Tier 1 reviewers

**Strategy depends on agent capabilities:**

| `has_subagents` | `has_skills` | Strategy |
|-----------------|-------------|----------|
| true | true | Parallel subagents for GBM skills + Skill tool for externals |
| true | false | Parallel subagents for GBM skills only, externals SKIPPED |
| false | true | Sequential inline for GBM skills + Skill tool for externals |
| false | false | Sequential inline for GBM skills only, externals SKIPPED |

**Parallel subagent dispatch** (when `has_subagents: true`):

Each subagent:
- Gets a self-contained prompt with the skill path, scope files, and feature context
- Has NO access to other reviewers' findings
- Returns its status line + normalized findings

For GBM internal skills (gbm-code-review, gbm-security-review, gbm-adversarial-review):

```text
Agent tool call:
  description: "Run <skill-name> review"
  prompt: |
    You are a code reviewer.
    Read the skill at $SKILLS_DIR/<skill-name>/SKILL.md
    (fallback: skills/<skill-name>/SKILL.md if $SKILLS_DIR path not found).
    Follow its instructions exactly.
    Review these files: [list from scope.json or git diff].
    Feature context: $FEATURE_DIR.
    Return your findings in the skill's output format.
  run_in_background: true
```

Launch all three as parallel background agents in a single message.

**Sequential inline dispatch** (when `has_subagents: false`):

For each GBM internal skill:
1. Read the skill file from `$SKILLS_DIR/<skill-name>/SKILL.md` (fallback: `skills/<skill-name>/SKILL.md`)
2. Execute the skill's review logic inline using Read/Glob/Grep
3. Capture findings before proceeding to next reviewer
4. Keep each pass isolated — do NOT carry findings forward between passes
5. Note `"⚠️ Sequential mode (agent lacks subagent capability) — findings may have implicit ordering bias"` in Coverage Notes

**External plugin skills** (when `has_skills: true`):

```text
Skill tool call:
  skill: "coderabbit:review"
  # or
  skill: "security-vulnerability-scanner"
```

Invoke in the same message for parallelism when possible.

When `has_skills: false`, mark all external reviewers `SKIPPED` with reason: `"Agent does not support skill invocation"`.

#### Step 2b: Dispatch standalone-only tier (fresh mode only)

In fresh mode (not `/gbm.review` integration), also dispatch:
- `gbm-quality-review` — using the same capability-aware strategy as Step 2 (subagent or inline)

In integration mode, skip this step — `/gbm.review` already ran `gbm-quality-review` and its output is reused.

#### Step 3: Evaluate and dispatch eligible Tier 2 reviewers

While earlier reviewers run (or after, if sequential), evaluate Tier 2 conditions:
- Check file patterns in scope for UI detection (`.tsx`, `.jsx`, `.vue`, `.svelte` files)
- Check for PR existence: `gh pr view --json state 2>/dev/null` (detects actual open PR, not just pushed branch)
- Check scope size for complexity threshold (5+ modified files or any file > 300 lines)

Dispatch eligible Tier 2 reviewers using the same capability-aware strategy as Step 2.

#### Step 4: Collect all outputs

Wait for all dispatched reviewers to complete. For each:
- If completed: extract status + findings
- If errored: mark `ERROR` with error message, continue
- If timed out: mark `TIMEOUT`, continue

Record per-reviewer: `reviewer_id, mode (subagent|skill|inline|reused), status (PASS|NEEDS_ATTENTION|BLOCKED|SKIPPED|ERROR|TIMEOUT), raw_output`

#### Fallback: Internal-only mode

If NO external plugins are available (no Skill tool or all plugins missing):
1. Run internal GBM skills only (via subagents or inline per capability)
2. Note `"⚠️ External reviewers unavailable — review lacks independent external signal"` in Coverage Notes
3. Never block on missing external tools

### Standalone invocation (user-invocable mode)

When invoked directly by the user (not through `/gbm.review`):

#### Scope determination

1. If user provides file paths or patterns → use those as scope
2. If `scope.json` exists in a detected feature dir → use it
3. If on a feature branch → resolve the default branch, then diff against it:
   ```text
   DEFAULT_BRANCH=$(git symbolic-ref refs/remotes/origin/HEAD 2>/dev/null | sed 's@^refs/remotes/origin/@@')
   DIFF_BASE=""
   if [ -n "$DEFAULT_BRANCH" ]; then
     if git show-ref --verify --quiet "refs/remotes/origin/$DEFAULT_BRANCH"; then
       DIFF_BASE="origin/$DEFAULT_BRANCH"
     elif git show-ref --verify --quiet "refs/heads/$DEFAULT_BRANCH"; then
       DIFF_BASE="$DEFAULT_BRANCH"
     fi
   fi

   if [ -z "$DIFF_BASE" ]; then
     for candidate in main master develop dev staging production prod; do
       if git show-ref --verify --quiet "refs/remotes/origin/$candidate"; then
         DEFAULT_BRANCH="$candidate"
         DIFF_BASE="origin/$candidate"
         break
       fi
       if git show-ref --verify --quiet "refs/heads/$candidate"; then
         DEFAULT_BRANCH="$candidate"
         DIFF_BASE="$candidate"
         break
       fi
     done
   fi
   DEFAULT_BRANCH="${DEFAULT_BRANCH:-main}"
   DIFF_BASE="${DIFF_BASE:-$DEFAULT_BRANCH}"
   git diff "$DIFF_BASE"...HEAD --name-only
   ```
   This tries the remote symbolic default branch first (`refs/remotes/origin/HEAD`), then resolves a diff base that preserves whether the branch exists as `origin/<name>` or a local branch. If that fails, it probes the canonical protected-branch fallback set `main`, `master`, `develop`, `dev`, `staging`, `production`, `prod` against remote refs first, then local refs, before defaulting to `main`.
4. If none of the above → `git diff --name-only` (uncommitted changes)
5. If still empty → error: `"No files in scope. Provide file paths, or run from a feature branch with changes."`

#### Standalone reviewer set

Standalone fresh mode dispatches ALL reviewers including `gbm-quality-review`, since `/gbm.review` is not running it separately:

| Reviewer | Standalone | `/gbm.review` integration |
|----------|-----------|--------------------------|
| `gbm-quality-review` | Dispatched (fills the gap `/gbm.review` normally handles) | Reused from prior run |
| `gbm-code-review` | Dispatched | Reused from prior run |
| `gbm-security-review` | Dispatched | Reused from prior run |
| `gbm-adversarial-review` | Dispatched | Reused from prior run |
| External reviewers | Dispatched per availability | Dispatched per availability |

#### Context loading

- Attempt to resolve `$FEATURE_DIR` from session-state.md or branch name
- If resolved: load full resource table (same as harness mode)
- If not resolved: load only repo-level context (constitution, architecture)
- Emit: `"ℹ️ Standalone mode — scope: <source>, feature context: <available|reduced>"`

#### Output

- Print the full report to console (severity-first + dimension appendix)
- Do NOT write files (no `review-summary.md`, no `review-details.md`)
- Return gate status: `COMPREHENSIVE_REVIEW: PASS | NEEDS_ATTENTION | BLOCKED`
- Suggest: `"For persistent review artifacts, use /gbm.review instead."`

### Normalization contract

Normalize every finding into this structure before merging:

```text
reviewer: <id>
severity: CRITICAL | HIGH | MEDIUM | LOW
dimension: security | correctness | quality | architecture | testing | performance | ai-slop | ux | other
file: <path or "N/A">
line: <line number or "N/A">
summary: <one-line finding>
required_action: <specific fix or acceptance rationale>
evidence: <file:line, reviewer quote, or scanner output reference>
```

Do not fabricate file/line evidence. If an external reviewer gives no precise location, mark the location as `N/A` and lower confidence.

### Cross-check synthesis

1. Merge duplicate findings across reviewers when they refer to the same underlying defect.
2. Track a **Consensus score** equal to the number of independent reviewers that surfaced the same issue.
3. Assign confidence using reviewer diversity:
   - `HIGH`: 3+ independent reviewers agree, or 2 reviewers agree and at least 1 is external
   - `MEDIUM`: 2 reviewers agree from the same review family, or 1 deterministic scanner flags the issue
   - `LOW`: single-reviewer finding or imprecise evidence
4. Preserve dissent when reviewers disagree on severity or reproducibility.

### Gate mapping

- `COMPREHENSIVE_REVIEW: BLOCKED`
  - Any CRITICAL finding
  - Any HIGH finding from gbm-code-review, gbm-security-review, gbm-adversarial-review, or gbm-click-path-audit (these reviewers treat unresolved HIGHs as blocking per their own contracts)
  - Any HIGH finding from gbm-quality-review (orchestrator-level escalation — gbm-quality-review itself returns PASS/NEEDS_ATTENTION only, but the orchestrator treats its HIGHs as blocking to ensure maintainability and AC traceability issues are not silently ignored)
  - Any HIGH finding from `security-vulnerability-scanner`
  - Any HIGH finding with `Consensus score >= 2` (regardless of source)
- `COMPREHENSIVE_REVIEW: NEEDS_ATTENTION`
  - Unresolved single-source HIGH findings from external-only reviewers (lower confidence)
  - Consensus MEDIUM findings that indicate systemic risk
  - Meaningful reviewer coverage gaps
- `COMPREHENSIVE_REVIEW: PASS`
  - No unresolved CRITICAL/HIGH findings
  - No material consensus MEDIUM clusters

### Output contract

Return in command response only:

1. **Gate Status**: `COMPREHENSIVE_REVIEW: PASS | NEEDS_ATTENTION | BLOCKED`

2. **Reviewer Coverage Table**:

| Reviewer | Mode | Status | Findings | Notes |
|----------|------|--------|----------|-------|
| gbm-code-review | subagent | PASS | 0 blocking, 2 advisory | — |
| coderabbit:review | skill | NEEDS_ATTENTION | 1 HIGH | — |
| security-vulnerability-scanner | skill | SKIPPED | — | Plugin not installed |

3. **Blocking Findings** (severity-first, each with consensus and confidence):

```text
### CRITICAL (N findings)

[C-1] <one-line summary>
  Consensus: N/M reviewers (list: gbm-security-review, coderabbit:review)
  Confidence: HIGH
  File: path/to/file.py:42
  Required action: <specific fix>
  Evidence: <reviewer quotes or scanner output>

### HIGH — internal reviewer (N findings, any consensus)
[H-1] <one-line summary>
  Source: gbm-security-review (internal — blocks per reviewer contract)
  ...

### HIGH — consensus (N findings, consensus >= 2 from external reviewers)
...
```

4. **Advisory Findings** (same format, MEDIUM/LOW or single-source external-only HIGH)

5. **Dimension Appendix** — findings regrouped by category:
   - Security | Correctness | Quality | Architecture | Testing | Performance | AI Slop | UX

6. **Coverage Notes** — missing reviewers, reduced independence, missing context

7. **Raw Output Index** — maps reviewer IDs to recommended persistence filenames:

| Reviewer ID | Raw artifact filename |
|-------------|----------------------|
| gbm-quality-review | `raw/gbm-quality-review.md` |
| gbm-code-review | `raw/gbm-code-review.md` |
| gbm-security-review | `raw/gbm-security-review.md` |
| gbm-adversarial-review | `raw/gbm-adversarial-review.md` |
| coderabbit:review | `raw/coderabbit-review.md` |
| security-vulnerability-scanner | `raw/security-vulnerability-scanner.md` |
| code-quality-analyzer | `raw/code-quality-analyzer.md` |
| code-review:code-review | `raw/code-review.md` |
| pr-review-toolkit:review-pr | `raw/pr-review-toolkit.md` |
| gbm-click-path-audit | `raw/gbm-click-path-audit.md` |

The orchestrator returns raw outputs in the response. `/gbm.review` is responsible for writing them to `.gobuildme/review/<feature>/raw/`.

### Gate note

This skill performs analysis only. `/gbm.review` is responsible for persisting the merged report to `review-summary.md` and `review-details.md`, and for writing raw reviewer artifacts to `.gobuildme/review/<feature>/raw/<reviewer>.md`.

### Constraints

- Never let one reviewer's output contaminate another reviewer's pass before synthesis.
- Never treat missing external reviewer plugins as a blocker by itself.
- Never create, update, or delete files as part of this skill.

---

## When to Use

| Situation | Use this skill? | Why |
|-----------|----------------|-----|
| `/gbm.review` runs the review phase | **Yes** — primary invocation path | Orchestrates all internal and external reviewers into one merged decision |
| User wants a standalone multi-reviewer check | **Yes** — user-invocable | Runs all reviewers independently without persisting artifacts |
| Only a code review is needed (single dimension) | **No** — use `gbm-code-review` directly | Comprehensive review dispatches multiple reviewers; overkill for a single dimension |
| Pre-implementation analysis | **No** — use `/gbm.analyze` | This skill reviews implemented code, not planned changes |
| Need to persist review artifacts | **No** — use `/gbm.review` | This skill outputs to console only; `/gbm.review` handles file persistence |

---

## Anti-Rationalization Table

| Rationalization | Reality |
|----------------|---------|
| "One reviewer is enough — the code review passed" | Single-reviewer bias is real. Consensus across 3+ independent reviewers catches issues no single pass finds. |
| "External plugins aren't installed, so skip the whole review" | Internal GBM skills always run. Missing external plugins reduce coverage but never block. |
| "The security review is overkill for this change" | Security review is Tier 1 (always run). Missing it in full mode or strict-lite is a blocking gap, not a judgment call. |
| "We can trust the AI reviewer's output without cross-checking" | AI reviewers hallucinate findings. Consensus scoring exists specifically to filter single-source noise from corroborated issues. |
| "The findings are all LOW — no need to report them" | LOW findings accumulate into systemic debt. The dimension appendix exists to surface patterns across categories. |

---

## Red Flags

Watch for these signals that indicate the review is being weakened or bypassed:

- **Reviewer contamination**: If one reviewer's findings appear in another reviewer's input prompt, independence is violated — the synthesis will be biased.
- **All external reviewers SKIPPED**: If no external plugins are available, the review lacks independent external signal — note this in Coverage Notes but do not block.
- **Zero CRITICAL/HIGH on a large changeset**: A 20+ file change with zero blocking findings is statistically unlikely — verify that all Tier 1 reviewers actually ran.
- **Missing gbm-security-review or gbm-quality-review**: These are blocking in full mode and strict-lite. If they are SKIPPED, the review cannot produce a valid gate decision.
- **Consensus score always 1**: If every finding is single-source, the reviewer set is too narrow or the findings are too dissimilar to correlate — check normalization quality.
- **Gate status is PASS but Coverage Notes list significant gaps**: A PASS with 3+ SKIPPED reviewers is a false-confidence signal.

---

## Verification / Exit Criteria

The skill execution is complete when ALL of the following are true:

1. **Prerequisite checks completed**: All internal skills verified; external plugins probed for availability.
2. **All eligible reviewers dispatched**: Tier 1 always-run reviewers dispatched (or marked SKIPPED with reason); Tier 2 conditionals evaluated; standalone-only tier dispatched in fresh mode.
3. **No reviewer contamination**: Each reviewer received independent input — no reviewer saw another's output before synthesis.
4. **All outputs collected**: Every dispatched reviewer returned a status (PASS/NEEDS_ATTENTION/BLOCKED/SKIPPED/ERROR/TIMEOUT) and findings.
5. **Normalization applied**: All findings normalized to the standard structure (reviewer, severity, dimension, file, line, summary, required_action, evidence).
6. **Cross-check synthesis completed**: Duplicates merged, consensus scores assigned, confidence levels calculated, dissent preserved.
7. **Gate status determined**: `COMPREHENSIVE_REVIEW: PASS | NEEDS_ATTENTION | BLOCKED` based on the gate mapping rules.
8. **Output contract satisfied**: Gate Status, Reviewer Coverage Table, Blocking Findings, Advisory Findings, Dimension Appendix, Coverage Notes, and Raw Output Index — all present in the response.
9. **No files mutated**: Zero files created, updated, or deleted during execution.
