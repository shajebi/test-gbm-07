# Organizational Rules
<!-- LOCKED: This file is system-managed. Do not edit directly. Updates come via gobuildme upgrade. -->

<!-- PRINCIPLE: organizational-governance-baseline -->
<!-- area: governance -->
<!-- enforcement: block -->
<!-- applies_to: all -->
<!-- evidence_required: false -->
<!-- layer: org -->
### Organizational Governance Baseline

These rules are non-negotiable and apply to all projects in the organization.
They cannot be overridden by project or squad constitutions.
Lower layers can tighten enforcement (warn -> block) but never weaken it.

<!-- PRINCIPLE: gofundme-engineering-rules -->
<!-- area: engineering -->
<!-- enforcement: block -->
<!-- applies_to: all -->
<!-- evidence_required: false -->
<!-- layer: org -->
### GoFundMe Engineering Rules

The following rules are mandatory for all work under GoFundMe. They are non-negotiable and must not be removed or weakened by project-level changes.

- No hardcoding of values in the source code is allowed. Configuration, secrets, and environment values must be injected via appropriate mechanisms.
- No mock data, simulated logic, or fake implementations in production code. All code must interact with real services, APIs, and data sources. Test fixtures and database seeds for development/testing environments are acceptable but must be clearly isolated from production code paths.
- Do not create tests or scripts in the repository root. Place tests under `tests/` (or language-specific test directories) and automation under `.gobuildme/scripts/` (or language-specific script directories).
- Always create and run a comprehensive test suite appropriate to the change (unit, integration, end-to-end as needed). CI must execute these tests.
- Security review is non-negotiable. Changes must pass security checks and reviews before merge and release.
- Never commit directly to protected branches (`main`, `master`, `develop`, `dev`, `staging`, `production`, `prod`). Create a feature branch first if not already on one. The harness scripts will block commits on protected branches.

<!-- PRINCIPLE: ai-documentation-research -->
<!-- area: documentation -->
<!-- enforcement: warn -->
<!-- applies_to: full,lite -->
<!-- evidence_required: false -->
<!-- layer: org -->
### AI Agent Documentation Research Standards

When creating specs/plans/code using packages, libraries, frameworks, or technologies:

- **Verify before implementing**: Use Context7 MCP server (preferred) or online search (fallback: official docs, version-specific sources) to confirm API signatures, method names, parameters, return types, configuration options
- **Never assume**: No guessing method signatures, package APIs, environment variables, or undocumented behavior. Verify first, not after errors.
- **Document sources**: Cite research in code comments/spec artifacts with version numbers (e.g., `// Context7: axios@1.6.0 AxiosRequestConfig.timeout`)
- **Enforcement**: `/gbm.specify` and `/gbm.plan` must demonstrate research for any third-party packages/libraries/frameworks introduced or modified


<!-- PRINCIPLE: security-requirements -->
<!-- area: security -->
<!-- enforcement: block -->
<!-- applies_to: all -->
<!-- evidence_required: true -->
<!-- layer: org -->
### Security Requirements

The following security practices are mandatory and apply to all services, CLIs, scripts, and workflows:

- Secrets & Config
  - No secrets in source, examples, or logs. Use a secrets manager; never commit `.env` with secrets.
  - Mask secrets in CI logs. Rotate credentials; prefer short-lived tokens and IAM roles over static keys.
  - Use configuration by environment with secure defaults. Disallow "debug=true" in production.

- Dependency & Supply Chain
  - Pin dependencies (lockfiles) and enable automated updates (Dependabot/Renovate) with SCA gating: block High/Critical vulns.
  - Enable code scanning (CodeQL where applicable) and secrets scanning; CI must fail on critical findings.
  - Produce an SBOM for build artifacts when feasible and sign artifacts/container images.
  - For downloaded tools, verify checksums/signatures; avoid `curl | bash` without verification.

- Data Protection
  - Enforce TLS 1.2+ in transit; encrypt sensitive data at rest using managed KMS.
  - Never log PII, secrets, or tokens. Redact on ingestion; use structured logging with security events and audit trails.

- Application Hardening
  - Validate inputs and encode outputs to prevent injection; validate file paths and sizes.
  - Apply security headers (at minimum: HSTS, CSP, X-Content-Type-Options, Referrer-Policy, X-Frame-Options as relevant).
  - Protect against CSRF/SSRF; restrict CORS origins explicitly (no `*` for credentials).

- Access & Authorization
  - Follow least-privilege for service accounts and CI permissions; use role-based access with separation of duties.
  - Require code review by an engineer not authoring the change for security-sensitive code.

- Incident Preparedness
  - Provide runbooks for security-relevant components and define alert thresholds; ensure alerts integrate with on-call.

<!-- PRINCIPLE: oss-licensing -->
<!-- area: compliance -->
<!-- enforcement: block -->
<!-- applies_to: all -->
<!-- evidence_required: false -->
<!-- layer: org -->
### AI-Generated Code & Open Source Licensing

**Assume AI-generated code may include OSS.** Any code generated or suggested by AI that introduces or modifies the use of a framework, library, or dependency must be treated as potentially open-source-licensed.

| **Go** | **Caution** | **Stop** |
| --- | --- | --- |
| No Legal approval needed for any use | Legal approval required to distribute | Legal approval required for any use |
| MIT, Apache-2.0, BSD 2/3-Clause | LGPL, GPL with exceptions, EPL-2.0 | AGPL, RPL, **unlisted licenses** |

**Key rule:** If you cannot confidently map a license to **Go** or **Caution**, treat it as **Stop** until Legal confirms.

When AI suggests code that adds/modifies dependencies:
1. Identify the license (LICENSE file, docs, package metadata)
2. Confirm Roadmap category (Go / Caution / Stop)
3. Obtain required approvals
4. Document in PR with dependency table showing license and Roadmap category
5. Add to OSS inventory and maintain attribution

<!-- PRINCIPLE: locale-compliance -->
<!-- area: i18n -->
<!-- enforcement: warn -->
<!-- applies_to: full,lite -->
<!-- evidence_required: true -->
<!-- layer: org -->
### International Locale Compliance

All user-facing pages deployed to international locales MUST comply with locale-specific regulatory requirements.

- Before modifying locale-sensitive pages, routes, or translations: check the D32 locale compliance dimension (`dimensions/32-regional-locale-compliance.json`) for applicable requirements
- `block`-enforcement requirements (e.g., fee disclaimers, legal notices) MUST be satisfied before merge
- `warn`-enforcement requirements MUST be acknowledged with rationale if not addressed
- Changes to locale-sensitive files trigger automated compliance checks via the `gbm-locale-compliance` skill and `validate-locale-compliance` scripts
- New locales require Int'l team sign-off before launch
- The `locale_compliance_gate` in manifest.json controls enforcement level (off/warn/block)

**Enforcement**: `/gbm.review` invokes the `gbm-locale-compliance` skill when D32 data exists. `/gbm.push` runs deterministic locale validation via `ready-to-push.sh`. See architecture dimension 32 for full locale requirements.

<!-- PRINCIPLE: workspace-rules -->
<!-- area: workspace -->
<!-- enforcement: warn -->
<!-- applies_to: all -->
<!-- evidence_required: false -->
<!-- layer: org -->
### Workspace Meta-Repo Rules

1. Workspace root repo tracks only workspace-level assets (`.gobuildme/**`, workspace docs/config)
2. Child code repos must not be tracked by the workspace root repo. Use a strict allowlist in root `.gitignore` (recommended), or explicit ignore entries for child repo directories.
3. Do not use blanket staging from workspace root (`git add -A`, `git commit -am`). Stage only allowlisted paths explicitly.
4. Feature implementation commits/pushes happen only inside the impacted child repo(s). Workspace root commits are governance/coordination-only.
