# Tasks: [FEATURE NAME]

**Input**: `request.md`, `spec.md`, `plan.md`, `decisions.md` (if present), `docs/references/` (if present), `policies/dev-environment.md` (if present)
**Purpose**: Compact implementation checklist for lite workflow changes

## Lite Task Rules

- Maximum 5 tasks total
- Reserve the final two tasks for verification:
  - Penultimate task: `Run tests and fix any failures`
  - Final task: `Self-review changes`
- This leaves at most 3 implementation/design/documentation tasks before the verification tail
- Single flat checklist only
- One-line task descriptions with concrete deliverables
- No phases, no sub-tasks, no dependency prose
- Keep exact files/artifacts visible in the task text

## Fidelity Rules

- Every explicit in-scope deliverable from the request, resolved references, locked decisions, and dev-environment context must appear in at least one task
- Bundle only closely related work; never hide a requested outcome behind generic wording like `infra`, `docs`, or `backend work`
- If deployment remains in scope, mention the deployment artifact explicitly (`Dockerfile`, `Helm chart`, health checks, image build, deployment docs, etc.)
- If the real scope cannot be represented faithfully in 5 tasks, do not compress it — reduce scope or escalate to full workflow

## Output Shape

```markdown
# Tasks: [FEATURE NAME]

- [ ] [Task 1 with exact deliverables]
- [ ] [Task 2 with exact deliverables]
- [ ] [Task 3 with exact deliverables]
- [ ] Run tests and fix any failures
- [ ] Self-review changes
```

## Quality Bar

- Prefer action + artifact wording, e.g. `Implement backend/main.py and backend/routes/calculator.py for expression + memory APIs`
- Mention user-visible or acceptance-critical outcomes when they drive the work
- Keep deployment, verification, and documentation visible when they are part of scope
