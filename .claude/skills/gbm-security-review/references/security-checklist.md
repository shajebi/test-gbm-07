# Security Review Checklist

OWASP-aligned checklist for the `gbm-security-review` skill. Each item maps to an OWASP Top 10 (2021) category. Use this as a systematic sweep during security review — every applicable item must be checked, not just the ones that seem relevant at first glance.

---

## A01: Broken Access Control

- [ ] Every endpoint/operation has an explicit authorization check (not just authentication).
- [ ] Authorization is enforced server-side, not client-side only.
- [ ] No direct object references without ownership validation (IDOR).
- [ ] Deny by default: unauthenticated requests are rejected unless the endpoint is explicitly public.
- [ ] CORS policy is restrictive: allowed origins, methods, and headers are explicitly listed.
- [ ] Rate limiting is applied to authentication and sensitive operations.
- [ ] No privilege escalation paths: regular users cannot access admin functionality.
- [ ] File upload restrictions: type, size, and storage location are validated server-side.

## A02: Cryptographic Failures

- [ ] Sensitive data is encrypted at rest (database fields, file storage).
- [ ] Sensitive data is encrypted in transit (TLS for all external and inter-service communication).
- [ ] No deprecated algorithms (MD5, SHA1 for security, DES, RC4).
- [ ] Cryptographic keys are not hardcoded in source.
- [ ] Key rotation strategy is documented or referenced.
- [ ] Passwords are hashed with a modern algorithm (bcrypt, scrypt, Argon2) with salt.
- [ ] No sensitive data in URLs, query strings, or GET parameters.

## A03: Injection

- [ ] All SQL queries use parameterized queries or prepared statements (no string concatenation).
- [ ] No shell command execution with user-controlled input (no `shell=True`, no unparameterized subprocess calls, no direct system-call wrappers).
- [ ] Path traversal prevented: user-supplied file paths are validated and canonicalized.
- [ ] Template injection prevented: user input is not passed to template engines without escaping.
- [ ] LDAP, XML, and NoSQL injection vectors are addressed where applicable.
- [ ] ORM usage does not bypass parameterization (no raw query backdoors).

## A04: Insecure Design

- [ ] Trust boundaries are explicitly identified and enforced.
- [ ] Threat model exists for features handling sensitive data or authentication.
- [ ] Business logic abuse scenarios are considered (e.g., unlimited retries, race conditions in transactions).
- [ ] Fail-closed design: errors result in denial, not permissive fallback.
- [ ] No security-sensitive decisions based on client-supplied data without server-side validation.

## A05: Security Misconfiguration

- [ ] Debug mode is disabled in production paths.
- [ ] Default credentials are not present in configuration or code.
- [ ] HTTP security headers are set: Content-Security-Policy, X-Content-Type-Options, X-Frame-Options, Strict-Transport-Security.
- [ ] Error messages do not expose stack traces, internal paths, or system information to external users.
- [ ] Unnecessary features, ports, and services are disabled.
- [ ] Cloud/infrastructure permissions follow least privilege.

## A06: Vulnerable and Outdated Components

- [ ] No dependencies with known CVEs at the time of review.
- [ ] Dependencies are pulled from trusted registries only (no arbitrary URLs or mirrors).
- [ ] Lock files (package-lock.json, poetry.lock, go.sum) are committed and up to date.
- [ ] No deprecated libraries used when maintained alternatives exist.
- [ ] Transitive dependencies are audited (not just direct dependencies).

## A07: Identification and Authentication Failures

- [ ] Authentication tokens are not exposed in URLs or logs.
- [ ] Session tokens are invalidated on logout and password change.
- [ ] Multi-factor authentication is supported where required by policy.
- [ ] Brute-force protection: account lockout or exponential backoff on failed attempts.
- [ ] Credential recovery does not leak information (no "user not found" vs "wrong password" distinction).
- [ ] API keys and service tokens have expiration and rotation policies.

## A08: Software and Data Integrity Failures

- [ ] CI/CD pipeline artifacts are verified (checksums, signatures).
- [ ] No deserialization of untrusted data without validation.
- [ ] Software updates use verified sources with integrity checks.
- [ ] No auto-update mechanisms that bypass code review.

## A09: Security Logging and Monitoring Failures

- [ ] Authentication events (success and failure) are logged.
- [ ] Authorization failures are logged with sufficient context for investigation.
- [ ] Logs do not contain sensitive data (passwords, tokens, PII, credit card numbers).
- [ ] Log injection is prevented (user input in log messages is sanitized).
- [ ] Alerting thresholds exist for suspicious patterns (multiple failed logins, privilege escalation attempts).

## A10: Server-Side Request Forgery (SSRF)

- [ ] URLs constructed from user input are validated against an allowlist.
- [ ] No internal network addresses (127.0.0.1, 10.x, 192.168.x, metadata endpoints) are reachable via user-supplied URLs.
- [ ] DNS rebinding is mitigated where URL validation is performed.
- [ ] Redirect following is disabled or limited for outbound HTTP requests with user-supplied URLs.

---

## Three-Tier Boundary Validation

These checks apply across all OWASP categories and validate the defense-in-depth boundary model.

### Trust boundary (ingress)
- [ ] All external input is validated and sanitized before crossing into business logic.
- [ ] Authentication is verified at the gateway/middleware layer, not deferred to individual handlers.
- [ ] Input size limits are enforced at the boundary (request body, headers, query parameters).

### Service boundary (inter-domain)
- [ ] Cross-service calls are authenticated and authorized (service-to-service tokens, mTLS).
- [ ] No implicit trust between services: each service validates its inputs independently.
- [ ] Sensitive data is not passed in query strings or logged at service boundaries.

### Data boundary (storage)
- [ ] Encryption at rest for sensitive fields (PII, credentials, financial data).
- [ ] Parameterized queries only: no string interpolation in SQL or query builders.
- [ ] No raw credential storage: all secrets use a secrets manager or encrypted vault.
- [ ] Audit logging for data access on sensitive tables/collections.
