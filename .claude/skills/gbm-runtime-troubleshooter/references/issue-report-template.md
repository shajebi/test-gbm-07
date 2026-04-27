# GoBuildMe Bug Report Template

Use this template only when the user explicitly asks to draft or file an issue.

## Title

Short, specific summary naming the failing workflow/command and the broken behavior.

## Affected Surface

- workflow family or standalone command
- command(s), validator(s), hook(s), or script(s)
- agent and script type if relevant
- GoBuildMe version and install path

## Reproduction

1. repo state and prerequisites
2. exact command(s) run
3. any required flags, branch names, or environment variables
4. whether the issue reproduces after rebuild/reinstall/replay

## Expected Behavior

Describe the canonical product behavior that should have occurred.

## Actual Behavior

Describe the observed failure without relying on narration alone.

## Canonical Evidence

List the strongest machine-owned artifacts first:

- validation/checker/history files
- readiness/resume-state artifacts
- generated script/template paths
- CLI validator output
- supporting log excerpts only after canonical artifacts

## Root Cause

Name the GoBuildMe source modules or generated surfaces responsible for the bug.

## Proposed Fix Direction

Summarize the smallest defensible source-side fix.

## Regression Risks

List the workflows, modes, personas, or artifact planes that could regress.
