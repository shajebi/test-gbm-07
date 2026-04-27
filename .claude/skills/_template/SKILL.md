<!--
  CANONICAL SKILL TEMPLATE — source of truth for SKILL.md anatomy.
  Copy this file into skills/<skill-name>/SKILL.md and replace every
  placeholder (angle-bracket text) with real content.

  Classification guidance (pick one for `user-invocable`):
    always      — loaded on every session (e.g., workflow, governance)
    conditional — loaded when a specific command or gate triggers it
    reference   — loaded on-demand by the agent when the topic arises
    reactive    — loaded only in response to an explicit user request

  Sections marked REQUIRED must be present for the structural CI test
  (test_skill_structural_contract.py) to pass.
-->
---
name: <skill-name>
description: >
  <One-paragraph description of what this skill does, when it fires, and
  what value it provides. End with the non-mutation contract if the skill
  is analysis-only, e.g. "Analysis-only: does not modify files.">
user-invocable: <true | false>
allowed-tools:
  - Read
  - Glob
  - Grep
  <!-- Add Write, Edit, Bash only if the skill genuinely mutates state.
       Prefer the minimal set — most skills are analysis-only. -->
---

## GoBuildMe Context

<!--
  Role: one-sentence statement of the skill's job within the SDD workflow.
  Path resolution: explain how the skill finds GBM_ROOT, FEATURE_DIR, etc.
  Load table: list every resource the skill reads before executing.
-->

> **Role**: <Role sentence — what this skill does for which command/gate.>

**Path resolution (workspace-aware):**
- Use preflight-resolved variables when available: `GBM_ROOT`, `ARCHITECTURE_DIRS`, `CONSTITUTION_PATH`, `FEATURE_DIR`.
- Fall back to nearest `.gobuildme/` only when preflight variables are unavailable.

Load before executing (skip silently if not found):

| Resource | Path |
|----------|------|
| <Resource name> | `<path or variable reference>` |
<!-- Add rows for every file or directory the skill reads. -->

---

## Skill: <Skill Title>

<!--
  SKILL BODY — the core logic of this skill.
  Structure this section however best fits the skill's purpose:
  prerequisite checks, analysis passes, output format, gate notes, etc.
  See skills/gbm-code-review/SKILL.md for an 8-pass review example.
-->

<Skill body content goes here.>

---

<!-- REQUIRED: "When to Use" section -->
## When to Use

**Positive triggers** — invoke this skill when:
- <Trigger 1: concrete, observable condition>
- <Trigger 2>
- <Trigger 3>

**Negative exclusions** — do NOT invoke this skill when:
- <Exclusion 1: condition where a different skill or command is correct>
- <Exclusion 2>

---

<!-- REQUIRED: "Anti-Rationalization Table" section -->
## Anti-Rationalization Table

<!--
  3-6 rows. Each row pairs an excuse an agent might generate to skip
  or misuse this skill with a factual rebuttal grounded in project
  invariants. Purpose: prevent drift from the skill contract.
-->

| Excuse | Rebuttal |
|--------|----------|
| "<Plausible-sounding excuse 1>" | <Factual rebuttal citing project invariant or contract> |
| "<Plausible-sounding excuse 2>" | <Factual rebuttal> |
| "<Plausible-sounding excuse 3>" | <Factual rebuttal> |

---

<!-- REQUIRED: "Red Flags" section -->
## Red Flags

<!--
  4-8 observable behavioral signs that the skill is being misused,
  skipped, or producing unreliable output. Each flag should be
  something a reviewer or gate can detect.
-->

- <Red flag 1: observable sign of misuse or drift>
- <Red flag 2>
- <Red flag 3>
- <Red flag 4>

---

<!-- REQUIRED: "Verification / Exit Criteria" section -->
## Verification / Exit Criteria

<!--
  Checklist the agent must satisfy before declaring the skill complete.
  Each item should specify what evidence is required.
-->

- [ ] <Criterion 1> — evidence: <what proves it>
- [ ] <Criterion 2> — evidence: <what proves it>
- [ ] <Criterion 3> — evidence: <what proves it>

---

## Non-Mutation Contract

<!--
  If this skill is analysis-only, include this closing section verbatim.
  If the skill mutates files, remove this section and document the
  mutation contract in the skill body instead.
-->

This skill does not create, update, or delete files. All output is
returned in the command response for the calling command to persist.
