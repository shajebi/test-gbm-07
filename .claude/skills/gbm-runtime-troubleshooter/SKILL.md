---
name: gbm-runtime-troubleshooter
description: >
  Diagnose GoBuildMe-caused runtime, validator, hook, readiness, packaging,
  architecture, spec-semantics, or control-plane failures. Use when generated
  /gbm.* commands or scripts disagree with canonical artifacts, when target
  repos show systemic GoBuildMe contradictions, or when a user wants the bug
  traced back to this repository and fixed here. Can also draft or file a
  GitHub issue when explicitly asked.
user-invocable: true
allowed-tools:
  - Read
  - Glob
  - Grep
  - Bash
  - Edit
  - Write
  - Skill
---

# GoBuildMe Runtime Troubleshooter

> Role: maintainer-oriented troubleshooting workflow for GoBuildMe-caused failures.
> Diagnose in the target repo first. Fix in this repository only when the bug belongs here.

## When to Use

- A generated `/gbm.*` command fails unexpectedly.
- Generated bash or PowerShell scripts fail.
- `status`, `diagnose`, `workflow-readiness`, `resume-state`, or checker artifacts disagree.
- verify/review/push surfaces conflict with canonical artifacts.
- Architecture freshness, spec semantics, or harness state looks systemically wrong.
- The user explicitly asks to debug or fix GoBuildMe itself.

**Do not use this skill when:**
- The issue is ordinary workflow misuse with a clear next `/gbm.*` command.
- The problem is confined to feature implementation or product code, not GoBuildMe behavior.
- The task is just connector lookup, governed-memory lookup, research, or multi-repo orientation.

Route those cases to `gbm-workflow`, `gbm-connectors`, `memex`, `gbm-research`, or `gobuildme-multi-repo` as appropriate.

## Anti-Rationalization Table

| Excuse | Rebuttal |
|--------|----------|
| "It's probably just a workflow mistake" | If multiple control-plane surfaces disagree, that is a product bug, not user error. |
| "Just patch the target artifact" | Hand-editing target machine-owned artifacts masks the root cause; trace and fix in the GoBuildMe source. |
| "We can skip regression tests" | Without tests, the same bug ships in the next release package. |
| "Packaging and reinstall are overkill" | If the fix touches shipped behavior, `make package` + reinstall + replay is the only way to confirm the fix reaches target repos. |

## Red Flags

- Hand-editing target-repo machine-owned artifacts instead of fixing the GoBuildMe source.
- Silently jumping from target-repo diagnosis into GoBuildMe-source maintenance without user authorization.
- Treating logs or summaries as canonical truth over machine-owned control/evidence artifacts.
- Skipping the replay step after a source fix — the fix is unverified until a target repo confirms it.

## Verification / Exit Criteria

- Root cause is identified and classified (target invalidity, stale residue, or GoBuildMe bug).
- If GoBuildMe bug: source fix is applied, regression test added, and targeted validation passes.
- `make package` succeeds if the fix affects shipped behavior.
- Replay into a target repo confirms the generated artifacts are correct.
- Bash and PowerShell parity is maintained if scripts were touched.

## Ground Rules

- Canonical machine-owned artifacts outrank logs, summaries, and chat narration.
- Do not hand-edit target-repo machine-owned artifacts as the primary fix for a GoBuildMe bug.
- Distinguish target invalidity from GoBuildMe producer/consumer defects before changing source.
- Do not silently jump from a target repo into GoBuildMe-source maintenance unless:
  - the user explicitly wants the product bug fixed, or
  - the current workspace is already the GoBuildMe source repo.

## Two Operating Contexts

### Target-Repo Diagnosis Mode

Use this mode to determine whether the problem is:

1. a real target-project invalidity
2. stale residue from old runs or upgrades
3. a GoBuildMe bug in generated assets or source logic

Inspect in this order:

1. workflow family, mode, persona, and workspace context
2. canonical control/evidence artifacts under `.gobuildme/`
3. generated scripts/templates involved in the failure
4. `gobuildme status`, `gobuildme diagnose`, and validator outputs
5. logs and human-facing summaries as supporting evidence only

### GoBuildMe-Source Fix Mode

Use this mode only after the bug is shown to belong here.

1. trace the generator and consumer in this repo
2. fix the source here, not the target artifact
3. keep bash and PowerShell parity when touching scripts
4. update docs/templates/tests with the code change
5. validate with tests, packaging, reinstall, and replay

## Cross-System Checklist

Check the system that actually owns the truth:

- workflow family: full, lite, quickfix, QA, PM, standalone
- persona effects and profile-specific gate behavior
- four artifact planes: context, intent, evidence, control
- verification system and proof-of-truth artifacts
- scope governance and slice-consistency outputs
- DoD/task completion surfaces
- policy/governance artifacts
- PR slicing and harness state
- resume/iterate/readiness/history
- lessons and governed-memory artifacts when relevant
- architecture discovery, docs, freshness, and retrieval outputs
- spec-status, spec-validate, spec-consistency, and spec-archive outputs
- workspace/root-resolution behavior in multi-repo mode

## Decision Rules

Treat the failure as a GoBuildMe bug only when evidence shows one or more of:

- producer-side artifacts contradict canonical validator rules
- generated scripts or templates violate documented contracts
- multiple control-plane surfaces claim incompatible truths for the same phase
- historical residue is not pruned or migration compatibility is broken
- replaying from a rebuilt package reproduces the same bad product behavior

## Source-Fix Loop

When the bug belongs in GoBuildMe:

1. identify the exact producer and consumer modules
2. patch the source with the smallest defensible fix
3. add or update regression tests
4. run targeted validation
5. run `make package`
6. reinstall the CLI if the fix affects shipped behavior
7. replay into a target repo and re-check the generated artifacts

## Issue Filing

File or draft a GitHub issue only when the user explicitly asks.

Before filing:

1. confirm it is a real GoBuildMe bug
2. gather exact repro steps and canonical artifact evidence
3. check for likely duplicate/open issues first

If issue filing is requested, use [references/issue-report-template.md](references/issue-report-template.md).

## Related Skills

- `gbm-workflow` for normal workflow usage and recovery
- `gbm-connectors` for authenticated provider-backed references
- `memex` when governed-memory context matters
- `gobuildme-multi-repo` when workspace/root ambiguity is part of the problem

## Output Contract

Return diagnosis, fix plan, or implementation results in the response.

Do not mutate target machine-owned artifacts unless the user explicitly asks for cleanup instead of root-cause repair.
