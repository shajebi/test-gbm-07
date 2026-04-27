# Constitution: Platform Team

> For infrastructure and platform teams managing shared services,
> APIs, and developer tools. Balances velocity with stability.

## Principles

- PRINCIPLE: API contracts are sacred — breaking changes require explicit migration plans
  - enforcement: block
  - scope: project

- PRINCIPLE: Observability by default — every service must be monitorable
  - enforcement: warn
  - scope: project

- PRINCIPLE: Test the contract, not the implementation — integration tests at boundaries
  - enforcement: warn
  - scope: project

- PRINCIPLE: Architecture docs are living documents — update when patterns change
  - enforcement: warn
  - scope: project

- PRINCIPLE: Cross-repo dependencies must be explicit — no hidden coupling
  - enforcement: block
  - scope: workspace

## Workflow Enforcement

```yaml
workflow_enforcement:
  setup_gate_mode: block
  task_completion_gate: block
  coverage_gate_mode: warn
  evidence_gate: warn
  code_quality_gate: block
  architecture_gate_mode: warn
  tdd_mode: warn
  ai_slop_gate_mode: warn
  plan_quality_gate: warn
  dod_mode: off
  root_ambiguity_mode: block
  dependency_blocking_gate: block
```

## Notes

- Setup, task completion, code quality, and dependency gates are `block` — core discipline
- Coverage and evidence are `warn` — encouraged but not blocking for platform velocity
- Root ambiguity and dependency blocking are `block` — workspace integrity is critical
- Architecture is `warn` — docs should stay current but don't block deploys
- Use full workflow for new services; lite for feature additions to existing services
