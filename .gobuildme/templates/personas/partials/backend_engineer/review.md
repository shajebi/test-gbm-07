### Persona Considerations — Backend Engineer

Treat review as an independent backend audit. Minor non-behavioral cleanup is acceptable, but findings that change behavior, contracts, or checker provenance must go back through `/gbm.implement -> /gbm.verify`.

Review-specific guidance for backend engineers:
- Validate API design: RESTful conventions? Versioning? Backwards compatibility?
- Review data access: Efficient queries? N+1 problems? Transaction boundaries?
- Assess error handling: Proper exceptions? Logging? Graceful degradation?
- Evaluate performance: Response times? Resource utilization? Caching strategies?
- Review testing: Unit tests? Integration tests? Edge cases covered?
- Validate code quality: SOLID principles? DRY? Readability? Maintainability?
