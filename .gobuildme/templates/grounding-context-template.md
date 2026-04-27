# Grounding Context: [Project Name]

**Created**: [DATE]

## Purpose

This document captures existing codebase patterns, architectural decisions, and constraints that AI agents MUST follow when proposing new code. It prevents "clean slate" thinking and ensures new code matches existing patterns.

## 1. Existing Patterns We Must Follow

### Pattern: [Name]
- **Location**: [File paths with line numbers]
- **When to use**: [Specific triggers/conditions]
- **Example**: [Code snippet or description]

[Repeat for each pattern]

## 2. Non-Patterns (What NOT to Do)

> **Note**: If no anti-patterns found, write "None" or "N/A" to explicitly indicate clean codebase.

### Anti-Pattern: [Name]
- **Found in**: [File paths]
- **Why avoid**: [Technical debt / being phased out / bad practice]
- **Use instead**: [Reference to correct pattern above]

[Repeat for each anti-pattern, or write "None - no anti-patterns identified"]

## 3. External References

> **Note**: If no external references provided in request.md, write "None" or "N/A" to indicate no user-provided documentation.

### [Reference Name]
- **Source**: [URL]
- **Fetched**: [DATE]
- **Key Decisions**:
  - [Decision 1]
  - [Decision 2]

[Repeat for each external reference, or write "None - no external references provided"]

## 4. Design Decisions We Must Respect

> **REQUIRED**: Extract architectural constraints, technology choices, integration patterns from constitution and codebase. This section MUST have substantive content (≥3 lines) - it cannot be marked "None/N/A".

### [Decision Category - e.g., Authentication]
- **Decision**: [What was decided]
- **Rationale**: [Why]
- **Implementation**: [File references]

[Repeat for each decision category found in constitution or codebase]

## 5. Complexity Baselines

> **Target minimum 3 features when available; warn if fewer**. Recommend 10+ for diverse coverage. More baselines = better comparison accuracy.

**Last Updated**: [DATE]

| Feature Name | Files Changed | LoC Added | Complexity | Notes | Date Added |
|--------------|---------------|-----------|------------|-------|------------|
| [Feature 1]  | 4             | ~200      | Medium     | [Key characteristics] | YYYY-MM-DD |
| [Feature 2]  | 2             | ~50       | Simple     | [Key characteristics] | YYYY-MM-DD |
| [Feature 3]  | 8             | ~500      | Complex    | [Key characteristics] | YYYY-MM-DD |

[Add more rows - 10+ recommended for diverse coverage across simple/medium/complex ranges]

**If <3 features available**: Add explicit note "Insufficient history - fewer than 3 features completed" and WARN user that complexity comparisons will be limited. Allow proceeding with available baselines.

**Use these baselines for relative complexity estimates in /gbm.specify and /gbm.plan**
