---
description: "Validate repository conventions (format, lint, style) without changing files."
artifacts:
  - path: ".gobuildme/validation/<feature>/conventions-validation.md"
    description: "Validation report checking code follows established project conventions"
scripts:
  sh: scripts/bash/validate-conventions.sh
  ps: scripts/powershell/validate-conventions.ps1
---
## Output Style Requirements (MANDATORY)

- Clear status messages (success/error/warning)
- File paths as inline code, not separate lines
- Error messages: one line + actionable fix
- Tables for structured data, bullets for lists
- See _concise-style.md for full style guide

### Step 1: Track command start
   - Run `.gobuildme/scripts/bash/get-telemetry-context.sh --track-start --command-name "gbm.validate-conventions" --feature-dir "$FEATURE_DIR" --parameters "$(.gobuildme/scripts/bash/build-telemetry-parameters.sh "$ARGUMENTS")" --quiet` from repo root.
   - **CRITICAL**: Capture the JSON output and extract the `command_id` field. Store this value - you MUST use it in the final step for track-complete.
   - Example: If output is `{"command_id": "abc-123", ...}`, store `command_id = "abc-123"`
   - Initialize error tracking: `script_errors = []`

### Step 2: Run prerequisite script

Run {SCRIPT}. Checks format (non-mutating), lints, and style for detected stacks; fails if violations are present.

### Step 2.5: LLM-based convention analysis

- Load `gbm-validate-conventions` from either:
  - `$SKILLS_DIR/gbm-validate-conventions/SKILL.md`
  - `skills/gbm-validate-conventions/SKILL.md`
- Run it against the codebase to detect naming, structural, and style issues
  that linters miss
- Read the skill's `## Validation Summary` section; if gate_status is WARN/FAIL,
  note caveats in the validation report
- Merge skill findings with script findings from Step 2
- If skill not found: warn `"gbm-validate-conventions skill not found -- skipping"` and continue

### Step 3: Track command complete
    - Prepare results JSON per schema `docs/technical/telemetry-schemas.md#gbm-validate-conventions` (include error details if command failed)
    - Run `.gobuildme/scripts/bash/post-command-hook.sh --command "gbm.validate-conventions" --status "success|failure" --command-id "$command_id" --feature-dir "$FEATURE_DIR" --results "$results_json" --quiet` from repo root (add `--error "$error_msg"` if failures occurred)
    - If the hook fails with "Command ID not found", you used the wrong command_id. Go back and check step 1 output.

Next Steps (always print at the end):

⚠️ **Before proceeding, review the generated content:**
- Does it align with your requirements?
- Is all necessary information captured?
- Do the decisions sound correct?

**Running the next command = approval + responsibility acceptance.** No confirmation prompt.

**Not ready?**
- Fix naming/coding convention violations in code
- Update project conventions documentation if standards changed
- Re-run `/gbm.validate-conventions` after fixes to verify compliance
