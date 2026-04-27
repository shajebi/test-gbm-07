# Lessons Learned: [Project Name]

**Created**: [DATE] | **Last Updated**: [DATE]

## Purpose

This document captures experiential insights from completed features to inform future work. AI agents reference this during planning to avoid past mistakes and leverage proven approaches.

## Entry Format

| Date | Feature | Phase | Type | What Happened | Impact | Evidence | Recommendation | Promote? | Status |
|------|---------|-------|------|---------------|--------|----------|----------------|----------|--------|
| YYYY-MM-DD | feature-slug | implement/verify/review/push | Pattern/Anti-Pattern/Complexity/Decision | Brief description | HIGH/MEDIUM | File:line or metric | Actionable guidance | Yes/No | [AUTO-PROMOTED YYYY-MM-DD] or empty |

## Active Lessons (Max 50 entries)

<!-- Example entries below - DELETE before first use -->
<!--
| 2026-01-15 | auth-flow | review | Anti-Pattern | Direct DB access in controllers bypassed repository layer | HIGH | src/auth/login.py:45-67 | Always use repository pattern for data access | Yes | |
| 2026-01-20 | payment-api | push | Complexity | Feature estimated 3 files/150 LoC, actual 8 files/420 LoC (280% variance) | HIGH | plan.md vs git diff | API integrations typically 2-3x estimates | Yes | [AUTO-PROMOTED 2026-01-20] |
| 2026-01-25 | ui-redesign | review | Pattern | Atomic design methodology improved component reuse 40% | MEDIUM | src/components/README.md | Use atomic design for component libraries | No | |
-->

<!-- Add new lessons below this line -->

## Notes

- **Max 3 lessons per feature** (focus on high-signal insights)
- **Impact filter**: HIGH or MEDIUM only (skip LOW impact)
- **Promotion discipline**: Mark `Promote? = Yes` for durable patterns/anti-patterns/decisions. Complexity baselines auto-promote when variance ≥50%.
- **Status field**: Auto-promoted entries show `[AUTO-PROMOTED YYYY-MM-DD]`. Manual promotion updates this to `[PROMOTED YYYY-MM-DD]`.
- **Quarterly cleanup**: Archive old lessons to `archive/lessons-YYYY-MM.md`, keep only last 50 entries
- **Non-blocking**: Missing lessons file is normal for new projects (created during `/gbm.implement`, `/gbm.verify`, `/gbm.review`, or `/gbm.push`)
