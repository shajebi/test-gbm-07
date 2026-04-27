# Testing Patterns Reference

Progressive-disclosure reference for the `gbm-tdd-cycle` skill. Load when deeper guidance is needed on specific testing strategies.

---

## Unit Test Patterns

### Arrange-Act-Assert (AAA)

Structure every unit test in three clear phases:

1. **Arrange** — Set up inputs, dependencies, and expected state
2. **Act** — Call the function or method under test
3. **Assert** — Verify the output or side effect matches expectations

Keep each phase short. If Arrange is long, the unit under test may have too many dependencies.

### Single Assertion Principle

Each test should verify one behavior. Multiple assertions are acceptable only when they describe the same logical outcome (e.g., checking both status code and response body of a single API call).

### Naming Conventions

Test names should describe the behavior, not the implementation:

| Weak | Strong |
|------|--------|
| `test_calculate` | `test_calculate_returns_zero_for_empty_input` |
| `test_error` | `test_raises_validation_error_when_email_missing` |
| `test_process` | `test_process_skips_inactive_users` |

### Boundary Testing

Always test:
- Empty inputs (empty string, empty list, None/null)
- Single-element inputs
- Maximum/minimum valid values
- Values just outside valid range
- Type boundaries (int overflow, float precision)

---

## Integration Test Patterns

### Test Real Boundaries

Integration tests exist to verify that components work together. Use real implementations at integration boundaries:

- Real database (use test containers or in-memory equivalents)
- Real HTTP calls (use local test servers or recorded fixtures)
- Real file system operations (use temporary directories)

### Isolation Between Tests

Each integration test must:
- Set up its own state (no dependency on test execution order)
- Clean up after itself (or use transactions that roll back)
- Not share mutable state with other tests

### Fixture Management

- Use factory functions or builder patterns for test data, not raw constructors
- Name fixtures by their role in the test, not their data content
- Keep fixture data minimal — only set fields relevant to the test

---

## Edge Case Patterns

### Error Path Testing

For every happy path, identify and test:
- Invalid input (wrong type, out of range, malformed)
- Missing dependencies (service unavailable, file not found)
- Timeout and retry scenarios
- Concurrent access conflicts
- Partial failures (some items succeed, some fail in a batch)

### Null/None/Undefined Handling

Test every function parameter with null/None when the type system allows it. Even in strongly typed languages, null can arrive through deserialization, database queries, or external APIs.

### Race Condition Testing

When testing concurrent code:
- Use deterministic scheduling where possible (test hooks, manual thread control)
- Test with timing-independent assertions (eventual consistency, not "sleep and check")
- Verify idempotency: running the operation twice produces the same result as once

---

## Mocking Strategies

### When to Mock

Mock when the dependency:
- Is slow (network calls, disk I/O in unit tests)
- Is non-deterministic (system clock, random number generation)
- Has side effects you cannot reverse in tests (sending emails, charging cards)
- Is not the subject of the current test

### When NOT to Mock

Do not mock:
- The system under test itself
- Pure functions or value objects
- Data structures (use real instances)
- Dependencies when testing integration behavior

### Mock Hygiene

- Verify mock interactions only when the interaction IS the behavior under test
- Prefer stubs (return canned data) over mocks (verify call patterns) for dependencies
- Never mock what you do not own — wrap third-party APIs in your own interface, then mock your interface
- Reset or recreate mocks between tests — shared mock state causes flaky tests

### Test Doubles Hierarchy

Use the simplest double that satisfies the test:

1. **Dummy** — passed but never used (placeholder for required parameters)
2. **Stub** — returns predetermined data
3. **Spy** — records calls for later verification
4. **Mock** — pre-programmed with expectations, verified automatically
5. **Fake** — working implementation with shortcuts (in-memory database, local file store)

---

## Test Data Management

### Factory Pattern

Create test data through factory functions that provide sensible defaults:

```
# Good: factory with overrides
create_user(email="test@example.com")  # everything else has defaults

# Bad: manual construction with every field
User(id=1, name="Test", email="test@example.com", role="user", created_at=now(), ...)
```

### Data Independence

- Tests must not depend on data from other tests
- Tests must not depend on database seed data
- Tests must not depend on external data sources
- Each test creates exactly the data it needs

### Sensitive Data

- Never use real user data, credentials, or PII in tests
- Use obviously fake data (test@example.com, 555-0100)
- Never commit API keys, tokens, or secrets in test fixtures

---

## Anti-Patterns to Avoid

| Anti-Pattern | Problem | Fix |
|--------------|---------|-----|
| **Tautological test** | Assertion derived from function under test | Assert against a known, independently computed expected value |
| **Ice cream cone** | Many E2E tests, few unit tests | Invert the pyramid: most tests should be unit tests |
| **Shared mutable state** | Tests pass alone, fail together | Give each test its own state; no global variables |
| **Sleep-based assertions** | Flaky timing-dependent tests | Use polling, callbacks, or deterministic scheduling |
| **Test-per-method** | Tests are coupled to implementation | Test behaviors, not methods — one behavior may span methods |
| **Overmocking** | Tests pass but code is broken | Mock less; test with real collaborators where practical |
| **God fixture** | One fixture file for all tests | Small, focused factories per test module |
| **Assertion-free test** | Test runs code but checks nothing | Every test must have at least one meaningful assertion |
