# Project Context

> **Refresh trigger**: Update this file after completing each feature or when sprint/milestone boundaries are crossed.
> **Load order**: constitution → project-context (here) → architecture/grounding → feature artifacts.
> **Owner**: Engineering lead or active agent during `gobuildme init --here`, `/gbm.setup` compatibility repair, or `/gbm.architecture`.

---

## Active Sprint / Milestone

- **Sprint**: <sprint name or milestone>
- **Sprint goal**: <1-2 sentence goal>
- **Target date**: <date or TBD>
- **Current phase**: <discovery|specification|planning|implementation|review|shipped>

---

## In-Flight Decisions

> Decisions made recently that affect current/upcoming work. These are not yet locked into features but constrain next choices.

| Decision | Context | Expires |
|----------|---------|---------|
| <decision text> | <why it matters now> | <sprint end / feature X> |

---

## Recent Completed Patterns

> Patterns established by recently shipped features. Use these as the default implementation approach unless there is explicit reason to deviate.

| Pattern | Source Feature | Files | Notes |
|---------|---------------|-------|-------|
| <pattern name> | <feature slug> | <key files> | <when to use / avoid> |

---

## Active Constraints

> Current constraints that apply to all work in this sprint/cycle. Supersede general architecture docs for now.

- **Performance**: <any active perf budget or regression guard>
- **Security**: <any in-flight security constraint or audit requirement>
- **Compatibility**: <any locked API/schema versions or backward-compat requirements>
- **Dependencies**: <any pinned or blocked dependency versions>
- **Team capacity**: <any resource constraints affecting scope>

---

## Integration Notes

> Active integration points that require coordination with other teams or systems.

| Integration | Status | Owner | Notes |
|-------------|--------|-------|-------|
| <system/team> | <stable|in-flux|pending> | <owner> | <what to watch for> |

---

## Known Open Issues

> Bugs or issues that may affect in-flight work. Not necessarily blocking, but relevant context.

| Issue | Severity | Workaround | Expected resolution |
|-------|----------|------------|---------------------|
| <description> | HIGH|MEDIUM|LOW | <workaround if any> | <sprint X / TBD> |

---

## Context Notes for Agents

> Brief, high-signal notes for AI agents starting a new feature in this context.

- <note about current codebase state>
- <note about what approach was tried and failed recently>
- <note about team preference or convention established this sprint>

---

*Last updated: <timestamp> by <owner>*
