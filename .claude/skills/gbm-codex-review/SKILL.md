---
name: gbm-codex-review
description: >
  Adapter between GoBuildMe stage checkers and the external Codex plugin for
  cross-model review. Constructs a feature-scoped review bundle, invokes
  codex:adversarial-review via the Skill tool, normalizes Codex output into
  GoBuildMe severity levels, and persists validation artifacts. Activated
  conditionally when manifest.json -> codex_review.cross_model_review != off.
user-invocable: false
allowed-tools:
  - Read
  - Glob
  - Grep
  - Skill
  - Bash
---

## GoBuildMe Context

> **Role**: Adapter between GoBuildMe stage checkers and the external Codex
> plugin (`codex:adversarial-review`). This skill does NOT perform review
> logic itself — it packages feature context, invokes Codex, normalizes the
> response, and writes validation artifacts.

> **Classification**: `conditional` — activated when `manifest.json -> codex_review.cross_model_review != "off"`.

**Path resolution (workspace-aware):**
- Use preflight-resolved variables when available: `GBM_ROOT`, `FEATURE_DIR`, `CONSTITUTION_PATH`.
- Fall back to nearest `.gobuildme/` only when preflight variables are unavailable.

### Load table

| Resource | Path | Required |
|----------|------|----------|
| Manifest | `$GBM_ROOT/.gobuildme/manifest.json` | Required — must contain top-level `codex_review` with `cross_model_review` and `codex_driven_planning` |
| Feature request | `$FEATURE_DIR/request.md` | Required (per stage) |
| Feature spec | `$FEATURE_DIR/spec.md` | Required (per stage) |
| Feature plan | `$FEATURE_DIR/plan.md` | Required (per stage) |
| Feature tasks | `$FEATURE_DIR/tasks.md` | Required (per stage) |
| Feature decisions | `$FEATURE_DIR/decisions.md` | Optional |
| Scope | `$FEATURE_DIR/scope.json` | Required — used for slice isolation |
| Verification matrix | `$FEATURE_DIR/verification/verification-matrix.json` | Required (per stage) |
| Persona config | `$GBM_ROOT/.gobuildme/config/personas.yaml` | Optional — for persona-aware focus |

---

## Adapter Contract

This skill is a **pure adapter**. It:

1. Constructs a feature-scoped review bundle from stage-appropriate artifacts.
2. Re-runs `codex:setup` at the stage boundary to verify the active surface/session still supports Codex review.
3. Validates the declared capability/output contract before trusting the review result.
4. Invokes `codex:adversarial-review` via the Skill tool with stage-specific focus text.
5. Normalizes Codex output into GoBuildMe severity and verdict format.
6. Writes validation artifacts (JSON; markdown at review stage only).

**Critical constraint**: This skill does NOT emulate, simulate, or substitute Codex review if the plugin is unavailable. If `codex:setup` or `codex:adversarial-review` cannot be invoked, behavior depends on the mode (see Mode-Aware Behavior below).

**Invocation pattern**:
``` 
Skill(skill: "codex:setup")
Skill(skill: "codex:adversarial-review", args: "--wait --scope branch focus <stage-specific focus text>")
```

---

## Stage-Aware Focus Text

The adapter constructs different focus text per workflow stage to ensure Codex reviews the right concerns:

| Stage | Focus text emphasis |
|---|---|
| After request | "Challenge the framing: is the problem statement clear? Are goals/non-goals separated? Are key assumptions explicit? What alternatives or missing questions should be surfaced before spec work?" |
| After specify | "Challenge the specification: are requirements testable? Are assumptions surfaced? Are boundaries clear? Are there missing edge cases?" |
| After plan | "Challenge the design approach: are there better alternatives? What assumptions could fail? What risks are unaddressed?" |
| After tasks | "Verify completeness: does scope.json cover all planned changes? Does verification-matrix.json have proof paths for all ACs? Is task decomposition vertical, not horizontal?" |
| After implement | "Review the code changes: correctness, security, performance, API misuse, test coverage, error handling" |
| At review | "Independent challenge of the full feature: does the implementation match the spec? Are there architectural concerns? Is the evidence complete?" |

The adversarial framing is appropriate for all stages because the goal is independent challenge, not rubber-stamp approval.

---

## Review Bundle Packaging

The adapter must construct a **feature-scoped bundle**, not a branch-wide diff. This is the isolation mechanism — prompt-only narrowing is insufficient.

**Bundle contents per stage**:
- Active feature artifacts for the current stage (request, spec, plan, tasks, scope, verification matrix — as applicable)
- Feature-scoped diff or slice-scoped file list derived from `scope.json`, verification matrix, and current slice metadata
- Relevant test and evidence outputs for that feature only

**Slice isolation rules**:
- If the active branch/worktree contains unrelated changes that cannot be isolated to the current feature slice, the adapter must NOT perform a branch-wide review and pretend it is feature-scoped.
- In `required` mode: that condition **BLOCKS** with explicit remediation guidance (clean worktree, isolated slice, or dedicated worktree).
- In `advisory` mode: the review is recorded as `SKIPPED` with a warning that slice isolation was not possible.
- This rule applies to single-repo, monorepo, and workspace modes.

---

## Output Normalization

Codex returns `approve` or `needs-attention` with structured findings. The adapter maps:

| Codex verdict | GoBuildMe mapping |
|---|---|
| `approve` | Proceed |
| `needs-attention` + CRITICAL findings | BLOCK (if `required` mode) |
| `needs-attention` + HIGH/MEDIUM/LOW findings | Warn / advisory |
| Codex unavailable + `advisory` mode | `SKIPPED`, continue |
| Codex unavailable + `required` mode | `BLOCK` with explicit error |

**Precedence rule**: Stage-owned deterministic GoBuildMe gates always retain their normal authority. If a canonical gate blocks, the stage blocks even if Codex says `approve`. If Codex returns unresolved CRITICAL findings in `required` mode, the stage blocks even if all GoBuildMe gates pass. Conflicts resolve to the **stricter outcome**, never the more permissive one.

**Artifact outputs**:
- All stages: Save structured JSON at `$FEATURE_DIR/validation/codex-<stage>-review.json`
- At review stage additionally: Render human-readable markdown at `.gobuildme/review/<feature>/raw/codex-review.md`

The review-stage markdown rendering includes: verdict, severity-sorted findings with file/line references, and next-steps — the same format as other raw reviewer outputs (`gbm-code-review.md`, `gbm-security-review.md`, etc.). This ensures Codex output is consumable by `gbm-comprehensive-review` consensus scoring without changing the review pipeline.

---

## Mode-Aware Behavior

| Mode | Behavior on success | Behavior on unavailability |
|---|---|---|
| `off` | No Codex review invoked | N/A |
| `advisory` | Findings recorded as warnings; phase always proceeds as `pass_with_warnings` at worst | `SKIPPED` — continue with warning logged |
| `required` | CRITICAL findings block the phase via `blocking_reasons` in stage checker; HIGH findings recorded as `warnings` | `BLOCK` — workflow stops with explicit error and remediation guidance |

Advisory mode cannot block the workflow under any circumstances. Required mode treats Codex review as a first-class blocking contract.

---

## Bounded Remediation

The agent may attempt a maximum of **2 revise-and-re-review cycles** per Codex review checkpoint.

**After 2 cycles in `required` mode**:
- If any CRITICAL finding remains unresolved: phase is marked `blocked`, findings recorded in `blocking_reasons`, workflow stops.
- If only HIGH findings remain: phase is `pass_with_warnings`, findings recorded as `warnings`, workflow may continue.

**After 2 cycles in `advisory` mode**:
- Unresolved CRITICAL and HIGH findings are recorded as `warnings` — never as blocking reasons.
- The phase always proceeds as `pass_with_warnings` at worst.

**After 2 cycles in `off` mode**: No Codex review runs, no remediation cycles.

---

## Persona-Aware Focus

When constructing the adversarial-review prompt, the adapter adds persona-specific emphasis based on the active driver persona:

| Persona | Codex review focus emphasis |
|---|---|
| `security_compliance` | "Emphasize: auth, data exposure, injection, secrets, OWASP compliance" |
| `frontend_engineer` | "Emphasize: accessibility, performance, responsive design, component architecture" |
| `sre` | "Emphasize: reliability, monitoring, rollback safety, deployment risks" |
| `qa_engineer` | "Emphasize: test coverage completeness, edge cases, error handling paths" |
| All others | No persona-specific focus (use default adversarial framing) |

This is context added to the Codex prompt, not a structural change — the output schema remains the same regardless of persona.

---

## Version and Schema Compatibility

Before consuming Codex output, the adapter must validate that the response contains expected fields:

- `verdict` (string: `approve` or `needs-attention`)
- `findings` (array of objects, each with `severity`, `description`, and stable finding identifiers)
- `summary` (string)

If the Codex output does not match the expected schema:
- Log the schema mismatch with the actual vs expected fields.
- Treat the review as `unavailable` with reason `schema_mismatch`.
- Apply mode-appropriate behavior (SKIPPED in advisory, BLOCK in required).

Optional plugin-declared version/capabilities metadata is used as supporting evidence when available but is not the primary validation mechanism. The normalized field contract is primary, and stage-time `codex:setup` must run before each review boundary rather than only at `/gbm.setup`.

---

## When to Use

**Positive signals** (this skill should be activated):
- `manifest.json -> codex_review.cross_model_review` is set to `advisory` or `required`
- Engineering workflows: full mode (`/gbm.review`, `/gbm.specify`, `/gbm.plan`, `/gbm.tasks`, `/gbm.implement`) and lite mode equivalents
- Feature work where independent cross-model challenge adds value (complex features, security-sensitive, cross-cutting changes)

**Negative signals** (this skill should NOT be activated):
- `manifest.json -> codex_review.cross_model_review` is `off`
- QA workflow commands (`/gbm.qa.*`) — QA has its own verification discipline
- PM workflow commands (`/gbm.pm.*`) — PM artifacts are not code/spec artifacts
- Quickfix workflow (`/gbm.quickfix`) — single-command path, no stage boundaries
- Codex plugin is unavailable or unsupported on the current agent surface
- `/gbm.clarify` — optional/iterative, not a stage boundary
- `/gbm.analyze` — already a consistency check; a second check adds little value

---

## Anti-Rationalization Table

| Rationalization | Counter |
|---|---|
| "Codex is slow, skip it to save time" | 30-90s review catches issues that cost hours to fix at review stage. The cost asymmetry strongly favors running the review. |
| "Codex already approved the spec, no need to review the plan" | Each stage introduces new decisions. Spec approval does not validate design approach, task decomposition, or implementation correctness. |
| "The feature is simple, Codex review is overkill" | Simple features still have assumptions. Cross-model review catches blind spots that same-model review misses regardless of complexity. |
| "Codex findings conflict with my approach, so Codex must be wrong" | Codex provides an independent signal. Conflicts must be evaluated on merit, not dismissed. If the finding is genuinely wrong, document why — do not silently skip it. |
| "I fixed the finding but skip the re-review cycle" | The bounded remediation contract exists precisely because agents tend to claim fixes without verification. The re-review confirms the fix actually resolves the finding. |

---

## Red Flags

1. **Agent silently skips Codex review in `required` mode.** Required mode means the review is a blocking contract. Skipping it silently creates false confidence that cross-model review occurred.
2. **Agent uses branch-wide diff instead of feature-scoped bundle.** Prompt-only narrowing is not isolation. The review bundle must be constructed from `scope.json` and feature artifacts, not from `git diff` of the entire branch.
3. **Agent fabricates Codex findings or verdict.** The adapter invokes the real Codex plugin. If Codex is unavailable, the adapter reports unavailability — it never synthesizes a fake `approve` or `needs-attention` result.
4. **Agent exceeds 2 remediation cycles without stopping.** The bounded remediation contract caps revise-and-re-review at 2 cycles. Exceeding this wastes tokens and delays the workflow without converging.
5. **Agent downgrades `required` mode to `advisory` behavior at runtime.** The mode is a project contract stored in `manifest.json`. Runtime conditions (slow Codex response, transient errors) do not justify silently lowering the enforcement level.
6. **Agent records Codex findings as blocking in `advisory` mode.** Advisory mode cannot block the workflow under any circumstances. Findings are warnings only.

---

## Verification / Exit Criteria

Before reporting this skill as complete for a given stage:

- [ ] Review JSON artifact exists at `$FEATURE_DIR/validation/codex-<stage>-review.json` with valid `verdict`, `findings`, and `summary` fields.
- [ ] Findings are normalized to GoBuildMe severity levels (CRITICAL, HIGH, MEDIUM, LOW).
- [ ] Mode-appropriate behavior is verified: advisory findings are warnings only; required CRITICAL findings are in `blocking_reasons`.
- [ ] At review stage: markdown artifact exists at `.gobuildme/review/<feature>/raw/codex-review.md` with verdict, severity-sorted findings, and next-steps.
- [ ] If Codex was unavailable: mode-appropriate fallback was applied (SKIPPED in advisory, BLOCK in required) — not a fabricated result.
- [ ] Bounded remediation: no more than 2 revise-and-re-review cycles were executed per checkpoint.
- [ ] Schema validation passed: Codex output contained expected fields before consumption.

---

## Mutation Contract

**Writes validation artifacts only. Does not modify feature code.**

This skill writes:
- `$FEATURE_DIR/validation/codex-<stage>-review.json` (structured review result)
- `.gobuildme/review/<feature>/raw/codex-review.md` (at review stage only, human-readable rendering)

This skill does NOT:
- Modify source code, spec, plan, tasks, or any feature artifact
- Create, update, or delete files outside the validation and review artifact paths
- Alter `manifest.json`, `scope.json`, or any configuration file
