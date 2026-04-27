---
name: gbm-security-review
description: >
  Security-focused review pass for GoBuildMe projects. Checks authentication
  and authorization, data exposure, secret handling, injection risks, and unsafe
  defaults. Invoked by /gbm.review against implementation files in scope.
  Outputs security findings with severity ratings aligned to OWASP Top 10.
  CRITICAL findings always block; unresolved HIGH findings block unless
  explicitly accepted.
user-invocable: false
allowed-tools:
  - Read
  - Glob
  - Grep
---

## GoBuildMe Context

> **Role**: Security vulnerability reviewer for `/gbm.review`.
> Runs against implementation files in scope (`scope.json`). Findings surface in the review report.
> Analysis-only: `/gbm.review` persists review artifacts. CRITICAL findings always block; unresolved HIGH findings block unless explicitly accepted.

**Path resolution (workspace-aware):**
- Use preflight-resolved variables when available: `GBM_ROOT`, `ARCHITECTURE_DIRS`, `CONSTITUTION_PATH`, `FEATURE_DIR`.
- Architecture search order is module-level then root-level via `ARCHITECTURE_DIRS`.
- Fall back to nearest `.gobuildme/` only when preflight variables are unavailable.

Load before executing (skip silently if not found):

| Resource | Path |
|----------|------|
| Session state | `$GBM_ROOT/.gobuildme/session-state.md` |
| Constitution | `$CONSTITUTION_PATH` |
| Architecture meta | `<arch_dir>/.architecture-meta.yaml` for each `<arch_dir>` in `ARCHITECTURE_DIRS` |
| System analysis | `<arch_dir>/system-analysis.md` |
| Technology stack | `<arch_dir>/technology-stack.md` |
| Component architecture | `<arch_dir>/component-architecture.md` |
| Integration landscape | `<arch_dir>/integration-landscape.md` |
| Security architecture | `<arch_dir>/security-architecture.md` for each `<arch_dir>` in `ARCHITECTURE_DIRS` |
| Data architecture | `<arch_dir>/data-architecture.md` |
| Flow diagrams | `<arch_dir>/flow-diagrams.md` |
| Dependency graph | `<arch_dir>/dependency-graph.md` |
| Module architecture (monorepo) | `<arch_dir>/module-architecture/*.md` |
| Architecture summary | `<arch_dir>/architecture-summary.md` |
| Grounding context | `<arch_dir>/grounding-context.md` |
| Lessons learned | `<arch_dir>/lessons-learned.md` |
| Feature request | `$FEATURE_DIR/request.md` |
| Feature spec | `$FEATURE_DIR/spec.md` |
| Feature plan | `$FEATURE_DIR/plan.md` |
| Feature tasks | `$FEATURE_DIR/tasks.md` |
| Feature scope | `$FEATURE_DIR/scope.json` |
| Feature patterns | `$FEATURE_DIR/patterns.md` |
| Locked decisions | `$FEATURE_DIR/decisions.md` |
| Verification matrix | `$FEATURE_DIR/verification/verification-matrix.json` |
| Feature architecture context | `$FEATURE_DIR/docs/technical/architecture/feature-context.md` |

**Feature dir resolution**: Use preflight-provided `FEATURE_DIR` when available. Otherwise read `Feature directory:` from session-state.md. If unresolved, emit:
`"⚠️ FEATURE_DIR unresolved — security review scope confidence is reduced."`
and continue (non-blocking).

---

## Skill: Security Review

Purpose: systematic security review aligned with OWASP Top 10 and constitution security constraints.

### Prerequisite checks

1. If `$FEATURE_DIR/spec.md` is missing, emit:
   `"⚠️ spec.md missing — threat and AC-alignment checks may be incomplete."`
   and continue (non-blocking).
2. If `$FEATURE_DIR/scope.json` is missing, emit:
   `"⚠️ scope.json missing — reviewing feature-related implementation files with reduced scope precision."`
   and continue (non-blocking).
3. If `$FEATURE_DIR/verification/verification-matrix.json` is missing, emit:
   `"⚠️ verification-matrix.json missing — AC-level security verification evidence is reduced."`
   and continue (non-blocking).
4. If `security-architecture.md` is absent in all architecture directories, emit:
   `"⚠️ security-architecture.md missing — security review will rely on OWASP baseline only; run /gbm.architecture to document project security controls."`
   and continue (non-blocking).

### Review domains

**1. Authentication & authorization**
- All endpoints/operations have explicit authN and authZ checks.
- No privilege escalation paths.
- Session management follows best practices.
- Verify against documented security controls in `security-architecture.md` when present.

**2. Injection risks**
- SQL injection (parameterized queries required)
- Command injection (no shell=True with user input)
- Path traversal (no user-controlled paths without validation)
- Template injection

**3. Sensitive data handling**
- No credentials, secrets, or PII in logs.
- No hardcoded secrets in source.
- Appropriate encryption at rest and in transit.
- Data minimization (only collect what is needed).

**4. Error handling and information disclosure**
- Error messages do not leak stack traces or internal paths to external users.
- Failures fail closed (deny by default).

**5. Dependency security**
- No use of deprecated or known-vulnerable library versions.
- No dependencies pulled from untrusted sources.

**6. Unsafe defaults**
- Debug modes disabled in production paths.
- CORS, CSP, and HTTP security headers applied where relevant.
- Rate limiting on authentication and sensitive operations.

### Output format

For each finding:
```
[SEVERITY] OWASP: <category>
File: <path>:<line>
Finding: <description>
Required fix: <specific remediation>
```

Severities: CRITICAL | HIGH | MEDIUM | LOW

CRITICAL findings are always blocking. HIGH findings block unless explicitly accepted with rationale by the `/gbm.review` decision owner.

Return in command response only:
- `SECURITY_REVIEW: PASS | NEEDS_ATTENTION | BLOCKED`
- `Blocking Findings` (CRITICAL and unresolved HIGH)
- `Advisory Findings` (MEDIUM/LOW)
- `Coverage Notes` (scope precision, missing security-architecture impact)

## When to Use

**Positive triggers** — run this skill when:
- Implementation files have been added or modified as part of a feature or fix.
- `/gbm.review` is executing its security review pass against in-scope files.
- The change touches authentication, authorization, data access, API boundaries, or secret handling.
- New external dependencies are introduced.
- The feature handles user input, file paths, or external data.

**Negative exclusions** — do NOT run this skill when:
- Only documentation, config (non-secret), or non-code files changed.
- The change is a pure formatting/linting pass with zero logic changes.
- The feature is still in spec or plan phase with no implementation artifacts yet.
- The change is limited to unit test files that do not touch production code paths.

## Anti-Rationalization Table

| Excuse | Factual rebuttal |
|--------|-----------------|
| "Internal tooling, security does not matter." | Internal tools get compromised. They often have weaker controls, broader access, and are the first target in lateral movement after an initial breach. |
| "We are behind a firewall." | Firewalls protect the perimeter. They do not prevent insider threats, supply chain attacks, or compromised credentials from accessing internal services. |
| "No user input, so no injection risk." | Configuration files, environment variables, database records, and message queue payloads are all attacker-controlled input vectors that bypass "no user input" assumptions. |
| "We will add security later." | Security retrofitting costs 10-100x more than building it in. The Three-Tier Boundary pattern (trust boundary at ingress, service boundary between domains, data boundary at storage) must be validated at review time, not deferred. |
| "The framework handles security." | Frameworks provide security primitives. They do not configure themselves. Missing CORS headers, disabled CSRF protection, permissive rate limits, and default credentials are all framework-available but developer-configured. |

**Three-Tier Boundary validation** (merge into review domains):
- **Trust boundary (ingress)**: All external input validated and sanitized before crossing into business logic. Authentication verified at the gateway/middleware layer.
- **Service boundary (inter-domain)**: Cross-service calls authenticated and authorized. No implicit trust between services. Sensitive data not passed in query strings or logs.
- **Data boundary (storage)**: Encryption at rest for sensitive fields. Parameterized queries only. No raw credential storage. Audit logging for data access.

See `references/security-checklist.md` for the full OWASP-aligned checklist.

## Red Flags

Observable signs this skill is being bypassed or undermined:

1. **PASS returned on code that handles authentication or secrets** — these paths almost always have at least advisory findings; a clean pass warrants scrutiny.
2. **No OWASP category mapping** — findings that omit the OWASP alignment are not following the output format and may be superficial.
3. **security-architecture.md missing warning is absent** — if the warning was not emitted and the file does not exist, the prerequisite check was skipped.
4. **All findings are MEDIUM or LOW** — downgrading injection or auth bypass findings to avoid blocking is a rationalization pattern.
5. **Scope limited to "main feature file" only** — security review must cover utility modules, error handlers, and infrastructure adapters that the feature depends on.
6. **Generic remediation advice** — "fix the security issue" without specifying the exact parameterized query, header, or validation check needed is not actionable.
7. **Dependency review skipped** — new dependencies must be checked for known CVEs and untrusted sources.
8. **No coverage notes when context is missing** — omitting the coverage impact of missing scope.json or security-architecture.md hides reduced review confidence.

## Verification / Exit Criteria

The security review is complete when ALL of the following are true:

- [ ] All 6 review domains have been evaluated against every in-scope implementation file.
- [ ] Every finding includes `file:line` evidence, OWASP category mapping, and a specific remediation.
- [ ] CRITICAL findings are listed as always-blocking; HIGH findings are listed as blocking-unless-accepted.
- [ ] Three-Tier Boundary validation was performed (trust, service, data boundaries checked).
- [ ] Dependency security (domain 5) was checked for new or updated dependencies.
- [ ] Unsafe defaults (domain 6) were verified: debug modes, CORS, CSP, rate limiting.
- [ ] Output includes the tri-state status (`SECURITY_REVIEW: PASS | NEEDS_ATTENTION | BLOCKED`).
- [ ] Coverage notes accurately reflect any missing context artifacts (security-architecture.md, scope.json).

### Gate note

This skill performs analysis only. `/gbm.review` is responsible for aggregating findings from all review skills and persisting `review-summary.md` and `review-details.md`. CRITICAL findings must surface as blockers in the `/gbm.review` output.
