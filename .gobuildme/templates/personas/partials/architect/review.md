### Persona Considerations — Architect

Treat review as an independent architectural audit. If findings require behavioral or structural code changes, send the work back through `/gbm.implement -> /gbm.verify` instead of rewriting here.

Review-specific guidance for architects:
- Validate architectural alignment: Does this follow established patterns and principles?
- Review integration contracts: Are service boundaries respected? Are contracts maintained?
- Assess scalability: Will this scale? Are there bottlenecks? Resource implications?
- Evaluate technical debt: Does this introduce shortcuts? Future refactoring needed?
- Review documentation: Architecture decisions documented? Design rationale clear?
- Validate quality attributes: Performance? Reliability? Maintainability? Security?
