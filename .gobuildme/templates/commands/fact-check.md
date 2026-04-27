---
description: "Fact-check research documents and validate claims against constitution standards with correction-focused guidance"
artifacts:
  - path: "$FEATURE_DIR/research/fact-check-report.md"
    description: "Complete fact-check report with verification results, quality scores, and correction suggestions"
  - path: "$FEATURE_DIR/research/claims.yaml"
    description: "All extracted claims with verification results and source citations"
  - path: "$FEATURE_DIR/research/citations.yaml"
    description: "Structured citation data with source authority tiers"
  - path: "$FEATURE_DIR/research/<source>-verified.md"
    description: "Corrected version of source document with verified claims and citations"
scripts:
  sh: scripts/bash/fact-check.sh
  ps: scripts/powershell/fact-check.ps1
---

## User Input

The user input can be provided directly by the agent or as a command argument - you **MUST** consider it before proceeding with the prompt (if not empty).

User input:

$ARGUMENTS

## Fact-Checking Workflow

### 1. Track command start
   - Run `.gobuildme/scripts/bash/get-telemetry-context.sh --track-start --command-name "gbm.fact-check" --feature-dir "$FEATURE_DIR" --parameters "$(.gobuildme/scripts/bash/build-telemetry-parameters.sh "$ARGUMENTS")" --quiet` from repo root.
   - **CRITICAL**: Capture the JSON output and extract the `command_id` field. Store this value - you MUST use it in the final step for track-complete.
   - Example: If output is `{"command_id": "abc-123", ...}`, store `command_id = "abc-123"`
   - Initialize error tracking: `script_errors = []`

### 2. Parse Context

Run `{SCRIPT}` from repo root and parse JSON output:
- `feature_dir`: Feature specs directory
- `source_file`: Document to fact-check
- `persona_id`: Active persona ID
- `constitution_path`: Constitution file path

**Note**: For single quotes in args like "I'm Groot", use escape syntax: `'I'\''m Groot'` (or double-quote: `"I'm Groot"`).

---
## Output Style Requirements (MANDATORY)

- Clear status messages (success/error/warning)
- File paths as inline code, not separate lines
- Error messages: one line + actionable fix
- Tables for structured data, bullets for lists
- See _concise-style.md for full style guide


### 3. Load Standards

**A. Load Constitution Standards** (REQUIRED):
- Read `constitution_path` Section VI: Research and Fact-Checking Standards
- Extract: Quality score definitions (A/B/C/D), source authority tiers (Tier 1/2/3/Prohibited), citation format (APA/IEEE/Chicago), archival requirements
- **Philosophy Check**: Confirm fact-checking is correction-focused, NOT blocking

**B. Load Persona Requirements** (if `persona_id` set):
- Check if persona has fact-checking requirements in `.gobuildme/config.yaml`
- If yes, read `.gobuildme/templates/personas/partials/<persona_id>/fact-check.md`
- Extract: Critical claim types, required quality levels (90%+, 100%), source tier requirements, correction patterns
- **Fallback**: Use generalist standards (constitution only) if persona config missing

---

### 4. Run fact-check skill

- Load `gbm-fact-check` from either:
  - `$SKILLS_DIR/gbm-fact-check/SKILL.md`
  - `skills/gbm-fact-check/SKILL.md`
- Run it against the source document loaded in Step 3
- The skill executes 4 phases: Claim Extraction, Verification with Corrections, Citation Generation, Report + Corrected Version
- The skill returns: claims with verification status, quality scores, citations, correction suggestions
- Read the skill's `## Validation Summary` section for gate_status
- If skill not found: warn `"gbm-fact-check skill not found"` and STOP -- fact-checking requires this skill

### 5. Persist results (owned by this command)

- Write `$FEATURE_DIR/research/claims.yaml` with all extracted claims (prepend `gate_status` from skill as YAML frontmatter)
- Write `$FEATURE_DIR/research/citations.yaml` with structured citations
- Write `$FEATURE_DIR/research/fact-check-report.md` with full report (prepend `gate_status` as YAML frontmatter)
- Write `$FEATURE_DIR/research/<source>-verified.md` with corrected version

<!-- REMOVED: Inline Phases 1-4 (claim extraction, verification, citation generation,
     report generation) moved to skills/gbm-fact-check/SKILL.md. The skill contains
     the full extraction logic. This command owns persistence only. -->

---

<!-- Old steps 4-8 (Phases 1-4) replaced by gbm-fact-check skill invocation above.
     Step numbering adjusted: old Step 9 becomes Step 6. -->

### 6. No Blocking, Only Guidance

**CRITICAL RULES**:
- ✅ **Always allow progression** - Users can proceed at any quality level
- 📊 **Quality tracking** - Scores visible in downstream commands (`/gbm.review`)
- ⚠️ **Recommendations only** - Suggest corrections but NEVER mandate
- 🎯 **Extra help for critical claims** - Persona-critical claims (CVEs, regulations, WCAG) get additional correction assistance but still don't block

**User Choice**: At every step, present 3 clear options:
- A) Accept all corrections (fastest)
- B) Selective corrections (flexible)
- C) Continue as-is (fastest, with warnings)

---

## Output Files Summary

1. **`claims.yaml`**: All extracted claims with verification results
2. **`citations.yaml`**: Structured citation data
3. **`fact-check-report.md`**: Complete yet concise report with correction suggestions
4. **`<source>-verified.md`**: Corrected version with citations

---

## Next Steps

After fact-checking completes, display:

```
✅ Fact-check complete!

Overall Quality: <GRADE> (<SCORE>/100)
Status: ✅ READY TO PROCEED

<N> claims could benefit from better sources. Review correction suggestions in fact-check-report.md.

Next steps (choose one):
A. Accept all corrections:
   cp $FEATURE_DIR/<source>-verified.md $FEATURE_DIR/<source>.md
   Then: /gbm.pm.prd (PM workflow) or /gbm.specify (general workflow) or /gbm.request (architecture workflow)

B. Review suggestions:
   cat $FEATURE_DIR/fact-check-report.md
   Then apply selective corrections and proceed with your workflow

C. Continue as-is:
   Proceed with next workflow command (/gbm.pm.prd, /gbm.specify, or /gbm.request)

Note: Research quality will be visible in /gbm.review but does NOT block PR creation.
```

### 10. Track command complete
    - Prepare results JSON per schema `docs/technical/telemetry-schemas.md#gbm-fact-check` (include error details if command failed)
    - Run `.gobuildme/scripts/bash/post-command-hook.sh --command "gbm.fact-check" --status "success|failure" --command-id "$command_id" --feature-dir "$FEATURE_DIR" --results "$results_json" --quiet` from repo root (add `--error "$error_msg"` if failures occurred)
    - If the hook fails with "Command ID not found", you used the wrong command_id. Go back and check step 1 output.

Next Steps (always print at the end):

⚠️ **Before proceeding, review the generated content:**
- Does it align with your requirements?
- Is all necessary information captured?
- Do the decisions sound correct?

**Running the next command = approval + responsibility acceptance.** No confirmation prompt.

**Not ready?**
- Correct factual errors identified in fact-check report
- Update documentation with accurate information
- Re-run `/gbm.specify` or `/gbm.plan` if fundamental assumptions were wrong
- Re-run `/gbm.fact-check` after corrections to verify accuracy
