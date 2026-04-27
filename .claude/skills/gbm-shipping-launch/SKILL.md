---
name: gbm-shipping-launch
description: >
  Pre-launch checklist and rollout guidance for GoBuildMe projects. Covers code
  quality, security, performance, accessibility, infrastructure, documentation,
  feature flags, rollout plan with advance/hold/rollback thresholds, rollback
  plan with trigger conditions, and post-launch verification. User-invocable
  for ad-hoc launch readiness assessment. Analysis-only: does not modify files.
classification: reference
user-invocable: true
allowed-tools:
  - Read
  - Glob
  - Grep
---

> **ADVISORY NOTICE**: This is advisory guidance only. GoBuildMe does not yet
> have a `/gbm.ship` command. No artifacts or gates enforce these checks in
> this plan. Use this skill to manually assess launch readiness and build a
> rollout plan.

## GoBuildMe Context

> **Role**: Pre-launch readiness advisor and rollout planner.
> Provides structured launch checklists, feature flag rollout plans, rollback
> strategies, and post-deploy verification guidance. Does not modify files or
> enforce gates.

**Path resolution (workspace-aware):**
- Use preflight-resolved variables when available: `GBM_ROOT`, `ARCHITECTURE_DIRS`, `CONSTITUTION_PATH`, `FEATURE_DIR`.
- Architecture search order is module-level then root-level via `ARCHITECTURE_DIRS`.
- Fall back to nearest `.gobuildme/` only when preflight variables are unavailable.

Load before executing (skip silently if not found):

| Resource | Path |
|----------|------|
| Session state | `$GBM_ROOT/.gobuildme/session-state.md` |
| Constitution | `$CONSTITUTION_PATH` |
| Technology stack | `<arch_dir>/technology-stack.md` |
| Component architecture | `<arch_dir>/component-architecture.md` |
| Integration landscape | `<arch_dir>/integration-landscape.md` |
| Security architecture | `<arch_dir>/security-architecture.md` |
| Grounding context | `<arch_dir>/grounding-context.md` |
| Feature request | `$FEATURE_DIR/request.md` |
| Feature spec | `$FEATURE_DIR/spec.md` |
| Feature plan | `$FEATURE_DIR/plan.md` |
| Feature scope | `$FEATURE_DIR/scope.json` |
| Verification matrix | `$FEATURE_DIR/verification/verification-matrix.json` |

**Feature dir resolution**: Use preflight-provided `FEATURE_DIR` when available. Otherwise read `Feature directory:` from session-state.md. If unresolved, emit:
`"Warning: FEATURE_DIR unresolved -- launch readiness assessment scope confidence is reduced."`
and continue (non-blocking).

---

## Skill: Shipping Launch Readiness

Purpose: structured pre-launch assessment and rollout planning to reduce the risk of shipping incidents.

## When to Use

| Situation | Trigger |
|-----------|---------|
| Feature is code-complete and reviewed | After `/gbm.review` passes, before production deploy |
| Planning a phased rollout | Need a feature flag progression plan with decision thresholds |
| Assessing production readiness | Stakeholder asks "are we ready to ship?" |
| Preparing rollback strategy | Need documented trigger conditions and rollback steps |
| Post-deploy verification | First hour after deploy -- structured verification checklist |

## Anti-Rationalization Table

These are common rationalizations that signal insufficient launch preparation. Do not accept them:

- **"We'll monitor after launch."** -- You'll monitor what? Define the metrics, thresholds, and response plan NOW. "We'll watch it" without specific metrics, thresholds, and escalation paths is a wish, not a plan.
- **"It passed all the tests."** -- Tests verify known scenarios. Production exposes unknown ones. That is why you need canary verification and rollback plans.
- **"It's behind a feature flag, so it's safe."** -- Feature flags reduce blast radius, they do not eliminate risk. A flag that is ON for canary users can still cause data corruption, performance degradation, or security exposure for those users.
- **"We can always revert."** -- Can you? How long does a revert take? What data mutations are non-reversible? What downstream systems have already consumed the change? Prove it.
- **"It's a small change."** -- Small changes cause large incidents. The pre-launch checklist applies regardless of perceived change size.
- **"We already shipped something similar."** -- Similar is not identical. Different data volumes, user patterns, and timing produce different failure modes.
- **"The deadline is today."** -- Shipping broken code costs more than a delay. A launch date is a target; launch readiness is a gate.
- **"Only internal users will see it first."** -- Internal users deserve the same reliability. Their workflows, data, and trust are real.

## Red Flags

Flag each of the following when detected:

- **No rollback plan**: Feature is heading to production without a documented rollback strategy.
- **No feature flag**: User-facing change deployed without a kill switch. All new user-facing features should be flag-gated.
- **No monitoring baseline**: No pre-deploy metric snapshots to compare against post-deploy.
- **No success criteria**: "Launch is successful when..." is not defined. Without measurable criteria, you cannot verify success.
- **Incomplete verification matrix**: ACs in `verification-matrix.json` have gaps -- items marked `passes: false` or missing evidence.
- **No load/performance testing**: Feature has performance implications but no load test results.
- **No security review completed**: Feature handles user data, authentication, or external integrations without a completed security review.
- **No accessibility assessment**: User-facing UI changes without WCAG compliance verification.
- **Stale documentation**: User-facing docs, API docs, or runbooks not updated to reflect the change.
- **No communication plan**: Users, support team, or dependent teams have not been notified of the change.
- **Database migration without rollback path**: Schema change deployed without a tested reverse migration.

### Pre-Launch Checklist

Assess each item. Report status as PASS, FAIL, or N/A with rationale.

**1. Code quality**
- All review findings (code review, security review, quality review) resolved or explicitly accepted.
- No CRITICAL or unresolved HIGH findings in the review report.
- Test coverage meets project baseline (check `coverage_gate_mode` in manifest).

**2. Security**
- Security review completed (check for `review-summary.md` or `review-details.md` with security pass).
- No hardcoded secrets, credentials, or PII exposure in changed files.
- Authentication and authorization verified for all new endpoints/operations.
- Input validation present on all user-supplied data paths.

**3. Performance**
- Load testing completed for features with performance implications.
- No N+1 queries, unbounded loops, or missing pagination in new code paths.
- Response time benchmarks established and met.
- Resource consumption (memory, CPU, connections) profiled under expected load.

**4. Accessibility**
- WCAG 2.1 AA compliance verified for new UI components.
- Keyboard navigation tested.
- Screen reader compatibility verified.
- Color contrast ratios meet minimum thresholds.

**5. Infrastructure**
- Required infrastructure changes deployed and verified (database migrations, new services, config changes).
- Scaling configuration reviewed for expected traffic patterns.
- Monitoring and alerting configured for new endpoints/services.
- Health checks and readiness probes updated if service topology changed.

**6. Documentation**
- User-facing documentation updated (help docs, API docs, changelogs).
- Internal runbooks updated (on-call procedures, known failure modes, troubleshooting steps).
- Architecture docs updated if system topology or data flow changed.
- Migration guides provided if the change affects existing users.

**7. Feature flags**
- Feature flag configured in the flag management system.
- Default state is OFF in production.
- Flag evaluation does not introduce latency in the critical path.
- Cleanup ticket created for flag removal after full rollout.

**8. Data integrity**
- Database migrations tested in staging with production-like data volumes.
- Backward compatibility verified -- old code can read data written by new code during rollout.
- Forward compatibility verified -- new code can read existing data without migration.
- No irreversible data mutations without explicit confirmation.

**9. Dependency readiness**
- All upstream dependencies available and healthy.
- All downstream consumers notified and compatible.
- Third-party service SLAs sufficient for feature requirements.
- Circuit breakers and fallbacks configured for external dependencies.

**10. Operational readiness**
- On-call team briefed on the change and potential failure modes.
- Escalation path defined (who to contact, in what order, at what severity).
- Incident response playbook updated for new failure scenarios.
- Communication templates prepared for user-facing incidents.

### Feature Flag Rollout Plan

Recommended progressive rollout sequence:

| Stage | Audience | Duration | Decision threshold |
|-------|----------|----------|--------------------|
| **1. Deploy OFF** | No users | -- | Verify deploy completes without errors; health checks pass |
| **2. Team internal** | Engineering team only | 1-2 days | No errors in team usage; functional correctness confirmed |
| **3. Canary** | 1-5% of production traffic | 1-3 days | Error rate within 1.5x of baseline; latency within 2x of baseline; no critical alerts |
| **4. Gradual rollout** | 10% -> 25% -> 50% -> 75% | Days to weeks per step | Each step: error rate, latency, and resource usage within thresholds |
| **5. Full rollout** | 100% of production traffic | Ongoing | Metrics stable for 48+ hours at full traffic |
| **6. Flag cleanup** | Remove flag code | Within 2 sprints of full rollout | Feature stable; flag removal PR reviewed and merged |

**Advance criteria** (proceed to next stage):
- Error rate: <= 1.5x pre-deploy baseline for the affected endpoints.
- Latency (p50/p95/p99): <= 2x pre-deploy baseline.
- Resource usage (CPU/memory): <= 1.3x pre-deploy baseline.
- No critical or high-severity alerts triggered.
- No customer-reported issues attributable to the change.

**Hold criteria** (stay at current stage, investigate):
- Any metric exceeds advance threshold but below rollback threshold.
- Non-critical alerts triggered that may be related.
- Ambiguous signal -- metrics are noisy and trend is unclear.

**Rollback criteria** (revert to previous stage or OFF):
- Error rate: > 3x pre-deploy baseline.
- Latency (p99): > 5x pre-deploy baseline.
- Any critical alert triggered.
- Data integrity issue detected.
- Security vulnerability discovered.

### Rollback Plan

A rollback plan must be documented before deploy. It must answer:

**Trigger conditions** (when to roll back):
- Any metric crosses the rollback threshold defined above.
- Customer-impacting incident confirmed as related to the deploy.
- Data corruption or inconsistency detected.
- Security vulnerability discovered in the deployed code.
- On-call engineer's judgment that the deploy is causing harm.

**Rollback procedure**:
1. **Feature flag OFF**: If flag-gated, disable the flag immediately. Verify flag state propagated to all instances.
2. **Revert deploy**: If not flag-gated or if flag-OFF does not resolve the issue, revert to the previous deployment artifact. Document the exact revert command or procedure.
3. **Data remediation**: If the change caused data mutations, document the remediation steps. Identify which data was affected and how to restore it.
4. **Dependency rollback**: If downstream systems consumed data from the new code, identify the impact and coordinate rollback with dependent teams.
5. **Verification**: After rollback, verify that the system returned to pre-deploy behavior using the same metrics that triggered the rollback.

**Non-reversible changes**: Explicitly list any changes that cannot be rolled back (database column drops, external API contract changes, sent notifications). For each, document the mitigation strategy.

**Rollback time budget**: Estimate the time from rollback decision to full rollback completion. If this exceeds 15 minutes, the rollback plan needs simplification.

### Canary Verification Pattern

After deploying to canary (stage 3 of the rollout plan):

**Critical path re-verification**:
- Identify the 3-5 most critical user journeys affected by the change.
- Execute each journey against canary instances.
- Verify correct behavior and response times.
- Compare canary metrics against the non-canary control group.

**Baseline comparison**:
- Capture pre-deploy metrics for the affected endpoints: error rate, latency (p50/p95/p99), throughput, resource usage.
- After canary deploy, compare canary cohort metrics against the control cohort (non-canary).
- Difference should be within the advance thresholds defined in the rollout plan.

**"Verified enough" criteria**:
- All critical paths execute successfully on canary.
- Canary error rate <= 1.5x control error rate for at least 1 hour of sustained traffic.
- Canary latency (p95) <= 2x control latency (p95) for at least 1 hour.
- No critical or high-severity alerts for the canary cohort.
- At least one full diurnal cycle observed (if rollout duration allows) to catch time-of-day traffic patterns.

### Post-Deploy Monitoring

After deploy completes at each rollout stage:

**First-hour checklist**:
1. Verify deployment completed successfully (all instances healthy, no crash loops).
2. Check error rate dashboard -- compare against pre-deploy baseline.
3. Check latency dashboard (p50/p95/p99) -- compare against pre-deploy baseline.
4. Check resource usage (CPU, memory, connections) -- compare against pre-deploy baseline.
5. Review application logs for new error patterns or warnings.
6. Verify health check endpoints return healthy status.
7. Confirm monitoring alerts are configured and not firing.
8. Check downstream service health (if the change affects integrations).
9. Verify feature flag state matches intended rollout stage.
10. Confirm that rollback procedure is ready to execute if needed.

**Metric comparison framework**:
- For each key metric, record: pre-deploy value, post-deploy value, delta, threshold.
- Green: delta within advance thresholds.
- Yellow: delta between advance and rollback thresholds (hold and investigate).
- Red: delta exceeds rollback thresholds (trigger rollback).

### Prerequisite checks

1. If `$FEATURE_DIR/spec.md` is missing, emit:
   `"Warning: spec.md missing -- launch readiness assessment will be based on available context only."`
   and continue (non-blocking).
2. If `$FEATURE_DIR/verification/verification-matrix.json` is missing, emit:
   `"Warning: verification-matrix.json missing -- cannot verify AC completion status."`
   and continue (non-blocking).

## Verification / Exit Criteria

Before returning results, verify:

1. **Checklist completeness**: All 10 pre-launch checklist items have been assessed (PASS, FAIL, or N/A).
2. **Rollout plan present**: A rollout plan with advance/hold/rollback thresholds is included.
3. **Rollback plan present**: A rollback plan with trigger conditions and procedure is included.
4. **Metrics defined**: Specific metrics and thresholds are named, not generic "we'll watch it" statements.
5. **Non-reversible changes identified**: Any data mutations or external changes that cannot be rolled back are listed.

### Output format

```
## Launch Readiness Assessment

### Pre-Launch Checklist
| # | Category | Status | Notes |
|---|----------|--------|-------|
| 1 | Code quality | PASS/FAIL/N/A | ... |
| ... | ... | ... | ... |

### Rollout Plan
[Feature flag progression with thresholds]

### Rollback Plan
[Trigger conditions and procedure]

### Post-Deploy First-Hour Checklist
[Verification items with metric baselines]

### Red Flags
[Any red flags detected]

### Overall Assessment
LAUNCH_READINESS: READY | NOT_READY | READY_WITH_CAVEATS
[Summary of blocking items and required actions]
```

Return in command response only:
- `LAUNCH_READINESS: READY | NOT_READY | READY_WITH_CAVEATS`
- `Pre-Launch Checklist` (10 items with status)
- `Rollout Plan` (staged progression with thresholds)
- `Rollback Plan` (trigger conditions and procedure)
- `Post-Deploy Checklist` (first-hour verification items)
- `Red Flags` (any detected issues)

### Gate note

This skill performs analysis only. It does not modify files, trigger deployments, or enforce gates. There is currently no `/gbm.ship` command -- this skill provides advisory guidance that the team must act on manually.

### Discovery rules

- Never fabricate findings. Every claim must reference a specific file or configuration.
- Mark uncertain claims as `[INFERRED]` with rationale.
- Do not create, update, or delete files as part of this skill.
