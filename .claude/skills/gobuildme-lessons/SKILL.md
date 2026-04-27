---
name: gobuildme-lessons
description: >
  Lessons management guidance for GoBuildMe projects. Use `/gbm.lessons`
  subcommands (`list`, `add`, `promote`, `archive`) as the primary runtime
  interface. This skill is reference-only: it loads lessons context, explains
  command behavior, and routes to `/gbm.lessons` for guarded persistence.
user-invocable: true
allowed-tools:
  - Read
  - Glob
  - Grep
---

## GoBuildMe Context

> **Role**: Reference contract and context manifest for `/gbm.lessons`.
> Backing guidance for command behavior; canonical runtime logic lives in `templates/commands/lessons.md`.
> User-invocable for discovery/routing, but file mutation is owned by `/gbm.lessons`.

**Path resolution (workspace-aware):**
- Use preflight-resolved variables when available: `GBM_ROOT`, `ARCHITECTURE_DIRS`, `CONSTITUTION_PATH`, `FEATURE_DIR`.
- Architecture search order is module-level then root-level via `ARCHITECTURE_DIRS`.
- Fall back to nearest `.gobuildme/` only when preflight variables are unavailable.

Load before executing (skip silently if not found):

| Resource | Path |
|----------|------|
| Session state | `$GBM_ROOT/.gobuildme/session-state.md` |
| Constitution | `$CONSTITUTION_PATH` |
| Architecture summary | `<arch_dir>/architecture-summary.md` for each `<arch_dir>` in `ARCHITECTURE_DIRS` |
| Lessons learned | `<arch_dir>/lessons-learned.md` for each `<arch_dir>` in `ARCHITECTURE_DIRS` |
| Grounding context | `<arch_dir>/grounding-context.md` for each `<arch_dir>` in `ARCHITECTURE_DIRS` |
| Lessons archive | `<arch_dir>/archive/lessons-YYYY-MM.md` |
| Lessons command contract | `$GBM_ROOT/templates/commands/lessons.md` (repo) or `$GBM_ROOT/.gobuildme/templates/commands/lessons.md` (installed project) |

**Feature dir resolution**: Use preflight-provided `FEATURE_DIR` when available. Otherwise read `Feature directory:` from session-state.md. If unresolved, continue (non-blocking) and emit:
`"WARNING: FEATURE_DIR unresolved - lesson-to-feature matching may be less precise."`

---

# Skill Contract

Purpose: provide lessons context awareness and route operations to `/gbm.lessons` so command-level guards and telemetry remain authoritative.

### Routing rules

1. If user asks to view/filter lessons, run `/gbm.lessons` or `/gbm.lessons list ...`.
2. If user asks to add a lesson, run `/gbm.lessons add "<description>"`.
3. If user asks to promote lessons, run `/gbm.lessons promote`.
4. If user asks to archive lessons, run `/gbm.lessons archive`.

### Guardrail ownership

The `/gbm.lessons` command template owns:
- subcommand parsing and validation
- `max 3 lessons per feature` enforcement
- impact gating (HIGH/MEDIUM only)
- promotion workflows and status updates
- archival threshold behavior (>50)
- telemetry start/complete events

### Output contract

Return in command response only.

Do not create, update, or delete files as part of this skill.

When mutation is needed, instruct the caller to run `/gbm.lessons` and let that command own persistence.

### Failure contract

- If lessons artifacts are missing, return a command-level recovery hint:
  - `Run /gbm.architecture first` (to establish architecture context)
  - then `Run /gbm.lessons ...` for the requested operation
- If subcommand intent is ambiguous, ask for one of: `list`, `add`, `promote`, `archive`.

---

# Lessons Data Model (Command Runtime)

Lessons are structured observations recorded during the SDD lifecycle to capture patterns, anti-patterns, decisions, and complexity baselines.

## Entry schema (table row)

- Date (`YYYY-MM-DD`)
- Feature
- Phase (`implement|tests|review|push|other`)
- Type (`Pattern|Anti-Pattern|Complexity|Decision`)
- What Happened
- Impact (`HIGH|MEDIUM`)
- Evidence
- Recommendation
- Promote? (`Yes|No`)
- Status (empty, `[PROMOTED YYYY-MM-DD]`, or `[AUTO-PROMOTED YYYY-MM-DD]`)

## Storage layout

- `lessons-learned.md` in the resolved architecture directory
- `grounding-context.md` for promoted entries
- `archive/lessons-YYYY-MM.md` for archived rows

## Using the Scripts

### Bash (macOS/Linux)

```bash
# Collect lessons context as JSON
.gobuildme/scripts/bash/lessons-context.sh
# Standalone skill checkout fallback:
$SKILL_ROOT/scripts/lessons-context.sh
```

### PowerShell (Windows)

```powershell
# Collect lessons context as JSON
.\.gobuildme\scripts\powershell\lessons-context.ps1
# Standalone skill checkout fallback:
$env:SKILL_ROOT\scripts\lessons-context.ps1
```

Both scripts output a JSON object containing:

| Field | Description |
|-------|-------------|
| `gbm_root` | GoBuildMe root directory |
| `workspace_root` | Workspace root directory |
| `branch` | Current git branch |
| `feature_slug` | Derived feature name |
| `lessons_file` | Path to existing lessons-learned.md |
| `lessons_target_path` | Default write path for new lessons file |
| `template_path` | Path to lessons-learned template |
| `grounding_context_path` | Path to grounding-context.md |
| `grounding_context_template_path` | Path to grounding-context template |
| `architecture_dirs` | Array of architecture directories |
| `entries` | Parsed lesson entries from Active Lessons |
| `active_header` | Original `## Active Lessons ...` heading |
| `counts` | Object with total, promoted, pending_promotion |
| `needs_archival` | Boolean, true if total > 50 |
| `SKILLS_MANIFEST_PATH` | Path to `.gobuildme/skills-registry.json` |

## Integration with `/gbm.lessons` Commands

| Command | Action |
|---------|--------|
| `/gbm.lessons` | List all active lessons |
| `/gbm.lessons list` | List with optional filters (`--feature`, `--type`, `--pending`) |
| `/gbm.lessons add <description>` | Add a new lesson entry |
| `/gbm.lessons promote` | Promote pending lessons to grounding context |
| `/gbm.lessons archive` | Archive old entries (when > 50 active) |

## When to Use

| Situation | Action |
|-----------|--------|
| View or filter lessons | Run `/gbm.lessons` or `/gbm.lessons list ...` |
| Add a new lesson from a development insight | Run `/gbm.lessons add "<description>"` |
| Promote pending lessons to grounding context | Run `/gbm.lessons promote` |
| Archive old entries (when >50 active) | Run `/gbm.lessons archive` |
| Lessons artifacts are missing | Run `/gbm.architecture` first to establish context, then `/gbm.lessons` |

## Anti-Rationalization Table

| Excuse | Rebuttal |
|--------|----------|
| "Lessons are just notes" | Lessons are structured observations with schema, validation, dedup, and promotion workflows — they feed grounding context. |
| "We remember the important stuff" | Without lessons, the agent re-derives context every session and repeats the same mistakes. |
| "Adding lessons slows us down" | Max 3 lessons per feature, HIGH/MEDIUM impact only — the cap keeps it focused, not burdensome. |
| "Promotion is unnecessary overhead" | Promotion moves validated patterns into grounding context where they improve every future session. |

## Red Flags

- More than 50 active lessons without archival (triggers `needs_archival`).
- Adding lessons with LOW impact (rejected by guardrails; only HIGH/MEDIUM accepted).
- Editing lessons-learned.md directly instead of using `/gbm.lessons` commands.
- Lessons missing required schema fields (date, feature, phase, type, impact, evidence).
- Attempting to promote lessons that have no evidence or recommendation.

## Verification / Exit Criteria

- Lessons are managed through `/gbm.lessons` subcommands, not direct file edits.
- Active lesson count is within archival threshold (<= 50).
- Promoted lessons appear in grounding-context.md.
- Lesson entries have all required schema fields populated.
- No repo files were created, modified, or deleted as part of this skill's execution (mutation is owned by `/gbm.lessons`).

## References

- [Lessons Format Reference](references/lessons-format.md) -- detailed format specification
- [Lessons Learned Template](../../templates/lessons-learned-template.md) -- canonical template
- [Lessons Command Template](../../templates/commands/lessons.md) -- full command specification
