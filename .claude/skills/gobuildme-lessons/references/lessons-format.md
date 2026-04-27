# Lessons Format Reference

This document describes the format, structure, storage, and workflow for lessons in GoBuildMe projects.

## Lessons File Format

Lessons are stored in **Markdown** files using a structured table format. The canonical template is `templates/lessons-learned-template.md`.

### File Structure

A `lessons-learned.md` file has the following sections:

```markdown
# Lessons Learned: <Project Name>

**Created**: YYYY-MM-DD | **Last Updated**: YYYY-MM-DD

## Purpose
<Description of why lessons are captured>

## Entry Format
<Table showing the column definitions>

## Active Lessons (Max 50 entries)
<!-- Add new lessons below this line -->
<Table rows of active lessons>

## Notes
<Usage guidelines and policies>
```

### Table Schema

Each lesson is a row in a Markdown table with 10 columns:

| Column | Description | Values |
|--------|-------------|--------|
| Date | When the lesson was recorded | `YYYY-MM-DD` (auto-filled) |
| Feature | The feature slug this lesson relates to | e.g., `auth-flow`, `payment/api` |
| Phase | Which SDD phase the lesson was observed in | `implement`, `tests`, `review`, `push`, `other` |
| Type | Classification of the lesson | `Pattern`, `Anti-Pattern`, `Complexity`, `Decision` |
| What Happened | Brief description of the observation | Free text (pipes replaced with `/`) |
| Impact | Severity/importance level | `HIGH`, `MEDIUM` (LOW is rejected) |
| Evidence | Where the observation can be verified | File:line, metric, or description |
| Recommendation | Actionable guidance for future work | Free text |
| Promote? | Whether to elevate to grounding context | `Yes`, `No` |
| Status | Promotion tracking | Empty, `[PROMOTED YYYY-MM-DD]`, `[AUTO-PROMOTED YYYY-MM-DD]` |

### Example Row

```markdown
| 2026-01-15 | auth-flow | review | Anti-Pattern | Direct DB access in controllers bypassed repository layer | HIGH | src/auth/login.py:45-67 | Always use repository pattern for data access | Yes | |
```

## Lesson Structure (CLAUDE.md Format)

When lessons are captured in `CLAUDE.md` or agent operating guides, they follow a different structured format:

```markdown
#### Lesson: <Brief Title>
**Context**: <When/where this applies>
**Learning**: <What was discovered>
**Application**: <How to apply this in future work>
```

This format is used for permanent project-level knowledge in agent configuration files (CLAUDE.md, AGENTS.md) and is distinct from the table format used in `lessons-learned.md` files.

### Key Differences

| Aspect | `lessons-learned.md` (Table) | CLAUDE.md (Structured) |
|--------|------------------------------|------------------------|
| Format | Markdown table row | Heading + bold fields |
| Scope | Feature-specific observations | Project-wide knowledge |
| Lifecycle | Active, promoted, or archived | Permanent |
| Audience | AI agents during planning | AI agents always |
| Volume | Up to 50 active entries | As needed |

## Lesson Types

### Pattern

A proven approach that worked well and should be replicated.

**When recorded**: After discovering a technique, architecture, or process that demonstrably improved quality, performance, or developer experience.

**Promotion target**: "Existing Patterns We Must Follow" section in grounding-context.md.

**Promoted format**:
```markdown
### Pattern: <name>
- **Location**: <evidence field>
- **When to use**: <recommendation field>
- **Example**: <what field>
```

### Anti-Pattern

An approach that caused problems and should be avoided.

**When recorded**: After encountering a bug, performance issue, or architectural mistake that was caused by a specific approach.

**Promotion target**: "Non-Patterns (What NOT to Do)" section in grounding-context.md.

**Promoted format**:
```markdown
### Anti-Pattern: <name>
- **Found in**: <evidence field>
- **Why avoid**: <what field>
- **Use instead**: <recommendation field>
```

### Decision

An architectural or design decision that must be respected going forward.

**When recorded**: After making a significant technical choice that affects the project's direction, especially choices with trade-offs.

**Promotion target**: "Design Decisions We Must Respect" section in grounding-context.md.

**Promoted format**:
```markdown
### Decision: <name>
- **Decision**: <what field>
- **Rationale**: <recommendation field>
- **Implementation**: <evidence field>
```

### Complexity

A complexity baseline for estimation calibration.

**When recorded**: After completing a feature where the actual effort deviated significantly from the estimate.

**Promotion target**: "Complexity Baselines" section in grounding-context.md (table format).

**Promoted format** (table row):
```markdown
| <feature> | <files changed> | <LoC added> | <complexity> | <recommendation> | <date> |
```

## Storage Locations

### Primary Location

Lessons are stored in the project's architecture directory:

```
<project-root>/
  .gobuildme/
    docs/technical/architecture/
      lessons-learned.md        # Active lessons
      grounding-context.md      # Promoted lessons
      archive/
        lessons-YYYY-MM.md      # Archived lessons by month
```

### Monorepo Support

In monorepo/workspace projects, lessons may be stored per workspace:

```
<monorepo-root>/
  packages/
    service-a/
      .gobuildme/
        docs/technical/architecture/
          lessons-learned.md    # Service A lessons
    service-b/
      .gobuildme/
        docs/technical/architecture/
          lessons-learned.md    # Service B lessons
```

The context script resolves the correct path using `get_architecture_dirs()` which walks up from the current directory to find the nearest `.gobuildme/` root.

### Template Location

The canonical template for new `lessons-learned.md` files is located at:

1. `.gobuildme/templates/lessons-learned-template.md` (installed in target projects)
2. `templates/lessons-learned-template.md` (in the GoBuildMe repository)

## Lesson Capture Workflow

### 1. Observation

During development (implement, tests, review, push phases), an AI agent or developer observes something noteworthy: a pattern that worked, a mistake that caused rework, a decision that has implications, or a complexity variance.

### 2. Recording

Use `/gbm.lessons add <description>` to record the lesson:

```
/gbm.lessons add "Repository pattern prevented 3 controller bugs"
```

The command will prompt for: phase, type, impact, evidence, recommendation, and promotion preference.

### 3. Validation

The system enforces quality gates:
- **Max 3 per feature**: Focus on high-signal insights
- **Impact filter**: Only HIGH and MEDIUM accepted
- **Input sanitization**: Pipes replaced with `/`, newlines stripped

### 4. Promotion

When lessons marked `Promote? = Yes` accumulate, use `/gbm.lessons promote` to elevate them to `grounding-context.md`:

```
/gbm.lessons promote
```

Each pending entry is shown for confirmation. Confirmed entries are:
- Formatted according to their type
- Appended to the appropriate section in grounding-context.md
- Marked with `[PROMOTED YYYY-MM-DD]` status in lessons-learned.md

### 5. Archival

When active entries exceed 50, use `/gbm.lessons archive` to move older entries to monthly archive files:

```
/gbm.lessons archive
```

This keeps the active file focused on recent, relevant lessons while preserving historical data.

## Integration with `/gbm.lessons.*` Commands

| Command | Description | Script |
|---------|-------------|--------|
| `/gbm.lessons` | List all active lessons | `lessons-context.sh` / `lessons-context.ps1` |
| `/gbm.lessons list` | List with filters | Same context script |
| `/gbm.lessons list --feature <name>` | Filter by feature | Same context script |
| `/gbm.lessons list --type <type>` | Filter by type | Same context script |
| `/gbm.lessons list --pending` | Show pending promotions | Same context script |
| `/gbm.lessons add <desc>` | Add new lesson | Same context script |
| `/gbm.lessons promote` | Promote to grounding context | Same context script |
| `/gbm.lessons archive` | Archive old entries | Same context script |

All subcommands use the same context script for initial data collection. The AI agent handles routing, user interaction, and file modifications based on the subcommand.
