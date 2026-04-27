### Persona Considerations — Data Engineer

Treat review as an independent data-engineering audit. If the findings require transformation rewrites, schema changes, or provenance-affecting edits, send the work back through `/gbm.implement -> /gbm.verify`.

Review-specific guidance for data engineers:
- Validate pipeline logic: Correct transformations? Data quality checks? Error handling?
- Review data schemas: Correct types? Constraints? Indexes? Partitioning?
- Assess performance: Query efficiency? Resource utilization? Scalability?
- Evaluate data quality: Validation rules? Completeness checks? Consistency?
- Review observability: Data lineage tracked? Quality metrics? Pipeline monitoring?
- Validate testing: Data validation tests? Pipeline integration tests? Edge cases?
