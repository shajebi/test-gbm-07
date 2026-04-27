# Project Context

> **What this is**: Mid-level project context — sits between the constitution (principles) and grounding-context (patterns/baselines). Captures the current project state: active epics, known tech debt, team conventions, and live integration points.
>
> **When to use**: Auto-loaded in request/specify/plan/implement between constitution and grounding context. Refresh after major milestones (releases, architecture changes).
>
> **Location**: `.gobuildme/memory/project-context.md`
>
> **Created by**: `gobuildme init --here` during local bootstrap, refreshed by `/gbm.setup` compatibility repair or `/gbm.architecture`

---

## Setup Bootstrap Summary

**Project mode**: {greenfield | existing}
**Ownership scope**: {org / tribe / squad / project}
**Resolution source**: {repo_inference | ownership_yaml | policies_manifest | user_confirmed | mixed}
**Policy layers loaded**: {org, tribe, squad, project}
**Memory namespaces**: {comma-separated namespaces or "none yet"}
**Lessons namespaces**: {comma-separated namespaces or "none yet"}
**Architecture baseline**: {existing docs found | no architecture corpus yet}

---

## Project State

**Status**: {ACTIVE | MAINTENANCE | SUNSET}
**Last updated**: {date}
**Current release**: {version or N/A}

---

## Active Epics / In-Flight Features

| Epic | Branch prefix | Phase | Owner persona | Notes |
|---|---|---|---|---|
| {epic-name} | {branch-prefix} | {request/specify/plan/implement/review} | {persona-id} | {notes} |

---

## Known Tech Debt

| Item | Severity | Affects | Workaround | Planned resolution |
|---|---|---|---|---|
| {debt-item} | HIGH/MEDIUM/LOW | {area} | {workaround} | {sprint/milestone or "unscheduled"} |

---

## Team Conventions (supplement to constitution)

Conventions specific to THIS project that don't belong in the constitution (agent-process, team norms, not principles):

- **Branch naming**: {convention beyond GBM defaults}
- **PR size target**: {LoC target}
- **Review turnaround**: {SLA}
- **Dependency approval**: {process}

---

## Live Integration Points

External systems this project integrates with — used to flag integration risk during request/specify/plan:

| System | Integration type | Owner | SLA | Last validated |
|---|---|---|---|---|
| {system-name} | {API/event/DB/file} | {team or person} | {SLA} | {date} |

---

## Context Refresh Triggers

Refresh this file when:
- A new major dependency is added or removed
- An epic is completed and archived
- Architecture changes affect integration points
- Tech debt is resolved or escalated
- Team conventions change

Run: `gobuildme harness refresh-manifest` to regenerate the skills registry after updating this file.
