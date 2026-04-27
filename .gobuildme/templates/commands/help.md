---
description: "Show GoBuildMe help - use with topics like '/gbm.help personas' or '/gbm.help qa'"
artifacts:
  - path: "(console output)"
    description: "Display of GoBuildMe help documentation based on requested topic (overview, workflow, personas, qa, commands, etc.)"
---

## Output Style Requirements (MANDATORY)

- Show only requested topic block.
- Keep output scannable: short bullets/tables, no long prose.
- If topic is unknown, print valid topics and examples.

## User Input

**Arguments**: $ARGUMENTS

## Your Task

1. Parse topic from `$ARGUMENTS` (default `overview`).
2. Normalize: lowercase + spaces to hyphen + alias mapping.
3. Render matching topic section below.
4. If unknown, render ERROR section.

## Alias Mapping

- `qa-workflow` -> `qa`
- `test`/`tests` -> `testing`
- `gates` -> `quality-gates`
- `policy`/`governance`/`constitution` -> `policies`
- `start` -> `getting-started`
- `sdd` -> `workflow`
- `multi-repo`/`repos` -> `workspace`
- `lesson`/`lessons-learned` -> `lessons`
- `review` -> `review`
- `skills` -> `skills`
- `connector`/`connectors`/`references` -> `connectors`
- `specs`/`delta-specs`/`system-specs`/`living-specs` -> `spec-semantics`
- `operating-profiles` -> `profiles`
- `language-plugins`/`extensions` -> `plugins`
- `evaluation`/`release-confidence` -> `eval`
- `proof`/`truth-gate` -> `proof-of-truth`
- `figma-handoff`/`design-to-code`/`figma` -> `design-handoff`

## Available Topics

`overview`, `getting-started`, `workflow`, `personas`, `qa`, `design-handoff`, `commands`, `architecture`, `testing`, `quality-gates`, `policies`, `user-responsibility`, `workspace`, `skills`, `review`, `connectors`, `lessons`, `spec-semantics`, `profiles`, `plugins`, `eval`, `proof-of-truth`

## Per-command binding:

Command Skill Phase Status ModePolicy PersonaPolicy
──────────────────────────────────────────────────────────────────────────────────────────────────────────
/gbm.request gbm-workflow phase1 implemented full=reference,lite=reference,quickfix=reference *=reference
/gbm.request gbm-assumption-extractor phase1 implemented full=recommended,lite=recommended,quickfix=off *=recommended
/gbm.request memex phase1 implemented full=recommended,lite=off,quickfix=off *=optional
/gbm.request gbm-pattern-discovery phase1 implemented full=recommended,lite=off,quickfix=off *=optional
/gbm.request gbm-connectors phase1 implemented full=optional,lite=optional,quickfix=off *=optional
/gbm.lite.request gbm-workflow phase1 implemented full=reference,lite=reference,quickfix=reference *=reference
/gbm.lite.request gbm-assumption-extractor phase1 implemented full=recommended,lite=required,quickfix=off *=required
/gbm.lite.request gbm-connectors phase1 implemented full=optional,lite=optional,quickfix=off *=optional
/gbm.patterns gbm-pattern-discovery phase1 implemented full=required,lite=recommended,quickfix=off *=required
/gbm.specify gbm-pattern-discovery phase1 implemented full=required,lite=recommended,quickfix=off *=required
/gbm.specify memex phase1 implemented full=recommended,lite=optional,quickfix=off *=optional
/gbm.specify gbm-assumption-extractor phase1 implemented full=recommended,lite=recommended,quickfix=off *=recommended
/gbm.specify gbm-research-codebase phase1 implemented full=recommended,lite=optional,quickfix=off *=optional
/gbm.specify gbm-research phase1 implemented full=recommended,lite=optional,quickfix=off *=optional
/gbm.specify gbm-visual-ideation phase1 implemented full=recommended,lite=off,quickfix=off *=optional
/gbm.specify gbm-spec-quality phase1 implemented full=required,lite=recommended,quickfix=off *=required
/gbm.clarify gbm-clarification-questions phase1 implemented full=required,lite=recommended,quickfix=off *=required
/gbm.plan memex phase2 implemented full=recommended,lite=optional,quickfix=off *=optional
/gbm.plan gbm-research-codebase phase2 implemented full=recommended,lite=off,quickfix=off *=optional
/gbm.plan gbm-research phase2 implemented full=recommended,lite=off,quickfix=off *=optional
/gbm.plan gbm-visual-ideation phase2 implemented full=recommended,lite=off,quickfix=off *=optional
/gbm.plan gbm-design-quality phase2 implemented full=required,lite=recommended,quickfix=off *=required
/gbm.plan gbm-plan-review phase2 implemented full=required,lite=recommended,quickfix=off *=required
/gbm.lite.plan memex phase2 implemented full=recommended,lite=required,quickfix=off *=required
/gbm.lite.plan gbm-connectors phase2 implemented full=optional,lite=optional,quickfix=off *=optional
/gbm.lite.plan gbm-design-quality phase2 implemented full=required,lite=required,quickfix=off *=required
/gbm.lite.plan gbm-plan-review phase2 implemented full=required,lite=required,quickfix=off *=required
/gbm.lite.plan gbm-spec-quality phase1 implemented full=required,lite=required,quickfix=off *=required
/gbm.lite.push gbm-comprehensive-review phase4 implemented full=required-if-available,lite=required-if-available,quickfix=off *=optional
/gbm.tasks gbm-task-validator phase2 implemented full=required,lite=recommended,quickfix=off *=required
/gbm.verify gbm-test-generator phase3 implemented full=recommended,lite=recommended,quickfix=off *=recommended
/gbm.analyze gbm-architecture-discovery phase3 implemented full=recommended,lite=recommended,quickfix=off *=recommended
/gbm.analyze gbm-architecture-review phase3 implemented full=recommended,lite=recommended,quickfix=off *=recommended
/gbm.review memex phase4 implemented full=recommended,lite=recommended,quickfix=off *=optional
/gbm.review gbm-quality-review phase4 implemented full=required,lite=recommended,quickfix=off *=required
/gbm.review gbm-code-review phase4 implemented full=recommended,lite=recommended,quickfix=off *=recommended
/gbm.review gbm-security-review phase4 implemented full=required,lite=recommended,quickfix=off *=required
/gbm.review gbm-adversarial-review phase4 implemented full=recommended,lite=recommended,quickfix=off *=recommended
/gbm.review gbm-comprehensive-review phase4 implemented full=required-if-available,lite=optional,quickfix=off *=optional
/gbm.push gbm-ci-cd phase4 implemented full=reference,lite=reference,quickfix=off *=reference
/gbm.push gbm-git-workflow phase4 implemented full=reference,lite=reference,quickfix=off *=reference
/gbm.push gbm-shipping-launch phase4 implemented full=reference,lite=reference,quickfix=off *=reference
/gbm.push gbm-comprehensive-review phase4 implemented full=reference,lite=reference,quickfix=off *=reference
/gbm.push gbm-security-review phase4 implemented full=reference,lite=reference,quickfix=off *=reference

---

# TOPIC: overview

```
GoBuildMe Help

GoBuildMe is an artifact-driven system organized in four planes:
  Context (governance, personas, architecture) → Intent (request/spec/plan/tasks)
  → Evidence (verification, progress) → Control (gates, review/push)

Feature approvals:
  Feature-owned questions are front-loaded into /gbm.request, /gbm.lite.request,
  or /gbm.quickfix intake. Later phases resolve from evidence and locked decisions.
  PR slicing is decided in that opening intake window.

Start:
  /gbm getting-started
  /gbm workflow
  /gbm commands

Topics:
  getting-started, workflow, commands, personas, qa, design-handoff, architecture,
  testing, quality-gates, policies, workspace, skills, review,
  connectors, lessons, spec-semantics, profiles, plugins, eval,
  proof-of-truth

Core commands:
  gobuildme init --here, /gbm.request, /gbm.specify, /gbm.plan, /gbm.tasks,
  /gbm.implement, /gbm.verify (verify), /gbm.review, /gbm.push

Adaptive commands:
  /gbm.discover, /gbm.iterate (full mode only), /gbm.resume

Gate inspection:
  gobuildme gates status              Show enforcement types and runtime owners

Key docs:
  docs/handbook/system-guide.md       Definitive system reference
  docs/reference/gate-inventory.md    Canonical gate registry
  docs/reference/artifact-plane.md    Artifact producer/consumer map
```

---

# TOPIC: getting-started

```
Getting Started

Before workflow commands:
  No .gobuildme yet?    gobuildme init --here
  Already initialized?  gobuildme upgrade
  CLI itself outdated?  gobuildme upgrade --cli

Stage A: Standards + Context Baseline
  gobuildme init --here
  (/gbm.setup remains available for compatibility repair or refresh)

Stage B: Select workflow tier
  Quickfix: /gbm.quickfix "description"
  Lite:     /gbm.lite.request -> /gbm.lite.plan -> /gbm.lite.implement -> /gbm.lite.push
  Full:     /gbm.request -> ... -> /gbm.push

Stage C: Mid-feature pivots
  Scope changed?       /gbm.iterate (full mode only)
  Session interrupted? /gbm.resume
  Unsure next step?    /gbm.discover
```

---

# TOPIC: workflow

```
Spec-Driven Workflow

Bootstrap (once per local repo):
  1. gobuildme init --here
     (writes local constitution baseline, persona default, project context, and readiness state)
  2. /gbm.setup
     (optional compatibility repair or refresh when bootstrap drift must be reconciled)

Feature flow:
  3. /gbm.request
  4. /gbm.specify
  5. /gbm.clarify
  6. /gbm.plan
  7. /gbm.tasks
  8. /gbm.analyze
  9. /gbm.implement
 10. /gbm.verify   (verify: proof + governance + evidence)
 11. /gbm.review
 12. /gbm.push

Anytime:
  /gbm.discover, /gbm.iterate (full mode only), /gbm.resume

Approval window:
  /gbm.request owns normal feature approvals (PR slicing, unresolved material conflicts,
  additional references). After request intake closes, later phases continue or stop
  only for true human-action blockers.
```

---

# TOPIC: personas

```
Personas

Use /gbm.persona to set role.
Examples: architect, backend_engineer, frontend_engineer, fullstack_engineer,
qa_engineer, data_engineer, data_scientist, ml_engineer, sre,
security_compliance, maintainer, product_manager.

Precedence (workspace mode, enforced by preflight scripts):
  1. Feature-level persona ($FEATURE_DIR/persona.yaml → feature_persona)
  2. Repo-level default (.gobuildme/config.yaml → personas.default_persona)
  3. Workspace-level default (workspace root .gobuildme/config.yaml → personas.default_persona)

Manuals:
  .gobuildme/gobuildme-docs/personas/<name>-manual.md
```

---

# TOPIC: qa

```
QA Workflow

/gbm.qa.scaffold-tests -> /gbm.qa.plan -> /gbm.qa.tasks
-> /gbm.qa.generate-fixtures -> /gbm.qa.implement -> /gbm.qa.review-tests

Targets:
  Unit 90%, Integration 95%, E2E 80%, AC traceability 100%
```

---

# TOPIC: design-handoff

```
Design handoff (Figma to PR)

For designers / design systems: implement a Figma frame with repo tokens, audit, optional datamap for engineering wire-up, then open a PR for developers.

Prerequisites:
  - Fill .gobuildme/memory/design-handoff.defaults.yaml (packages, TOKEN_USAGE, OUTPUT_PATH required — OUTPUT_PATH can be a shared parent or a single leaf; build-notes.md and code live in a per-feature leaf folder, e.g. parent tabs/ + today-tab/; pass leaf path or slug in args when needed; optional FIDELITY_MIN)
  - Fill .gobuildme/memory/design-handoff.context.md (narrative rules + Figma URL handoff trigger)
  - Root AGENTS.md should point agents at UI rules
  - Figma MCP for build and audit; optional for datamap (code-first)
  - STORYBOOK_VERIFY true: agent writes colocated stories only; start Storybook and compare per team onboarding (not configured in YAML)

Chain:
  /gbm.design.figma.build   Figma URL + optional leaf path or feature slug (when OUTPUT_PATH is a parent); build-notes.md in the leaf folder next to TS/CSS
  /gbm.design.figma.audit   Same leaf folder; audit.md; pass leaf path if multiple handoffs under one parent
  /gbm.design.datamap Optional after PASS; datamap.md in leaf folder
  /gbm.design.pr      PR + pr-notes.md + pr-url.txt in leaf folder; one-line datamap path if present

Single session: you may follow the same steps in one chat without typing each slash command.

Docs:
  .gobuildme/gobuildme-docs/handbook/design-to-code-handoff.md
  (Maintainers: same handbook + templates/commands/design.figma.build.md, design.figma.audit.md, design.datamap.md, design.pr.md in the GoBuildMe source repo)
```

---

# TOPIC: commands

```
Commands

Local bootstrap (once per local repo):
  gobuildme init --here  One-time local bootstrap (constitution baseline + persona + project context)
  /gbm.constitution    Edit project constitution
  /gbm.persona         Set project/feature persona
  /gbm.architecture    Document architecture (recommended for existing codebases)

Full workflow:
  /gbm.request -> /gbm.specify -> /gbm.clarify -> /gbm.plan -> /gbm.tasks
  -> /gbm.analyze -> /gbm.implement -> /gbm.verify -> /gbm.review -> /gbm.push

Lite workflow (3-5 files, ≤100 LoC):
  /gbm.lite.request -> /gbm.lite.plan -> /gbm.lite.implement -> /gbm.lite.push

Quickfix (1-2 files, ≤50 LoC):
  /gbm.quickfix "description"

Discovery (high uncertainty):
  /gbm.discover → /gbm.request → /gbm.patterns → /gbm.specify
  → /gbm.assumptions → /gbm.validate → /gbm.plan

Anytime:
  /gbm.iterate         Scope change mid-feature (full mode only; blocked for lite/quickfix)
  /gbm.resume          Resume interrupted session
  /gbm.discover        Explore before committing to approach
  /gbm.lessons         Manage lessons learned

QA workflow:
  /gbm.qa.scaffold-tests -> /gbm.qa.plan -> /gbm.qa.tasks
  -> /gbm.qa.generate-fixtures -> /gbm.qa.implement -> /gbm.qa.review-tests

PM workflow:
  /gbm.pm.discover -> /gbm.pm.validate-problem -> /gbm.pm.research
  -> /gbm.pm.interview -> /gbm.pm.prd -> /gbm.pm.stories
  -> /gbm.pm.align -> /gbm.pm.handoff

Design handoff (Figma to PR):
  /gbm.design.figma.build -> /gbm.design.figma.audit -> [/gbm.design.datamap] -> /gbm.design.pr
  (see /gbm help design-handoff; datamap optional when engineering needs a wire-up map)

Validation:
  /gbm.validate-constitution, /gbm.validate-architecture,
  /gbm.validate-conventions, /gbm.analyze, /gbm.preflight,
  /gbm.ready-to-push

Workspace (multi-repo):
  gobuildme workspace scan|init|status|branch|commit|push|review
  gobuildme workspace prs sync|status
  gobuildme workspace meta-check

Gate inspection:
  gobuildme gates status        Show all gates with enforcement type and owner
  gobuildme gates status --json Machine-readable gate output

Utilities:
  /gbm.design          Architecture design exploration
  /gbm.document        Generate documentation
  /gbm.checklist       Custom checklists
  /gbm.onboard         Team onboarding guide
  /gbm.branch-status   Feature branch status
  /gbm.ci-setup        CI/CD configuration
  /gbm.fact-check      Verify claims against codebase
  /gbm.upload-spec     Upload spec to S3
```

---

# TOPIC: architecture

```
Architecture Help

Run /gbm.architecture for existing codebases before complex feature work.
Outputs to .gobuildme/docs/technical/architecture/

Architecture intelligence pipeline:
  1. Data collection — scans codebase across 10 sections
  2. Doc generation — up to 12 files including Mermaid diagrams
  3. Validation — citation contracts (file_path[:symbol])

Freshness tracking:
  check-architecture-freshness.sh → CURRENT:<count> | STALE:<count> | UNKNOWN:<reason>
  architecture_gate_mode controls push-time enforcement (off/warn/block)

Key files: system-analysis.md, technology-stack.md, security-architecture.md,
  data-architecture.md, component-architecture.md, architecture-summary.md

Dual memory system:
  grounding-context.md — static patterns/baselines (quarterly promotion)
  lessons-learned.md — dynamic insights (auto-capture, max 3/feature)
```

---

# TOPIC: testing

```
Testing Help

Feature path: /gbm.verify
QA path:      /gbm.qa.* commands

TDD enforcement (tdd_mode):
  off    No guardrails
  warn   Advisory warnings on suspicious test modifications
  batched Slice-bound RED/GREEN/REFACTOR evidence with explicit tradeoff justification
  strict Block in full and lite modes

Coverage gate (coverage_gate_mode):
  off/warn/strict — enforced at push time via ready-to-push.sh

Evidence gate (evidence_gate):
  Passed verification items must have verification_evidence
  off/warn/block — enforced at push time

Default coverage guidance varies by persona.

Early artifact validation:
  validate-early-artifacts.sh --phase request  Request structure + references capture
  validate-early-artifacts.sh --phase specify  AC testability lint
  validate-early-artifacts.sh --phase tasks    Orphan requirement detection
```

---

# TOPIC: quality-gates

```
Quality Gates & Gate Taxonomy

Every gate has an enforcement type:
  Deterministic [D]  Script reads config, enforces block/warn/off
  Hybrid [H]         Script + template instructions together
  Behavioral [B]     Template guidance only (AI agent interprets)

Key gates (run 'gobuildme gates status' for full table):
  task_completion_gate  [D] block  All tasks [x] before review/push
  evidence_gate         [D] warn   Passed items need verification_evidence
  proof_of_truth_gate   [D] warn   Passed items need resolvable proof
  runtime_reality_gate_mode [D] warn Runtime evidence for executable end-state work
  same_command_review_mode [B] warn Review command-owned outputs before success
  carry_forward_review_mode [B] warn Re-review prior outputs in next command
  post_push_ci_mode     [B] warn   Check/fix reachable PR CI after push
  post_push_pr_review_mode [B] warn Run PR/security review closure after push
  tdd_mode              [H] strict Test-first + script guardrails (`batched` allowed for greenfield/bootstrap slices)
  coverage_gate_mode    [D] warn   Code coverage thresholds
  code_quality_gate     [D] warn   Lint + type-check at push
  architecture_gate_mode[H] warn   Freshness + validation at push
  dod_mode              [B] warn   Multi-dimensional DoD (template only)

Primary checkpoints:
  /gbm.specify -> spec quality (gbm-spec-quality skill)
  /gbm.plan    -> plan quality gate (checker status, no code bodies)
  /gbm.implement -> task/TDD discipline
  /gbm.verify -> coverage + AC traceability
  /gbm.review -> security/quality/adversarial checks + evidence
  /gbm.push -> ready-to-push (task, evidence, coverage, code quality, architecture, proof, runtime)

Early artifact validation:
  validate-early-artifacts.sh --phase request|specify|plan|tasks|analyze
  Checks: request structure, placeholders, required sections, AC testability, orphan requirements

Governance runner (programmatic gate evaluation):
  gobuildme governance run                         Evaluate all gates
  gobuildme governance run --feature auth --json   Gates for a specific feature
  gobuildme governance run --workflow-mode lite     Evaluate gates for strict-lite delivery

Project diagnostics:
  gobuildme diagnose                    Full project health check
  gobuildme diagnose --feature auth     Check a specific feature
  Checks: manifest, scripts, artifacts, verification, resume-state staleness

Docs: docs/reference/gate-inventory.md, docs/reference/governance.md
```

---

# TOPIC: policies

```
Policy Engine — Layered Governance for AI Coding Agents

Structure:
  .gobuildme/policies/layers/org.md       Org rules (locked, system-managed)
  .gobuildme/policies/layers/project.md   Project rules (user-editable)
  .gobuildme/policies/constitution.md     Effective constitution (generated)

CLI Commands:
  gobuildme policies merge       Merge layers into effective constitution
  gobuildme policies validate    Check feature artifacts against principles
  gobuildme policies analyze     Detect layer conflicts before merge
  gobuildme policies sync        Pull remote layers (git/HTTP/MCP)
  gobuildme policies list        Discover areas, layers, principles

Workflow Integration:
  /gbm.constitution  → edits layers/project.md, runs merge
  gobuildme init --here → creates baseline project layer, merges constitution, writes local bootstrap state
  /gbm.review        → runs policy validation
  /gbm.push          → preflight policy check

Filtering:
  --layer org|project  --area security|i18n  --stage spec|plan

See: docs/reference/policy-engine.md
```

---

# TOPIC: user-responsibility

```
Approval Model

Running next command implies approval of previous artifact.
Review artifacts before advancing.
```

---

# TOPIC: workspace

```
Workspace Help

Core commands:
  gobuildme workspace scan [--detect-deps]     Discover repos (+ dependency candidates)
  gobuildme workspace init                     Initialize child repos
  gobuildme workspace status [--repos ...]     Show repo status and workflow mode
  gobuildme workspace branch [--repos ...] [--yes]   Create feature branches

Commit / Push / Review:
  gobuildme workspace commit [--repos ...] [--yes] [--check-impact]
  gobuildme workspace review [--repos ...] [--scope <id>]
  gobuildme workspace push   [--repos ...] [--scope <id>] [--force] [--yes]

PR linkage:
  gobuildme workspace prs sync   --scope <id> [--repos ...] [--create-missing]
  gobuildme workspace prs status --scope <id>

Hygiene:
  gobuildme workspace meta-check [--fix]       Validate workspace root git state

Common flags:
  --repos <paths>    Limit to specific repos (all mutating + read commands)
  --yes              Skip interactive confirmation (branch/commit/push)
  --force            Override review gate (push only)
  --scope <id>       Review/push scope for artifact lookup
  --json             Machine-readable output

Cross-repo epic convention:
  branch = <epic>--<slice>
  registry = .gobuildme/specs/epics/<epic>/slice-registry.yaml

Artifacts:
  .gobuildme/workspace-reviews/<scope>.json    Review results
  .gobuildme/workspace-prs/<scope>.json        PR linkage state

Dependencies:
  Declare in config.yaml: workspace.repos[].dependencies
  gobuildme workspace scan --detect-deps     Propose candidates
  gobuildme workspace commit --check-impact  Advisory on dependents
  Docs: .gobuildme/gobuildme-docs/workspace-dependencies.md

Context budget:
  GOBUILDME_CONTEXT_MAX_REPOS=5 (default)    Max repos loaded in context
  Excess repos are trimmed; preflight JSON shows truncated/dropped_repos

Mode-aware behavior (per-repo):
  full      All workspace gates enforced
  lite      Same workspace enforcement as full mode
  quickfix  Workspace readiness advisory-only
```

---

# TOPIC: spec-semantics

```
Spec Semantics

System spec:
  .gobuildme/<canonical_dir>/<capability>/spec.md

Delta spec:
  $FEATURE_DIR/<delta_dir_name>/<capability>/spec.md
  (resolved from spec_semantics.delta_dir_name)

Common harness commands:
  spec-status, spec-validate, spec-consistency, spec-diff, spec-archive, spec-dashboard, spec-migrate

Workflow touchpoints:
  /gbm.specify -> generate deltas
  /gbm.review  -> consistency/validate gates
  /gbm.push    -> post-merge archive reminder
```

---

# TOPIC: profiles

```
Operating Profiles

Profiles tune gate strictness, ceremony level, and defaults for different team contexts.

Available profiles:
  solo        Compact ceremony; late-phase truth/quality gates still enforce
  team        Balanced gates; recommended for most teams (default)
  enterprise  Strict gates; full audit trail required
  regulated   Maximum enforcement; strictest defaults across active gates

Usage:
  gobuildme init my-project --ai claude --profile team
  gobuildme config profile show
  gobuildme config profile set <name>
```

---

# TOPIC: plugins

```
Language Plugins

Optional plugins add language-specific linting, test runners, and coverage extractors.

Commands:
  gobuildme config plugins list                 Show available plugins
  gobuildme config plugins --enable <name>      Enable a plugin
  gobuildme config plugins --disable <name>     Disable a plugin

Plugins do not change core workflow — they extend tool integration at
run-format, run-lint, run-tests, and coverage extraction points.
```

---

# TOPIC: eval

```
Eval Harness — Release Confidence

Aggregates gate results, test coverage, and artifact completeness into a
go/no-go release-confidence score.

Commands:
  gobuildme eval run [--feature <name>] [--json]   Run evaluation
  gobuildme eval report                            Show latest report

Scoring:
  GREEN   All gates pass, coverage met, artifacts complete
  YELLOW  Advisory warnings present
  RED     Blocking gate failures
```

---

# TOPIC: proof-of-truth

```
Proof-of-Truth Gate

Verification proof requirement for full and lite delivery: every acceptance
criterion must have machine-checkable evidence before push proceeds.

Enforcement:
  Uses workflow_enforcement.proof_of_truth_gate in full and lite modes.
  Quickfix skips the gate entirely.

Evidence sources:
  verification-matrix.json — verification_evidence field per AC
  Test results, screenshots, CLI output logs

See: docs/reference/gate-inventory.md
```

---

# TOPIC: skills

```
Skills System

GoBuildMe skills are reusable guidance, analysis, review, and support modules.
Some are invoked by workflow commands; others are direct reference or support skills.
Each skill is a SKILL.md file read and executed by the AI agent.
Preferred invocation path: use the agent `Skill` tool first, then fall back to direct `SKILL.md` loading only when the active agent lacks that tool.

Skill categories:
  Review:        gbm-code-review, gbm-security-review, gbm-adversarial-review,
                 gbm-quality-review, gbm-comprehensive-review, gbm-click-path-audit
  Discovery:     gbm-architecture-discovery, gbm-pattern-discovery, gbm-research,
                 gbm-research-codebase
  Validation:    gbm-spec-quality, gbm-design-quality, gbm-plan-review,
                 gbm-task-validator, gbm-validate-architecture-docs,
                 gbm-validate-constitution, gbm-validate-conventions
  Context:       gbm-architecture-review, gbm-assumption-extractor,
                 gbm-clarification-questions, gbm-fact-check
  Generation:    gbm-design-document, gbm-test-generator, gbm-governance
  Engineering:   gbm-visual-ideation, gbm-visual-design-review,
                 gbm-browser-testing, gbm-performance-optimization
  Integration:   gbm-connectors, memex, gbm-workflow,
                 gbm-runtime-troubleshooter,
                 gobuildme-lessons, gobuildme-multi-repo

Usage split:
  gbm-workflow                Normal GoBuildMe usage, mode selection, next-step recovery
  gbm-runtime-troubleshooter  GoBuildMe-caused command/hook/validator/control-plane failures

Most skills are analysis-only. Common tool profiles:
  Read/Glob/Grep only: most review, validation, and context skills
  + WebSearch/WebFetch: gbm-fact-check
  + Bash/WebSearch/WebFetch: gbm-research
  + Bash/WebFetch: gbm-connectors
  + Bash: gbm-governance, memex
  Orchestration: gbm-comprehensive-review uses Agent/Skill/Bash
  Writes files: gbm-test-generator uses Write/Edit

See: docs/handbook/review-system.md, skills/*/SKILL.md
```

---

# TOPIC: review

```
Review System

/gbm.review runs multiple independent review skills then optionally
orchestrates via gbm-comprehensive-review for cross-checking.

Review stack:
  1. gbm-quality-review     Completeness, AC coverage, test traceability
  2. gbm-code-review        8-pass: security, correctness, performance,
                             concurrency, API design, maintainability,
                             AI slop detection, repo patterns
  3. gbm-security-review    OWASP Top 10, 6 security domains
  4. gbm-adversarial-review Hidden failure modes, AI agent risks
  5. gbm-comprehensive-review (orchestrator)
     - Dispatches external reviewers (coderabbit, security-vulnerability-scanner)
     - Scores consensus across independent reviewers
     - Produces severity-first merged report + dimension appendix

Gate: COMPREHENSIVE_REVIEW: PASS | NEEDS_ATTENTION | BLOCKED
Output: review-summary.md, review-details.md, raw/<reviewer>.md

External plugins (optional, install for broader coverage):
  /install-plugin coderabbit
  /install-plugin code-review
  /install-plugin pr-review-toolkit
  /install-plugin security-guidance

See: docs/handbook/review-system.md
```

---

# TOPIC: connectors

```
Connectors and Reference Resolution

Resolve external references (issue IDs, PR links, doc URLs) into context.

Supported providers:
  GitHub           Issues, PRs, discussions
  Jira             PROJ-123 style issue keys
  Linear           Issue IDs, team prefixes (new in v0.48.0)
  ClickUp          Task IDs and URLs
  Slack            Channel and thread links
  Google Workspace Doc/Sheet/Slide URLs

Setup:
  Recommended: MCP server per provider (auto-detected)
  Alternative: CLI tools or direct API tokens

Usage:
  References in request.md/spec.md are auto-classified and resolved.
  Missing provider auth → graceful degradation with warning.

See: docs/handbook/connectors-and-reference-resolution.md
```

---

# TOPIC: lessons

```
Lessons Learned and Governed Memory

Two-layer organizational memory:

Layer 1: Lessons Learned (dynamic)
  Auto-captured during implement/verify/review phases.
  Max 3 per feature, HIGH/MEDIUM severity only.
  Slash-command: /gbm.lessons list | add | promote | archive
  Markdown log: .gobuildme/docs/technical/architecture/lessons-learned.md

Layer 1b: Structured Lessons (machine-readable)
  Structured store: .gobuildme/lessons/structured-lessons.json
  CLI: gobuildme lessons list | add | promote | archive

Lesson Candidates (curated queue)
  Candidate queue: .gobuildme/lessons/candidates.jsonl
  CLI: gobuildme lessons candidates | gobuildme lessons accept | gobuildme lessons reject | gobuildme lessons merge | gobuildme lessons explain
  Candidates require explicit curation before becoming full lessons.

Layer 2: Grounding Context (static, curated)
  Promoted from lessons or auto-updated on complexity variance.
  Baselines, patterns, anti-patterns for the project.

Governed Memory (memex skill):
  Persistent memory API for cross-session knowledge.
  Lookup modes: reviewer_focus, anti_pattern, convention, invariant.
  Analysis-only in review commands (no mutations without user request).

See: docs/handbook/lessons.md
```

---

# ERROR: Topic Not Found

```
Topic not found: {topic}

Valid topics:
  overview, getting-started, workflow, personas, qa, design-handoff, commands,
  architecture, testing, quality-gates, policies,
  user-responsibility, workspace, skills, review, connectors,
  lessons, spec-semantics, profiles, plugins, eval, proof-of-truth

Examples:
  /gbm
  /gbm getting-started
  /gbm.help commands
```
