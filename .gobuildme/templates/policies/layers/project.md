# [PROJECT_NAME] Project Policies
<!-- This file is user-editable. Customize for your project. -->
<!-- Org rules in org.md apply automatically and cannot be weakened here. -->

<!-- IMPORTANT FOR AI AGENTS: This is a TEMPLATE with placeholder values.
     Fields containing text in [BRACKETS] are NOT configured.
     Only enforce sections that have been filled in with actual project values.
     Sections marked "OPTIONAL" may be removed entirely if not applicable. -->

## Core Principles

> Each principle section is tagged with `<!-- PRINCIPLE: principle-id -->` HTML comments.
> These tags enable machine-readable traceability validation in `/gbm.review`.
> Replace `[principle-N-id]` with a kebab-case identifier (e.g., `library-first`, `test-first`).

<!-- PRINCIPLE: [principle-1-id] -->
<!-- enforcement: warn -->
<!-- applies_to: all -->
<!-- layer: project -->
### [PRINCIPLE_1_NAME]
<!-- Example: Library-First; Test-First; Simplicity -->
[PRINCIPLE_1_DESCRIPTION]

<!-- PRINCIPLE: [principle-2-id] -->
<!-- enforcement: warn -->
<!-- applies_to: all -->
<!-- layer: project -->
### [PRINCIPLE_2_NAME]
[PRINCIPLE_2_DESCRIPTION]

<!-- PRINCIPLE: [principle-3-id] -->
<!-- enforcement: warn -->
<!-- applies_to: all -->
<!-- layer: project -->
### [PRINCIPLE_3_NAME]
[PRINCIPLE_3_DESCRIPTION]

## Architectural Constraints

### System Architecture
- [ ] **Service Boundaries**: [MICROSERVICES_POLICY]
- [ ] **Data Architecture**: [DATA_ARCHITECTURE_RULES]
- [ ] **Integration Patterns**: [INTEGRATION_CONSTRAINTS]

### Security Architecture
- [ ] **Authentication & Authorization**: [AUTH_ARCHITECTURE]
- [ ] **Network Security**: [NETWORK_SECURITY_RULES]
- [ ] **Data Protection**: [DATA_PROTECTION_ARCH]

### Performance Architecture
- [ ] **Scalability**: [SCALABILITY_RULES]
- [ ] **Performance Standards**: [PERFORMANCE_REQUIREMENTS]

<!-- PRINCIPLE: reuse-first -->
<!-- area: engineering -->
<!-- enforcement: block -->
<!-- applies_to: all -->
<!-- evidence_required: false -->
<!-- layer: project -->
### Reuse-First Principle (NON-NEGOTIABLE)

**Before creating ANY new code, the AI agent MUST**:

1. **Search the existing codebase** for functions, classes, utilities that already solve the problem
2. **Check grounding context** (`grounding-context.md`) for established patterns and conventions
3. **Check patterns.md** (if exists) for discovered reuse opportunities
4. **Check lessons learned** (`lessons-learned.md`) for prior solutions
5. **Extend or adapt existing code** when existing code covers ≥70% of the need

**Violations flagged in `/gbm.review`**:
- New utility when an existing one serves the same purpose
- New abstraction when the codebase has an equivalent pattern
- New error handling pattern diverging from established convention

<!-- PRINCIPLE: pr-slicing-rules -->
<!-- area: engineering -->
<!-- enforcement: inform -->
<!-- applies_to: full -->
<!-- evidence_required: false -->
<!-- layer: project -->
### PR Slicing (ADVISORY)

- Each PR addresses one logical concern and is independently revertible
- Large features: slice into multiple PRs via epic branches (`<epic>--<slice>`)
- Target ~400-500 LoC per PR (heuristic, not a limit)
- Tests ship with the code; document cross-PR dependencies (`Depends On:`)

## Optional Sections
<!-- Remove sections that don't apply to your project -->

<!-- PRINCIPLE: locale-compliance-project -->
<!-- area: i18n -->
<!-- enforcement: warn -->
<!-- applies_to: full,lite -->
<!-- layer: project -->
### Project Locale Configuration (OPTIONAL — remove if not applicable)
<!-- Remove this entire section if your project does not serve multiple locales. -->
<!-- The org-level locale-compliance principle provides the base rules. -->
<!-- This section adds project-specific locale configuration. -->

**Locale Data Sources** (project-specific):
- Primary: `[LOCALE_DATA_SOURCE]`
  <!-- Example: MCP server, HTTP endpoint, git repo, or local file with locale requirements -->
- Fallback: Local locale library file at `[LOCALE_LIBRARY_PATH]`

**Affected Scopes**: `[LOCALE_AFFECTED_SCOPES]`
<!-- Example: homepage, checkout, donation-form, campaign-page -->

<!-- PRINCIPLE: reliability-observability -->
<!-- area: reliability -->
<!-- enforcement: warn -->
<!-- applies_to: full -->
<!-- evidence_required: true -->
<!-- layer: project -->
### Reliability & Observability (OPTIONAL — remove if not applicable)

- Default availability target: 99.9% monthly
- Error budget burn policy: multi-window, multi-burn-rate alerts
- Each feature must declare owner squad, on-call rotation, dashboards, runbook links

### UI and Design Guidance
- **Design system / UI guidance**: [DESIGN_SYSTEM_OR_UI_GUIDANCE]

<!-- PRINCIPLE: project-governance -->
<!-- area: governance -->
<!-- enforcement: warn -->
<!-- applies_to: all -->
<!-- evidence_required: false -->
<!-- layer: project -->
### Governance

[GOVERNANCE_RULES]
<!-- Example: Constitution supersedes all other practices; Amendments require documentation and approval -->

### LoC Constraints
<!-- Lines of Code constraints. These are ADVISORY by default. -->
<!-- NOTE: This section will move to a separate config file in a future release. -->

```yaml
loc_constraints:
  enabled: false
  mode: warn
  max_loc_per_feature: 1000
  max_files_per_feature: 30
  artifacts:
    - name: "Authentication"
      paths: ["src/auth/**/*", "lib/auth/**/*"]
      max_loc: 200
    - name: "API Layer"
      paths: ["src/api/**/*", "src/routes/**/*", "src/controllers/**/*"]
      max_loc: 400
    - name: "Database Layer"
      paths: ["src/models/**/*", "src/repositories/**/*", "src/db/**/*"]
      max_loc: 300
    - name: "Business Logic"
      paths: ["src/services/**/*", "src/domain/**/*"]
      max_loc: 500
    - name: "Frontend Components"
      paths: ["src/components/**/*", "src/pages/**/*", "src/views/**/*"]
      max_loc: 600
  exclude:
    - "**/*_test.*"
    - "**/*.test.*"
    - "**/*.spec.*"
    - "**/test_*"
    - "**/tests/**/*"
    - "**/__tests__/**/*"
    - "**/migrations/**/*"
    - "**/*.generated.*"
    - "**/vendor/**/*"
    - "**/node_modules/**/*"
    - "**/*.lock"
  analysis:
    base_ref: "origin/main"
    output_detail: "summary"
    max_exceeded_display: 5
```

**Version**: [CONSTITUTION_VERSION] | **Ratified**: [RATIFICATION_DATE] | **Last Amended**: [LAST_AMENDED_DATE]
