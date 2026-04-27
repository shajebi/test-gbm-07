---
description: "[one-line summary from request.md]"
metadata:
  feature_name: "[branch-name]"
  artifact_type: spec
  spec_semantics: true
  created_timestamp: "[ISO 8601]"
  created_by_git_user: "[git user.name]"
  workflow_mode: lite
  input_summary:
    - "[What from request.md]"
    - "[Why from request.md]"
---

# Spec: [feature-name]

## Summary
[One sentence summarizing the change and why it matters]

## Capability Area
[capability-slug]
Status: [ADDS new capability | MODIFIES existing]

## Acceptance Criteria

### Happy Path
- **AC-001**: **Given** [precondition], **When** [user action], **Then** [expected result] `[ADDS|MODIFIES]`
- **AC-002**: **Given** [precondition], **When** [user action], **Then** [expected result] `[ADDS|MODIFIES]`

### Error Handling
- **AC-E01**: **Given** [error condition], **When** [action attempted], **Then** [graceful behavior]

### Edge Cases
- **AC-B01**: **Given** [boundary condition], **When** [action], **Then** [expected behavior]

## Non-Goals
[From request.md constraints, or "None documented"]
