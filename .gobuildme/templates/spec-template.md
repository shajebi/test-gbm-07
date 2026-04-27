# Feature Specification: [FEATURE NAME]

**Branch**: `[###-feature-name]` | **Created**: [DATE] | **Status**: Draft
**Input**: User description: "$ARGUMENTS"

## Summary

[One short paragraph explaining what this feature is and why it matters]

## Goals

- [Primary user or business outcome]
- [Secondary outcome or key constraint]

## Relevant Context

<!-- Use one-line bullets only. Keep this section to the short, feature-relevant subset. -->
<!-- Example: - [Constitution ENG-001] Keep behavior explicit. — This feature changes user-visible state. -->

<!-- GBM-MANAGED-START: relevant-context -->
<!-- Run the shared relevant-context helper to refresh this block; do not hand-edit the managed bullets. -->
<!-- GBM-MANAGED-END: relevant-context -->

## Epic & PR Slice Context

- PR Slice: [standalone | 1/N | 2/N]
- Depends On: [PR URL or branch] *(if applicable)*

### This PR Delivers
- [Deliverable 1]
- [Deliverable 2]

### Deferred to Future PRs
| Future PR | Scope | Dependencies |
|-----------|-------|--------------|
| PR-2 | [Deferred scope] | [Depends on PR-1] |

## Capability Area

[capability-slug]
Status: [ADDS new capability | MODIFIES existing]

## Solution Brainstorm

- [Option A: plausible implementation shape or serving model]
- [Option B: plausible alternative to compare against]
- [Chosen direction and why it wins for this feature]

## User Flows

### Primary User Story
[One paragraph describing the main user journey]

### Key Scenarios
1. **Given** [initial state], **When** [action], **Then** [expected outcome]
2. **Given** [initial state], **When** [action], **Then** [expected outcome]

## Acceptance Criteria

### Happy Path
- **AC-001**: **Given** [precondition], **When** [user action], **Then** [expected result]
- **AC-002**: **Given** [precondition], **When** [user action], **Then** [expected result]
- **AC-003**: **Given** [precondition], **When** [user action], **Then** [expected result]

### Error Handling
- **AC-E01**: **Given** [error condition], **When** [action attempted], **Then** [graceful behavior]
- **AC-E02**: **Given** [invalid input], **When** [user submits], **Then** [validation message shown]

### Edge Cases
- **AC-B01**: **Given** [boundary condition], **When** [action performed], **Then** [system handles gracefully]
- **AC-B02**: **Given** [edge case], **When** [user interaction], **Then** [expected behavior]

### Performance Criteria *(include if performance is critical)*
- **AC-P01**: **Given** [load condition], **When** [operation], **Then** [completes within X seconds]

### Security Criteria *(include if security is relevant)*
- **AC-S01**: **Given** [unauthorized user], **When** [attempts access], **Then** [access denied]

### Resource Constraint Criteria *(include if feature involves data fetching or external APIs)*
- **AC-R01**: **Given** [data operation], **When** [processing initiated], **Then** [processes at most N items]

## End-State Verification Outcomes

- **EST-001**: [Primary end-state journey or externally visible behavior that must be proven before merge]
- **EST-002**: [Secondary or failure-path end-state behavior that must be proven before merge]
- If the feature changes browser/UI behavior, include at least one explicit UI journey here and plan to prove it with a browser-level E2E suite.
- If an outcome explicitly requires screenshot comparison or visual-regression proof, annotate that outcome with `[visual_assertion_mode=screenshot_compare]` (or `visual_regression`) so later phases do not infer it from prose alone.
- Every `EST-*` outcome declared here must become a matching suite row in `plan.md -> ## End-State Verification Plan`, and that suite must set `Required = Yes`.

## User-Facing Routes

| Route | Kind | Purpose |
|---|---|---|
| / | page | Replace with real browser-visible page routes this feature must prove. |
| /api/example | api | Include API or non-browser routes only when they are feature-relevant and should not count toward browser route coverage. |

## Requirements

### Functional Requirements
- **FR-001**: System MUST [specific capability]
- **FR-002**: System MUST [specific capability]
- **FR-003**: Users MUST be able to [key interaction]

*Mark unclear requirements:* `[NEEDS CLARIFICATION: specific question]`

### Key Entities *(include if feature involves data)*
- **[Entity 1]**: [What it represents, key attributes]
- **[Entity 2]**: [What it represents, relationships]

### Resource Constraints *(include if feature involves data fetching or external APIs)*
- Data volume cap: [max items per operation]
- API call budget: [max calls per execution]
- Processing time limit: [max duration]

## API Contract *(include if this feature defines or changes external interfaces)*
- Endpoints / events / commands: [list affected interfaces]
- Request / input shape: [key fields or payload expectations]
- Response / output shape: [key fields, statuses, emitted events]
- Versioning / compatibility notes: [breaking vs non-breaking expectations]

## Non-Goals
- [Explicitly excluded scope item 1]
- [Explicitly excluded scope item 2]

## Non-Functional Requirements / SLIs & SLOs *(include if reliability-sensitive)*
- Critical user journeys: [list]
- SLIs: [availability, latency, correctness measures]
- SLOs: [targets, e.g. 99.9% over 30d]
- Ownership: [team, on-call, dashboards, runbooks]

## Constitution Alignment

- **[principle-id]**: [How this feature addresses the principle]
- **[principle-id]**: [How this feature addresses the principle]
- **N/A [principle-id]**: [Why this principle doesn't apply]

## Assumptions & Unknowns

| ID | Statement | Type | Risk | Mitigation | Resolution |
|----|-----------|------|------|------------|------------|
| A-01 | [Assumption] | Assumption | High/Med/Low | [How to validate] | Pending |
| U-01 | [Unknown] | Unknown | High/Med/Low | [How to resolve] | Pending |

## Complexity Budget

- Comparable to: [Baseline feature from grounding-context.md]
- Estimated files: [number]
- Estimated LoC: [number]
- Classification: [Simple / Medium / Complex]
- Justification *(if exceeding baselines)*: [reason]
