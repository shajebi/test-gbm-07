---
name: gbm-deprecation-migration
description: >
  Deprecation and migration discipline skill for GoBuildMe projects. Enforces
  deprecation warnings before removal, migration guides for users, backward
  compatibility periods, feature flags for gradual rollout, and data migration
  safety (idempotent, reversible). Conditional skill activated when migration or
  deprecation is mentioned in request.md or spec.md. Analysis-only: does not
  create, update, or delete files.
classification: conditional
activation-signal: Migration or deprecation mentioned in request.md or spec.md (deprecate, migrate, migration, sunset, remove, breaking change, backward compatibility, feature flag, rollout)
user-invocable: false
allowed-tools:
  - Read
  - Glob
  - Grep
---

## GoBuildMe Context

> **Role**: Deprecation and migration discipline reviewer for `/gbm.review` or `/gbm.analyze`.
> Runs against implementation files in scope when migration or deprecation work is detected.
> Findings surface in the review report. CRITICAL and HIGH findings block review approval.
> Analysis-only: does not create, update, or delete files.

**Path resolution (workspace-aware):**
- Use preflight-resolved variables when available: `GBM_ROOT`, `ARCHITECTURE_DIRS`, `CONSTITUTION_PATH`, `FEATURE_DIR`.
- Architecture search order is module-level then root-level via `ARCHITECTURE_DIRS`.
- Fall back to nearest `.gobuildme/` only when preflight variables are unavailable.

Load before executing (skip silently if not found):

| Resource | Path |
|----------|------|
| Session state | `$GBM_ROOT/.gobuildme/session-state.md` |
| Constitution | `$CONSTITUTION_PATH` |
| Architecture summary | `<arch_dir>/architecture-summary.md` |
| Technology stack | `<arch_dir>/technology-stack.md` |
| Component architecture | `<arch_dir>/component-architecture.md` |
| Integration landscape | `<arch_dir>/integration-landscape.md` |
| Grounding context | `<arch_dir>/grounding-context.md` |
| Feature request | `$FEATURE_DIR/request.md` |
| Feature spec | `$FEATURE_DIR/spec.md` |
| Feature plan | `$FEATURE_DIR/plan.md` |
| Feature scope | `$FEATURE_DIR/scope.json` |
| Locked decisions | `$FEATURE_DIR/decisions.md` |

**Feature dir resolution**: Use preflight-provided `FEATURE_DIR` when available. Otherwise read `Feature directory:` from session-state.md. If unresolved, emit:
`"FEATURE_DIR unresolved -- deprecation/migration scope confidence is reduced."`
and continue (non-blocking).

---

## Skill: Deprecation and Migration Analysis

Purpose: enforce disciplined deprecation and migration practices. No removal without warning period, no migration without rollback safety, no breaking change without user communication.

### Activation check

1. Scan `$FEATURE_DIR/request.md` and `$FEATURE_DIR/spec.md` for deprecation/migration indicators:
   - Deprecation keywords (`deprecate`, `deprecated`, `deprecation`, `sunset`, `end-of-life`, `EOL`)
   - Migration keywords (`migrate`, `migration`, `data migration`, `schema migration`, `upgrade path`)
   - Removal keywords (`remove`, `delete`, `drop`, `eliminate`, `phase out`)
   - Breaking change keywords (`breaking change`, `backward compatibility`, `backwards compatible`, `non-backward`)
   - Rollout keywords (`feature flag`, `gradual rollout`, `canary`, `dark launch`, `toggle`)
2. If no deprecation/migration indicators found, emit:
   `"No migration or deprecation work detected in request/spec -- deprecation-migration skill not applicable."`
   and return `DEPRECATION_MIGRATION: SKIPPED`.

### Prerequisite checks

1. If `$FEATURE_DIR/spec.md` is missing, emit:
   `"spec.md missing. Run /gbm.specify before deprecation/migration review."`
   and return `DEPRECATION_MIGRATION: BLOCKED`.
2. If `$FEATURE_DIR/scope.json` is missing, emit:
   `"scope.json missing -- reviewing deprecation/migration with reduced scope precision."`
   and continue (non-blocking).

### Review passes

**Pass 1: Deprecation Warnings Before Removal**
- Every removal must be preceded by a deprecation period (minimum one release cycle)
- Deprecation warnings: runtime warnings (log, stderr, or language-native deprecation mechanism) emitted when deprecated feature is used
- Deprecation notice in documentation: CHANGELOG, migration guide, API docs updated
- Deprecation timeline: specific removal version or date documented, not "will be removed in a future version"
- No silent removal: grep for deleted public API methods/endpoints without deprecation notice in prior releases

**Pass 2: Migration Guides**
- Migration guide exists for every breaking change (step-by-step, not just "update your code")
- Before/after code examples for common usage patterns
- Automated migration tool or codemod provided where feasible (for > 10 affected call sites)
- Migration guide tested: at least one worked example verified against real codebase
- Version-specific guide: guide specifies from-version and to-version clearly

**Pass 3: Backward Compatibility Period**
- Old and new behavior coexist during compatibility period
- Old behavior is default during deprecation phase (opt-in to new behavior)
- New behavior becomes default only after compatibility period ends
- Compatibility shims: adapter layer maintains old API contract while delegating to new implementation
- No forked code paths that diverge indefinitely: sunset date enforced

**Pass 4: Feature Flags for Gradual Rollout**
- Breaking changes guarded by feature flags (not deployed all-at-once)
- Feature flag lifecycle: flag has documented owner, creation date, and planned removal date
- Flag cleanup: plan to remove flag after full rollout (no permanent flags for temporary migrations)
- Rollback capability: disabling flag reverts to old behavior without deployment
- Monitoring: metrics tied to flag state (error rate, latency, conversion per cohort)

**Pass 5: Data Migration Safety**
- Idempotent: migration can run multiple times without corrupting data
- Reversible: rollback migration exists and is tested
- Batched: large data migrations process in batches (not one transaction for millions of rows)
- Zero-downtime: migration does not require application downtime (online schema change, expand-contract pattern)
- Validation: post-migration data integrity checks documented and automated
- Backup: data backup taken before migration, restore procedure tested
- Dry-run: migration supports dry-run mode that reports what would change without applying

**Pass 6: Communication and Coordination**
- Affected consumers identified: downstream services, API clients, SDK users, internal teams
- Communication plan: notification sent before deprecation, before removal, and after removal
- Support channel: users have a path to report migration issues
- Rollback criteria: conditions under which the migration is rolled back are documented
- Post-migration cleanup: old code, old tables, old endpoints scheduled for removal after migration window

### Output format

For each finding:
```
[SEVERITY] Pass N: <category>
File: <path>:<line>
Finding: <description>
Required action: <fix or accept-with-rationale>
```

Severities: CRITICAL | HIGH | MEDIUM | LOW

- CRITICAL: Public API removed without deprecation period, data migration not idempotent, no rollback path
- HIGH: Missing migration guide, feature flag without rollback capability, no data backup before migration
- MEDIUM: Missing deprecation timeline, flag without cleanup plan, migration without dry-run mode
- LOW: Missing communication plan, advisory improvements to migration guide detail

Return in command response only:
- `DEPRECATION_MIGRATION: PASS | NEEDS_ATTENTION | BLOCKED | SKIPPED`
- `Blocking Findings` (CRITICAL/HIGH, grouped by pass)
- `Advisory Findings` (MEDIUM/LOW, grouped by pass)
- `Migration Summary` (deprecations reviewed, migrations analyzed, rollback coverage)

### Gate note

This skill performs analysis only. `/gbm.review` is responsible for aggregating findings from all review skills and persisting `review-summary.md` and `review-details.md`.

---

## When to Use

**Positive triggers:**
- `request.md` or `spec.md` contains "migration", "deprecat", "sunset", or "replace existing"
- Feature involves replacing an existing system, API, or dependency
- Backward compatibility period is needed for downstream consumers
- Data migration or schema migration is part of the feature scope

**Negative exclusions:**
- New greenfield features with no existing system to replace
- Internal refactoring that doesn't change public interfaces or data shapes
- Version bumps with no breaking changes

## Anti-Rationalization Table

| Excuse | Rebuttal |
|--------|----------|
| "We'll just switch over on deploy day" | Big-bang migrations fail. Feature flags, gradual rollout, and parallel running catch issues before they affect all users. |
| "Nobody uses the old API anymore" | You don't know that without usage telemetry. "Nobody" often means "nobody you've heard from." |
| "The migration is simple, no guide needed" | Every migration is simple to the author. Downstream consumers need step-by-step instructions, not assumptions about their expertise. |
| "We can skip the deprecation warning" | Deprecation warnings are a contract. Removing things without warning breaks trust and makes teams defensive about adopting your APIs. |
| "Rollback isn't needed for data migration" | Data migrations are the hardest to roll back. Plan for it anyway — the cost of planning is hours; the cost of no rollback is days of incident response. |

## Red Flags

- No deprecation warnings before removal (direct deletion of public interface)
- Data migration without rollback strategy or dry-run capability
- Migration steps not idempotent (running twice produces different results)
- No parallel-run period where old and new systems coexist
- Breaking changes shipped without migration guide for downstream consumers
- Feature flags not used for gradual rollout of replacement system
- No telemetry on old-system usage to validate migration completeness
- Migration timeline undocumented — no clear date for old-system removal

## Verification / Exit Criteria

- [ ] Deprecation warnings added to all interfaces being replaced (minimum one release cycle before removal)
- [ ] Migration guide exists with step-by-step instructions for downstream consumers
- [ ] Data migration is idempotent and has been tested with dry-run
- [ ] Rollback strategy documented and tested (can revert to old system if migration fails)
- [ ] Feature flag controls gradual rollout of new system
- [ ] Usage telemetry confirms old-system usage below threshold before removal
- [ ] Backward compatibility maintained during transition period

### Discovery rules

- Never fabricate findings. Every claim must include `file:line` evidence.
- Mark uncertain claims as `[INFERRED]` with rationale.
- Do not create, update, or delete files as part of this skill.
