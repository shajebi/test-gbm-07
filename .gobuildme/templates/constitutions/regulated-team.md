# Constitution: Regulated Team

> For teams in regulated industries (fintech, healthcare, government)
> where audit trails, evidence, and compliance are mandatory.

## Principles

- PRINCIPLE: Every change must be traceable — full audit trail from request to merge
  - enforcement: block
  - scope: org

- PRINCIPLE: Evidence-backed verification — no claim without proof
  - enforcement: block
  - scope: project

- PRINCIPLE: Security review is mandatory — every PR must address security implications
  - enforcement: block
  - scope: project

- PRINCIPLE: No code without tests — TDD is the default, exceptions must be justified
  - enforcement: warn
  - scope: project

- PRINCIPLE: Architecture documentation must stay current — stale docs are a compliance risk
  - enforcement: block
  - scope: project

## Workflow Enforcement

```yaml
workflow_enforcement:
  setup_gate_mode: block
  task_completion_gate: block
  coverage_gate_mode: strict
  evidence_gate: block
  code_quality_gate: block
  architecture_gate_mode: block
  tdd_mode: strict
  ai_slop_gate_mode: strict
  plan_quality_gate: block
  dod_mode: warn
  root_ambiguity_mode: warn
  dependency_blocking_gate: block
```

## Notes

- Most gates are in `block` mode — they prevent shipping non-compliant work
- Coverage and TDD are `strict` — test-first is enforced, not just encouraged
- AI slop detection is `strict` — no placeholder code ships
- Use full workflow (`/gbm.request → ... → /gbm.push`) for all changes
- Lite preserves configured blocking gates; quickfix remains the only intentionally lighter workflow
