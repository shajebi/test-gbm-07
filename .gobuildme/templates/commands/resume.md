---
description: "Show feature progress status and recommend the next command. Replaces manual orientation."
scripts:
  sh: scripts/bash/resume-status.sh
  ps: scripts/powershell/resume-status.ps1
artifacts:
  - path: "(console output)"
    description: "Compact progress dashboard with next command recommendation"
---

<!-- Workspace overlay: If MODE from preflight context is workspace or monorepo,
     and templates/workspace-partials/resume.md exists, include its content. -->

## Output Style Requirements (MANDATORY)

- Compact dashboard format — scannable in 10 seconds
- Tables for artifacts, single-line for metrics
- No extra file reads — script provides everything needed
- All arrays must be iterated element-by-element (never print raw JSON arrays)

## Step 0: Track Command Start

1. Track command start:
   - Run `.gobuildme/scripts/bash/get-telemetry-context.sh --track-start --command-name "gbm.resume" --quiet` from repo root.
   - **CRITICAL**: Capture the JSON output and extract the `command_id` field. Store this value - you MUST use it in the final step for track-complete.
   - Example: If output is `{"command_id": "abc-123", ...}`, store `command_id = "abc-123"`
   - Initialize error tracking: `script_errors = []`

## Step 1: Load Status

Run `{SCRIPT}` and parse the JSON output.

**If `error` key is present** (no feature directory):
1. Display the error message
2. If `available_features` array is non-empty, display: "Available features:" followed by each entry on its own line
3. Suggest: "Switch to a feature branch or run `/gbm.request` to start a new feature."
4. **STOP** — do not continue to Steps 2-3

**If `warning` key is present** (protected branch):
1. Display the warning message
2. If `available_features` array is non-empty, display: "Available features:" followed by each entry on its own line
3. **CONTINUE** to Steps 2-3 (resume is read-only, safe to render summary)

## Step 2: Render Dashboard

Using ONLY the JSON fields from Step 1, render this compact summary:

```
FEATURE: <extract feature name from feature_dir path — last path component>
Persona: <persona>  |  Mode: <mode>  |  Workflow: <workflow_mode>  |  Progress: <completed>/<total> (<percentage>%)
Artifacts: <mode-dependent — see below>
Git: <"Clean" if has_uncommitted_changes=false, else "N uncommitted changes">
```

Where `[x]` means artifact exists and `[ ]` means missing, based on the `artifacts` object booleans.

**Artifacts line by workflow_mode**:
- **`"full"`**: `[<x or space>]request  [<x or space>]spec  [<x or space>]plan  [<x or space>]tasks`
- **`"lite"`**: `[<x or space>]request  [<x or space>]plan  [<x or space>]tasks` (no spec — optional for lite)
- **`"quickfix"`**: `[<x or space>]request  [<x or space>]quickfix-log` (using `artifacts.quickfix_log`)

**If `participants` is non-empty**, show:
```
Participants: <participants>
```

**If `last_completed_step` is non-empty**, show:
```
Last completed step: <last_completed_step>
```

**If `current_stage` is non-empty**, show:
```
Current stage: <current_stage>
```

**If `blockers` array is non-empty**, render a "Blockers" section:
- Iterate the array and print each blocker on its own line
- Do NOT print raw JSON array syntax

**If `warnings` array is non-empty**, render a "Warnings" section:
- Iterate the array and print each warning on its own line
- Do NOT print raw JSON array syntax

**If `last_session_summary` array is non-empty**, render a "Last Session" section:
- Iterate the array and print each element on its own line
- Do NOT print raw JSON array syntax — each string element becomes one output line

**If `verification.total` exists and is greater than 0**, append:
```
Verification: <passing>/<total> ACs passing
```
**If `verification.missing_evidence` exists and is greater than 0**, append to the same line:
```
 (<missing_evidence> item(s) missing evidence)
```
So the full line reads: `Verification: 8/10 ACs passing (2 item(s) missing evidence)`
Note: `missing_evidence` counts all passed verification items (ACs + policy compliance + others), not just ACs.

**If `epic_context` is non-empty**, show:
```
Epic: <epic_context value>
```

**Phase Progress** (only show if `task_progress.total > 0`):

Branch on `workflow_mode`:
- **`"full"`**: Show per-phase breakdown. For each entry in `phase_status.phase_1` through `phase_status.phase_10` where `.total > 0`, render:
  ```
  Phase N (<name>): <done>/<total> <"done" if remaining=0, else "remaining: X">
  ```
  Phase names: 1=Analysis, 2=Setup, 3=Tests First, 4=Core Implementation, 5=Integration, 6=Polish, 7=Reliability, 8=Verify, 9=Review, 10=Release
- **`"lite"`**: Show flat task progress:
  ```
  Tasks: <task_progress.completed>/<task_progress.total> (<task_progress.percentage>%)
  ```
- **`"quickfix"`**: Show simple status:
  ```
  Status: <"Complete" if feature_pushed else "In progress">
  ```

## Step 3: Next Steps

**If `feature_pushed` is true** — mode-aware shipped message:
- **`"full"`**: `Feature shipped. Start new: /gbm.request  |  Iterate: /gbm.iterate`
- **`"lite"`**: `Lite feature shipped. Start new: /gbm.lite.request  |  Full: /gbm.request`
- **`"quickfix"`**: `Quickfix complete. Start new: /gbm.quickfix  |  Lite: /gbm.lite.request`

**If `lite_state` is `"ambiguous_pushed"`** (lite tasks done but no checkpoint available):
```
All lite tasks complete. If already pushed, start new: /gbm.lite.request. If not yet pushed: /gbm.lite.push
```
Do NOT render `last_completed_step` when `lite_state` is `"ambiguous_pushed"` (suppress it — it would be inaccurate).

**If `evidence_warning` is present and non-empty**, show before next steps:
```
⚠ <evidence_warning>
  Fix: run tests and record evidence before proceeding.
```

**If `blockers` array is non-empty and `next_command` is empty**, show:
```
Blocked — resolve the blocker(s) above before continuing.
```
Do NOT render the fallback "Status unclear" message in this case.

**If `next_command` is present and non-empty**:
1. Display the first item from `next_tasks` as the current task (if non-empty):
   ```
   Current task: <next_tasks[0]>
   ```
2. Display remaining `next_tasks` items (index 1+) if any:
   ```
   Next tasks:
     <task line 2>
     <task line 3>
     ...
   ```
3. Display recommendation:
   ```
   Next: <next_command>
   ```

If `next_command` is `/gbm.verify`, render the recommendation label as:
```
Next: /gbm.verify (verify)
```
This keeps the command id stable while surfacing the new semantics.

**If `next_command` is empty and `feature_pushed` is false and `lite_state` is not `"ambiguous_pushed"` and `blockers` is empty** (should not happen with waterfall logic, but handle gracefully):
```
Status unclear — check tasks.md manually or run /gbm.tasks
```

## Step 4: Track Command Complete

- **CRITICAL**: Use the EXACT `command_id` value you captured in Step 0. Do NOT use a placeholder or fake UUID.
- Prepare results JSON: `{"feature_dir": "<feature_dir from script>", "next_command": "<next_command>", "progress": "<completed>/<total>", "feature_pushed": <true|false>}`
- Run `.gobuildme/scripts/bash/post-command-hook.sh --command "gbm.resume" --status "success" --command-id "$command_id" --results "$results_json" --quiet` from repo root.
- If an error occurred during execution, use `--status "failure"` and add `--error "$error_msg"`.
