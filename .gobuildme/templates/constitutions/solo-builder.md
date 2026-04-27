# Constitution: Solo Builder

> Optimized for individual developers working on personal or small projects.
> Lightweight governance with fast iteration.

## Principles

- PRINCIPLE: Move fast with confidence — ship working code, not ceremony
  - enforcement: inform
  - scope: project

- PRINCIPLE: Tests before merge — every PR has meaningful test coverage
  - enforcement: warn
  - scope: project

- PRINCIPLE: Keep it simple — avoid over-engineering for hypothetical requirements
  - enforcement: inform
  - scope: project

## Workflow Enforcement

```yaml
workflow_enforcement:
  setup_gate_mode: warn
  task_completion_gate: warn
  coverage_gate_mode: warn
  evidence_gate: off
  code_quality_gate: warn
  architecture_gate_mode: off
  tdd_mode: warn
  ai_slop_gate_mode: warn
  plan_quality_gate: off
  dod_mode: off
  root_ambiguity_mode: off
  dependency_blocking_gate: off
```

## Notes

- Most gates are in `warn` mode — they flag issues but never block
- Architecture and evidence gates are off — solo builders don't need formal verification
- TDD is encouraged (warn) but not enforced (no strict mode)
- Use `/gbm.lite` workflow for most features; `/gbm.quickfix` for small fixes
