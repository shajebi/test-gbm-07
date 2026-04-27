---
description: "Guided first-run walkthrough. Picks a small real task from the repo and runs one end-to-end cycle with narrated decisions. Routes new users through the right workflow tier."
artifacts:
  - path: ".gobuildme/onboarding/onboarding-log.md"
    description: "Record of the guided onboarding session: task chosen, tier selected, decisions narrated"
---
## Output Style Requirements (MANDATORY)

- Narrate each decision step briefly (1-2 sentences)
- Use tables for tier selection guidance
- Stop and ask the user at each human-action checkpoint — never auto-advance
- See `$GBM_ROOT/.gobuildme/templates/_concise-style.md` for full style guide

User input (optional — specify a task or area to explore):

$ARGUMENTS

---

## Purpose

This is the guided first-run workflow. It walks you through one complete cycle of GoBuildMe on a small real task in this repository. You will make real decisions with narrated guidance at each step — no docs-switching required.

**Who this is for**: First-time GoBuildMe users, onboarding new team members, or anyone who wants a hands-on introduction to the workflow.

---

## Step 1: Pick a task

If `$ARGUMENTS` contains a task description, use it directly and skip selection.

Otherwise, scan the codebase for 3 candidate small tasks:
- Existing TODO comments (`// TODO`, `# TODO`, `TODO:`)
- Small bug reports mentioned in recent commits (last 5 commits)
- Missing tests for existing functions (≤50 LoC functions without test coverage)

Present candidates as a numbered list and ask:

```
Which task would you like to use for this walkthrough?

1. <task description> — <file:line>
2. <task description> — <file:line>
3. <task description> — <file:line>

Type a number or describe your own task.
```

**Checkpoint type: human-action** (required user selection before continuing).

---

## Step 2: Assess scope and select tier

Analyze the chosen task:

| Dimension | Assessment |
|---|---|
| Files likely changed | <N> |
| Estimated LoC | <range> |
| Risk level | Low / Medium / High |

Recommend a tier with narration:

```
Tier Recommendation: <Quickfix / Lite / Full>

Why: <1-2 sentences explaining the choice based on scope>

Tier guide:
  Quickfix  ≤50 LoC, 1-2 files   → /gbm.quickfix "<description>"
  Lite      ≤500 LoC, 3-5 files  → /gbm.lite.request → plan → implement → push
  Full      >500 LoC or complex  → Full SDD workflow

Staged adoption note:
  You don't have to use the full workflow for every task.
  Stage A: Use constitution + architecture only (standards/context baseline)
  Stage B: Add selective commands as complexity grows
  Stage C: Full SDD lifecycle for high-risk or team-coordinated work
```

Ask: "Does this tier feel right, or would you like to adjust?" (**human-verify checkpoint** — user can confirm or redirect).

---

## Step 3: Run the chosen tier (narrated)

### If Quickfix tier selected:

Narrate each action:
```
Running: /gbm.quickfix "<task>"

What's happening:
  1. Validating scope (1-2 files, ≤50 LoC)
  2. Making the change
  3. Running quick quality check
  4. Creating commit

No spec artifacts created — this is the fastest path for small, well-understood changes.
```

Run `/gbm.quickfix` with the task description. Pause after completion and show the result.

### If Lite tier selected:

Narrate each command as it runs:
```
Step 1/4: /gbm.lite.request
  → Creates request.md (scope and success criteria)
  → Tip: Keep scope tight — Lite works best for 3-5 files

Step 2/4: /gbm.lite.plan
  → Creates plan.md (implementation approach, no full spec needed)

Step 3/4: /gbm.lite.implement
  → Runs implementation task-by-task
  → Context is reset between tasks to stay focused

Step 4/4: /gbm.lite.push
  → Runs quality gates + creates PR
```

Run each command in sequence, pausing between steps to show artifact state.

### If Full tier selected:

Show the full workflow with narrated checkpoints:
```
Full workflow:
  gobuildme init --here → /gbm.request → /gbm.specify → /gbm.clarify
  → /gbm.plan → /gbm.tasks → /gbm.analyze
  → /gbm.implement → /gbm.verify → /gbm.review → /gbm.push

For this walkthrough, we'll run the first three steps to show the pattern.
Run the remaining steps when ready.
```

Run `/gbm.request`, `/gbm.specify`, `/gbm.plan` with narration. Pause after plan and show next steps.

---

## Step 4: Write onboarding log

Write `.gobuildme/onboarding/onboarding-log.md`:

```markdown
# Onboarding Session Log

Date: <timestamp>
Task: <task description>
Tier selected: <Quickfix / Lite / Full>
Reason: <1-2 sentence rationale>

## Commands run
- <command> — <outcome>

## Decisions made
- <decision> — <rationale>

## Next steps
- <suggested next task or workflow to explore>
```

---

## Step 5: Summary

Print:

```
Onboarding Complete

Task:   <task description>
Tier:   <tier>
Result: <outcome — committed / PR created / artifacts created>

Key takeaways:
  1. Choose your tier by task size — not habit
  2. /gbm.iterate if scope changes mid-flight (full mode only)
  3. /gbm.resume if session is interrupted
  4. /gbm.help <topic> for any command details

Suggested next:
  → Try a Lite or Full workflow for a real feature
  → Run gobuildme init --here if the repo has not been bootstrapped locally yet
  → Check /gbm.help getting-started for the staged adoption path
```

---

## Partial-adoption note (always print)

```
GoBuildMe supports staged adoption — you don't have to use everything at once:

Stage A: constitution + architecture only (baseline standards, no workflow coupling)
Stage B: selective command adoption (add commands as your team grows confidence)
Stage C: full SDD lifecycle (maximum quality gates and traceability)

Exploratory / hypothesis work can stay outside GoBuildMe and re-enter via /gbm.patterns
or /gbm.request when it becomes a specified feature.
```
