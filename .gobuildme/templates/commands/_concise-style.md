---
description: "Shared style guide and context-loading strategy matrix for all GoBuildMe command templates."
---
# GoBuildMe Concise Style Guide

## Output Style Rules

- **Status messages**: success/error/warning on one line with icon (✅/❌/⚠️)
- **File paths**: inline code, not separate lines
- **Error messages**: one line + actionable fix
- **Tables**: for structured data, multi-row comparisons, AC matrices
- **Bullets**: for unordered lists, findings, options
- **Verbosity**: answers first, context second; no preamble paragraphs
- **Code blocks**: only for actual commands/scripts/JSON; not for prose decisions

## Context-Loading Strategy Matrix

Every command must declare one of three strategies in its **Context Load Summary** header:

| Strategy | Symbol | When to use | What is loaded |
|---|---|---|---|
| `full_load` | 🔵 | Review, push (final phases with full audit) | constitution + all feature artifacts + architecture + verification matrix |
| `selective_load` | 🟡 | Implement, tests, plan, specify (task-focused) | constitution + feature artifacts needed for this command only; no stale state |
| `index_guided_load` | 🟢 | Discover, request, resume (exploration/orientation) | Skills registry index only; load specific files on demand |

**Rules**:
- Command MUST print its strategy at start: `strategy: <name>`
- `full_load`: load all existing artifacts before proceeding; do not skip missing ones (note them)
- `selective_load`: load ONLY what this specific command step requires; discard prior session state
- `index_guided_load`: read skills-registry.json first; load specific files only when skill search returns a hit

**Persistence**: effective strategy is included in telemetry `parameters` for performance and quality analysis.

## Checkpoint Type Reference

| Type | When | Behavior |
|---|---|---|
| `human-verify` | Quality/UX validation | Agent shows result; user confirms or flags concern |
| `decision` | Explicit option selection | User must choose; no auto-advance |
| `human-action` | Unautomatable step (auth, key rotation, deploy) | Mandatory stop; cannot be automated |

## Common Format Patterns

**Verdict blocks**:
```
Status: PASS | WARN | BLOCK
Details: <one-line summary per finding>
Next: <single next action>
```

**Progress indicators**:
```
✅ <N>/<M> complete
⚠️ <N> warnings
❌ <N> errors — BLOCKED
```

**File references**: always use `$FEATURE_DIR/` relative paths; never hardcode feature names.
