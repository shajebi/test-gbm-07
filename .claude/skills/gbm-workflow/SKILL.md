---
name: gbm-workflow
description: >
  GoBuildMe workflow guidance for any AI coding agent. Use when working in a
  GoBuildMe-enabled project to choose the right workflow mode, load the right
  context, follow the correct phase order, recover from normal workflow misuse,
  and distinguish normal GoBuildMe usage help from GoBuildMe product/runtime
  bugs that should escalate to gbm-runtime-troubleshooter.
user-invocable: false
allowed-tools:
  - Read
  - Glob
  - Grep
---

# GoBuildMe Workflow Guidance

> Role: reference-style workflow guide for target repos.
> Use this skill to help agents use GoBuildMe correctly.
> Do not use it as the primary debugger for GoBuildMe product/runtime bugs.

## When to Use

- The agent needs to choose full vs lite vs quickfix.
- The user asks to build, implement, fix, refactor, test, review, ship, or plan a feature-like code change, PRD, ticket, or local repo request and GoBuildMe is installed.
- The next correct `/gbm.*` command is unclear.
- A feature is blocked by normal workflow misuse or missing prerequisites.
- The agent needs a concise reminder of context-loading, artifact planes, or phase order.
- The agent needs to know which related GoBuildMe skill or command to load next.

**Do not use this skill when:**
- Generated commands, hooks, validators, readiness, or packaging appear broken.
- Status, diagnose, resume, or checker artifacts disagree in a way that looks systemic.
- The user wants the bug traced back to the GoBuildMe source repo and fixed there.

In those cases, route to `gbm-runtime-troubleshooter` if installed.

## Opportunistic Activation

Load this skill before freeform execution when the prompt looks GoBuildMe-shaped:

- The user supplies a PRD, design brief, issue, ticket, feature request, bug fix, test request, review request, or ship/push request inside a GoBuildMe-enabled repo.
- The user asks for implementation work that benefits from request/spec/plan/tasks/verify/review/push governance.
- The user asks why a GoBuildMe workflow stopped, got stuck, or chose the wrong next phase and the symptoms look like normal workflow routing rather than a product/runtime bug.

Routing rule:

- If an active feature exists, use `/gbm.resume` or the latest machine-readable state to identify the next command.
- If no active feature exists and the user supplied a concrete local request, choose the smallest workflow family that can satisfy it.
- In autonomous mode, do not ask whether to start GoBuildMe when the request is concrete and the repo is initialized; route to the smallest workflow.
- In human-in-the-loop mode, recommend the smallest matching `/gbm.*` command and wait for the user to invoke it unless they already invoked a command.

## Workflow Scale Check

Use the smallest workflow that preserves the invariants:

| Signal | Prefer |
|--------|--------|
| 1-2 files, low-risk repair, no new capability | `/gbm.quickfix` |
| 3-5 files, bounded feature, no heavy cross-artifact design | Lite workflow |
| 6+ files, high-risk assumptions, new surfaces, DB/API/UI/test/doc spread, cross-repo work, or substantial DoD evidence | Full workflow |
| Test-suite generation, fixture generation, QA hardening | QA workflow |
| Product discovery, PRD creation, upstream planning before engineering | PM workflow |

Record the scale decision in the request-phase artifacts when `/gbm.request` is active. If the invoked command is clearly too small or too large for the request, surface the mismatch and route to the correct command instead of continuing silently.

## Request Intake Choices

`/gbm.request` should load this skill first as reference context and include these decisions in the single opening checkpoint:

- Workflow scale: quickfix, lite, full, QA, or PM recommendation.
- Execution mode: `human_in_the_loop` vs `autonomous`, persisted with `gobuildme config harness --execution-mode <mode>` when the user answers.
- Discovery posture: even when the user selects `autonomous`, ask whether to run structured idea refinement, brainstorming, and context probing before capture, or to proceed full-autonomous without optional discovery.

Do not split these into later interviews. If the user already gave explicit mode or discovery instructions, treat them as answered and record the source.

## Command-Local Review And Carry-Forward

Read `.gobuildme/manifest.json` → `workflow_enforcement`:

- `same_command_review_mode`: controls review of command-owned artifacts before the current command reports success.
- `carry_forward_review_mode`: controls whether the next command re-reviews previous command outputs and unresolved follow-ups before mutating new state.

Mode semantics:

- `off`: skip the extra review loop.
- `warn`: surface issues and continue only when no blocking gate applies.
- `block`: fix or re-route before completion when the issue is actionable inside the workflow.

This review loop is not a replacement for `/gbm.review`; it catches local drift early and makes the next phase inherit recent findings as review input.

## Post-Push Closure

After `/gbm.push` creates or updates a PR, enforce the configured closure behavior:

- Read `workflow_enforcement.post_push_ci_mode` and `workflow_enforcement.post_push_pr_review_mode`.
- Check reachable CI status and inspect failing logs with the repo's configured provider tools.
- Fix root causes for failed CI, rerun local verification, rerun `/gbm.verify` and `/gbm.review` when evidence changed, then push again.
- Run PR-level comprehensive and security review when available; fix critical/high/security blockers before claiming terminal success.
- In `block` mode, do not report success while reachable CI or blocking PR review findings remain red. In `warn` mode, document pending external blockers precisely.

## Anti-Rationalization Table

| Excuse | Rebuttal |
|--------|----------|
| "I know the workflow" | The workflow enforces invariants the agent does not naturally follow. |
| "Lite mode skips governance" | Lite enforces the same per-repo readiness and review/push contract as full mode, just with fewer steps. |
| "Quickfix is unstructured" | Quickfix still requires local bootstrap via `gobuildme init --here` and evaluates gates — it only demotes blocking to advisory. |
| "We can skip context loading" | Context-first execution is an invariant across all three modes; skipping it produces drift. |

## Red Flags

- Mixing commands across workflow families (e.g., using `/gbm.specify` inside a lite workflow).
- Skipping local bootstrap (`gobuildme init --here`) and jumping directly to feature commands.
- Treating verify-passed as push-ready without running `/gbm.review`.
- Patching GoBuildMe-generated target artifacts to work around what looks like a product bug.
- Expanding scope beyond `scope.json` constraints without explicit user authorization.

## Verification / Exit Criteria

- The agent is on the correct workflow family (full/lite/quickfix/QA/PM) for the task scope.
- The next `/gbm.*` command in the chain is identified and prerequisites are met.
- Context artifacts (constitution, architecture, grounding, lessons) are loaded.
- No cross-family command mixing occurred.
- If mutation is needed, the agent is routed to the canonical `/gbm.*` command that owns the artifact.

## Ground Rules

- `/gbm.*` items are commands, not skills.
- Prefer the active workflow family instead of mixing commands across families.
- Treat machine-owned artifacts as stronger truth than logs or summaries.
- Do not patch GoBuildMe-generated target artifacts to work around a product bug.
- Keep changes within the current feature and workflow mode unless the user explicitly changes scope.

## Setup And Context

Run once per local repo:

```text
gobuildme init --here
```

`/gbm.setup` remains available for compatibility repair or refresh when a repo has older or incomplete bootstrap artifacts.

Always load if present:

1. `.gobuildme/policies/constitution.md`
2. `.gobuildme/policies/dev-environment.md`
3. `.gobuildme/docs/technical/architecture/`
4. `.gobuildme/docs/technical/architecture/grounding-context.md`
5. `.gobuildme/docs/technical/architecture/lessons-learned.md`
6. `.gobuildme/memory/project-context.md`

On a feature branch, also load:

- `$FEATURE_DIR/request.md`
- `$FEATURE_DIR/spec.md`
- `$FEATURE_DIR/plan.md`
- `$FEATURE_DIR/tasks.md`
- `$FEATURE_DIR/decisions.md`
- `$FEATURE_DIR/verification/verification-matrix.json`

## Four-Plane Reminder

- Context: constitution, personas, architecture, grounding, lessons, memory
- Intent: request, spec, plan, tasks, decisions
- Evidence: verification matrix, test artifacts, review artifacts, progress
- Control: manifest, scripts, gates, checkers, readiness, resume, history

Normal workflow help should preserve producer ownership across those planes.

## Workflow Families

Choose mode by real scope, not preference:

| Mode | Use for | Command chain |
|------|---------|---------------|
| Quickfix | 1-2 files, low-risk repair | `/gbm.quickfix "description"` |
| Lite | small bounded feature | `/gbm.lite.request` -> `/gbm.lite.plan` -> `/gbm.lite.implement` -> `/gbm.lite.push` |
| Full | larger feature or high coordination | `/gbm.request` -> `/gbm.specify` -> `/gbm.clarify` -> `/gbm.plan` -> `/gbm.tasks` -> `/gbm.analyze` -> `/gbm.implement` -> `/gbm.verify` -> `/gbm.review` -> `/gbm.push` |

Parallel families:

- QA: `/gbm.qa.*` for test-heavy work
- PM: `/pm.*` for upstream product discovery/planning
- Standalone: `/gbm.architecture`, `/gbm.resume`, `/gbm.iterate`, governance/validation commands

## Phase Routing

- Use `/gbm.resume` when the next step is unclear after interruption.
- Use `gobuildme status` or `gobuildme diagnose` when the repo may be unhealthy.
- Use `/gbm.architecture` when setup says architecture is missing or when implementation/verify/push require freshness.
- Use `/gbm.iterate` only in full mode when scope changes mid-feature.
- Use `/gbm.review` only after verify-owned evidence is complete.
- Use `/gbm.push` only for delivery; it is not a substitute for verify or review.

## Common Recovery Rules

- Missing bootstrap baseline: run `gobuildme init --here` (or `/gbm.setup` for compatibility repair)
- Unclear next command: use `/gbm.resume`, then `gobuildme status` or `gobuildme diagnose`
- Architecture stale or impact detected: run `/gbm.architecture`
- Verify passed does not imply push readiness
- Review approved does not imply push/spec-semantic finalization
- Push blocked by proof-of-truth, architecture freshness, or spec semantics is normal workflow gating, not automatically a product bug

## Quality, Governance, And Scope

- Follow `.gobuildme/policies/dev-environment.md` for install/run/test/build/lint commands.
- Personas influence required sections and gates, but the workflow contract still applies.
- Scope is governed by `scope.json`; do not expand files/patterns informally.
- DoD, verification matrix, and proof-of-truth evidence are part of normal workflow completion.
- Policy/governance outputs are first-class inputs to verify/review/push decisions.

## Related Skills

Use the smallest correct skill for the job:

- `memex` for governed-memory lookup or lesson-context retrieval
- `gbm-connectors` for authenticated provider references and external artifacts
- `gobuildme-lessons` for lessons-system routing
- `gobuildme-multi-repo` for workspace/root-resolution guidance
- `gbm-runtime-troubleshooter` for GoBuildMe-caused command, hook, validator, readiness, packaging, or control-plane failures

## Non-Mutation Contract

Return workflow guidance only.

Do not create, update, or delete files as part of this skill.

When mutation is needed, route the agent back to the canonical `/gbm.*` command or CLI command that owns that artifact.

## Help Topics

`/gbm` or `/gbm.help [topic]` — topics: `overview`, `getting-started`, `workflow`, `personas`, `qa`, `design-handoff`, `commands`, `architecture`, `testing`, `quality-gates`, `policies`, `user-responsibility`, `workspace`, `skills`, `review`, `connectors`, `lessons`, `spec-semantics`, `profiles`, `plugins`, `eval`, `proof-of-truth`
