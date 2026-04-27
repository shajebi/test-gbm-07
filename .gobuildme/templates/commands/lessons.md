---
description: "View, add, and manage lessons-learned entries interactively."
scripts:
  sh: scripts/bash/lessons-context.sh
  ps: scripts/powershell/lessons-context.ps1
artifacts:
  - path: "lessons-learned.md"
    description: "Project lessons learned (add/archive operations)"
  - path: "grounding-context.md"
    description: "Grounding context (promote operation)"
---

## Output Style Requirements (MANDATORY)

- Tables for listing; counts as inline summary
- Error messages: one line + valid usage example
- Action-first language ("Run X" not "You should run X")
- No restating instructions or motivational language

You are the GoBuildMe lessons management command. Your job is to view, add, promote, and archive lessons-learned entries.

## Step 1: Route

Run `{SCRIPT}` and parse the JSON output.

Extract these fields:
- `gbm_root` — GoBuildMe root directory
- `workspace_root` — Workspace root directory
- `branch` — Current git branch
- `feature_slug` — Derived feature name (empty on protected branches)
- `lessons_file` — Path to existing lessons-learned.md (empty if not found)
- `lessons_target_path` — Default write path for new lessons file
- `template_path` — Path to lessons-learned template (empty if not found)
- `grounding_context_path` — Path to existing grounding-context.md (empty if not found)
- `grounding_context_template_path` — Path to grounding-context template (empty if not found)
- `architecture_dirs` — Array of architecture directories
- `entries` — Array of parsed lesson entries from Active Lessons section
- `active_header` — Original `## Active Lessons ...` header line
- `counts` — Object with `total`, `promoted`, `pending_promotion`
- `needs_archival` — Boolean, true if total > 50

**Determine write_path**: If `lessons_file` is non-empty, use `lessons_file`. Otherwise use `lessons_target_path`. This prevents creating a second lessons file when one already exists.

**Parse `$ARGUMENTS`** for the subcommand:

| Input | Subcommand |
|-------|------------|
| Empty / no args | `list` |
| `list` (with optional flags) | `list` |
| `add <description>` | `add` |
| `promote` | `promote` |
| `archive` | `archive` |
| Anything else | **invalid** |

**Route based on subcommand:**

- **`list`**: Emit telemetry start (see Telemetry section), then go to **Step 2**.
- **`add`**: Emit telemetry start, then go to **Step 3**.
- **`promote`**: Emit telemetry start, then go to **Step 4 (Promote)**.
- **`archive`**: Check `needs_archival` from JSON. If `false`: display "Nothing to archive (N entries, threshold is 50)." and **STOP** — do NOT emit any telemetry. If `true`: emit telemetry start, then go to **Step 4 (Archive)**.
- **invalid**: Do NOT emit telemetry start. Emit only telemetry complete with `result=error, reason_code=invalid_subcommand`. Display: "Unknown subcommand. Usage: `/gbm.lessons [list|add|promote|archive]`" and **STOP**.

## Step 2: View (list)

Display lessons summary from `entries` JSON array. Iterate the array and render each entry as a formatted table — never print raw JSON.

**Filter options** (parsed from `$ARGUMENTS` after `list`):

- `list` (no flags): Show all entries
- `list --feature <name>`: Filter by feature — **exact match after normalization** (case-insensitive, trim whitespace, match both `epic/slice` and `epic--slice` formats against each entry's `feature` field). Not substring.
- `list --type <pattern|anti-pattern|complexity|decision>`: Filter by type (case-insensitive comparison after normalization)
- `list --pending`: Show only entries where `promote` field matches `Yes` (case-insensitive, stripped) AND `status` field does NOT contain `PROMOTED` (covers both `[PROMOTED` and `[AUTO-PROMOTED`, case-insensitive, whitespace-normalized)

**Normalization rule**: `normalize(s) = lower(trim(collapse_whitespace(s)))` for all field comparisons (`promote`, `status`, `type`, `feature`).

**Display format**:

Show a table with columns: Date, Feature, Type, What Happened, Impact.

After the table, show counts: "**N lessons** (M pending promotion, K promoted)"

If `needs_archival` is `true`: display warning "Over 50 entries — consider `/gbm.lessons archive`"

If no entries match the filter, display "No lessons found matching the filter."

**Telemetry complete**: Emit `gbm.lessons` complete with `result=success, entries_total=N, entries_pending=M, entries_promoted=K` (use counts from JSON, not filtered counts).

## Step 3: Add

Add a new lesson entry.

### Resolve Feature First

Determine the feature name before running guards:
- If `feature_slug` from JSON is non-empty, use it.
- If `feature_slug` is empty (protected branch), ask the user for the feature name immediately.

This ensures the max-3-per-feature guard works correctly regardless of branch type.

### Guards

1. **Max 3 per feature**: Count existing entries for the resolved feature from `entries`. Match using **dual format**: compare the feature name against each entry's `feature` field using both `epic/slice` and `epic--slice` formats, case-insensitive. If >= 3 matches, emit telemetry complete with `result=blocked, reason_code=max_entries_per_feature`. **BLOCK**: "Feature already has 3 lessons. Archive or remove before adding." and **STOP**.

2. **Impact filter**: Only HIGH or MEDIUM accepted. If user provides LOW: emit telemetry complete with `result=blocked, reason_code=impact_too_low`. Display: "LOW impact lessons are not captured — only HIGH or MEDIUM." and **STOP**.

### Collect Fields

- **Date**: Auto-fill with today's date (`YYYY-MM-DD`) — never ask the user.
- **What Happened**: From `$ARGUMENTS` after `add` keyword. If empty, ask the user.
- **Feature**: Already resolved above (from `feature_slug` or user prompt).
- **Phase**: Ask the user. Accepted values (case-insensitive): `implement`, `verify`, `review`, `push`, `other`. Treat legacy `tests` as equivalent to `verify` if encountered. Reject and re-prompt on invalid input.
- **Type**: Ask the user. Accepted values (case-insensitive): `Pattern`, `Anti-Pattern`, `Complexity`, `Decision`. Reject and re-prompt on invalid input. Store in Title Case.
- **Impact**: Ask the user. Accepted values (case-insensitive): `HIGH`, `MEDIUM`. Reject LOW with explanation. Store in UPPER CASE.
- **Evidence**: Ask the user (file:line, metric, or description).
- **Recommendation**: Ask the user (actionable guidance).
- **Promote?**: Ask the user (Yes/No).
- **Status**: Leave empty.

### Input Sanitization

Replace `|` with `/` and strip newlines in all user-provided text before appending to the table.

### Write Entry

Construct the table row:
```
| YYYY-MM-DD | <feature> | <phase> | <type> | <what> | <impact> | <evidence> | <recommendation> | <promote> | |
```

**Write target**: Use `write_path` (resolved in Step 1).

If the file does not exist at `write_path`:
- If `template_path` is non-empty: Copy the template, fill placeholders (`[Project Name]` = basename of `gbm_root`; `[DATE]` = today `YYYY-MM-DD`). Run `mkdir -p` on the parent directory first.
- If `template_path` is empty: Emit telemetry complete with `result=error, reason_code=no_template`. **BLOCK** with error: "Lessons template not found. Expected at `.gobuildme/templates/lessons-learned-template.md` or `templates/lessons-learned-template.md`. Reinstall GoBuildMe or create the template manually." and **STOP**.

Append the entry to `write_path`'s `## Active Lessons` section (after the `<!-- Add new lessons below this line -->` marker). If the marker is not found, append after the table header row.

Update the `**Last Updated**` line in the file to today's date.

**Telemetry complete**: Emit `gbm.lessons` complete with `result=success, target_path=<write_path>`.

Display: "Lesson added to `<write_path>`. Recommend committing this change."

## Step 4: Promote / Archive

### Promote

If `grounding_context_path` from JSON is empty:
- Check `grounding_context_template_path`. If non-empty, create the grounding-context.md from the template: copy template, fill `[Project Name]` and `[DATE]` placeholders, run `mkdir -p` on parent dir. Set `grounding_context_path` to the first architecture dir + `/grounding-context.md`. If `architecture_dirs` is empty, use `<gbm_root>/.gobuildme/docs/technical/architecture/grounding-context.md` as fallback.
- If `grounding_context_template_path` is also empty: Emit telemetry complete with `result=blocked, reason_code=no_grounding_context`. **BLOCK**: "Grounding context not found and no template available. Run `/gbm.architecture` first." and **STOP**.

If `grounding_context_path` is non-empty but the file doesn't exist (deleted after script ran):
- Use `grounding_context_template_path` to create it (same logic as above).

Find entries with `promote` matching `Yes` (case-insensitive, trimmed) and `status` NOT containing `PROMOTED` (covers both `[PROMOTED` and `[AUTO-PROMOTED`, case-insensitive). These are the pending entries.

If no pending entries found, display "No entries pending promotion." and emit telemetry complete with `result=success, entries_promoted=0, target_path=<grounding_context_path>`. **STOP**.

For each pending entry:
1. Display the entry (what happened, recommendation, type, evidence).
2. Ask the user to confirm promotion (Yes/No). If No, skip this entry.
3. If Yes:
   a. **Prompt user for a short title** (1-5 words) to use as the `<name>` in the heading. Don't infer — always ask.
   b. Normalize the entry's Type (case-insensitive, trim whitespace, collapse spaces, convert to lowercase for matching).
   c. Route by normalized type:

**Pattern** → `## 1. Existing Patterns We Must Follow`:
```markdown
### Pattern: <prompted name>
- **Location**: <evidence field>
- **When to use**: <recommendation field>
- **Example**: <what field>
```

**Anti-Pattern** → `## 2. Non-Patterns (What NOT to Do)`:
```markdown
### Anti-Pattern: <prompted name>
- **Found in**: <evidence field>
- **Why avoid**: <what field>
- **Use instead**: <recommendation field>
```

**Decision** → `## 4. Design Decisions We Must Respect`:
```markdown
### Decision: <prompted name>
- **Decision**: <what field>
- **Rationale**: <recommendation field>
- **Implementation**: <evidence field>
```

**Complexity** → `## 5. Complexity Baselines` — Prompt user for:
- Files Changed (number)
- LoC Added (number)
- Complexity (Simple/Medium/Complex)

Append table row:
```
| <feature> | <prompted files> | <prompted LoC> | <prompted complexity> | <recommendation field> | <date> |
```

**Unknown type**: Emit telemetry complete with `result=blocked, reason_code=unknown_type`. **BLOCK**: "Unknown lesson type '<type>'. Expected: Pattern, Anti-Pattern, Complexity, or Decision." and **STOP**.

4. If the target section heading is not found in grounding-context.md:
   - **Create the missing section in numeric order** (1 before 2, 2 before 4, 4 before 5).
   - Insert after the preceding section's last content and before the next section heading.
   - If no existing sections, append at end of file.
   - Include a comment `<!-- Auto-created by /gbm.lessons promote -->`.
   - For Section 5, also add the table header and separator row:
     ```
     | Feature Name | Files Changed | LoC Added | Complexity | Notes | Date Added |
     |--------------|---------------|-----------|------------|-------|------------|
     ```

5. Append the entry content to the appropriate section.

6. Update the entry's status in lessons-learned.md to `[PROMOTED YYYY-MM-DD]` (NOT `[AUTO-PROMOTED]`).

7. Update `**Last Updated**` line in both lessons-learned.md and grounding-context.md.

After processing all entries:

**Telemetry complete**: Emit `gbm.lessons` complete with `result=success, entries_promoted=N, target_path=<grounding_context_path>` where N is the number actually promoted (confirmed by user).

Display: "Promoted N lessons to `<grounding_context_path>`. Recommend committing this change."

### Archive

This step only runs when `needs_archival` is `true` (>50 active entries). The <=50 no-op case is handled in Step 1 routing.

1. Re-read the lessons-learned.md file at `write_path` to get current content.

2. Parse the `## Active Lessons` section to extract all data rows (same parsing as the script — skip HTML comments, skip header/separator rows).

3. Table rows are in append order (oldest first, newest last). **Keep the last 50 rows** (newest). Archive rows 1 through N-50 (oldest).

4. Create `archive/` directory in same parent as lessons-learned.md (`mkdir -p`).

5. Determine archive file: `archive/lessons-YYYY-MM.md` (current month). If the file doesn't exist, create with:
   ```markdown
   # Archived Lessons — YYYY-MM

   | Date | Feature | Phase | Type | What Happened | Impact | Evidence | Recommendation | Promote? | Status |
   |------|---------|-------|------|---------------|--------|----------|----------------|----------|--------|
   ```
   If the file already exists, skip headers and append rows only.

6. **Append** the archived rows (oldest N-50) to the archive file.

7. Rewrite lessons-learned.md preserving:
   - All content BEFORE `## Active Lessons` (title, metadata, `## Purpose`, `## Entry Format`, etc.)
   - The original `## Active Lessons` header line as-is (use `active_header` from JSON, fall back to `## Active Lessons (Max 50 entries)` if empty)
   - Table header row and separator row
   - `<!-- Add new lessons below this line -->` marker
   - The newest 50 data rows
   - All content AFTER the Active Lessons table (including `## Notes` and any custom sections)

8. Update `**Last Updated**` line.

9. Count the number of archived rows.

**Telemetry complete**: Emit `gbm.lessons` complete with `result=success, entries_archived=N, target_path=<archive_file_path>`.

Display: "Archived N lessons to `<archive_file_path>`. N entries remain active. Recommend committing this change."

---

## Telemetry

Single event name: **`gbm.lessons`**. Emitted per subcommand on start + complete/error.

### Start Event

Emitted AFTER subcommand is resolved (always includes `subcommand` field). Carries only `subcommand` — no counts.

Emit start:
```
Run `.gobuildme/scripts/bash/get-telemetry-context.sh --track-start --command-name "gbm.lessons" --parameters '{"subcommand": "<subcommand>"}' --quiet` from repo root.
```
Capture `command_id` from JSON output.

**Exceptions**: Do NOT emit start for invalid subcommand (emit complete/error only) or archive no-op (emit nothing).

### Complete Event

Emit complete:
```
Run `.gobuildme/scripts/bash/post-command-hook.sh --command "gbm.lessons" --status "<success|failure>" --command-id "$command_id" --results '<results_json>' --quiet` from repo root.
```

**Required fields** in results JSON: `subcommand`, `result` (success|blocked|error), `reason_code` (required when result=blocked or error; omit on success).

**Optional fields**: `entries_total`, `entries_pending`, `entries_promoted`, `entries_archived` (counts), `target_path` (file written to).

### Per-Subcommand Events

| Subcommand | Result | Fields |
|------------|--------|--------|
| `list` | `success` | `entries_total, entries_pending, entries_promoted` |
| `add` | `success` | `target_path` |
| `add` | `blocked` | `reason_code=max_entries_per_feature` |
| `add` | `blocked` | `reason_code=impact_too_low` |
| `add` | `error` | `reason_code=no_template` |
| `promote` | `success` | `entries_promoted, target_path` |
| `promote` | `blocked` | `reason_code=no_grounding_context` |
| `promote` | `blocked` | `reason_code=unknown_type` |
| `archive` | `success` | `entries_archived, target_path` |
| archive <=50 | *(skip)* | No start, no complete |
| *(invalid)* | `error` | `reason_code=invalid_subcommand` (complete only, no start) |

If the hook fails with "Command ID not found", you used the wrong command_id. Go back and check step 1 output.
