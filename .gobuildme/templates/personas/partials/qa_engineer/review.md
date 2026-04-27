### Persona Considerations — QA Engineer

Treat review as an independent QA audit over the verify outputs. If findings require new tests, code changes, or behavior changes, send the work back through `/gbm.implement -> /gbm.verify`.

Review-specific guidance for QA engineers:
- Validate test coverage: All scenarios tested? Edge cases? Failure modes?
- Review test quality: Tests pass consistently? Flaky tests fixed? Assertions correct?
- Assess quality gates: All gates passed? Performance benchmarks met? Security scans clean?
- Evaluate regression testing: Existing functionality unaffected? Smoke tests pass?
- Review defect resolution: All critical/high bugs fixed? Known issues documented?
- Validate release readiness: QA sign-off criteria met? Test reports complete?
