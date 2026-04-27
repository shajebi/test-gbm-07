---
name: gbm-ci-cd
description: >
  CI/CD automation guidance for GoBuildMe projects. Provides reference knowledge
  on quality gate pipelines, test matrix configuration, deployment automation,
  environment parity, build reproducibility, and artifact management. Invoked
  during /gbm.push to surface CI/CD considerations before merge. Analysis-only:
  does not modify files or trigger pipelines.
classification: reference
user-invocable: false
allowed-tools:
  - Read
  - Glob
  - Grep
---

## GoBuildMe Context

> **Role**: CI/CD reference advisor for the `/gbm.push` stage.
> Surfaces pipeline configuration considerations, test matrix gaps, and deployment
> automation guidance before code is merged. Does not modify files or trigger pipelines.

**Path resolution (workspace-aware):**
- Use preflight-resolved variables when available: `GBM_ROOT`, `ARCHITECTURE_DIRS`, `CONSTITUTION_PATH`, `FEATURE_DIR`.
- Architecture search order is module-level then root-level via `ARCHITECTURE_DIRS`.
- Fall back to nearest `.gobuildme/` only when preflight variables are unavailable.

Load before executing (skip silently if not found):

| Resource | Path |
|----------|------|
| Session state | `$GBM_ROOT/.gobuildme/session-state.md` |
| Constitution | `$CONSTITUTION_PATH` |
| Technology stack | `<arch_dir>/technology-stack.md` |
| Component architecture | `<arch_dir>/component-architecture.md` |
| Integration landscape | `<arch_dir>/integration-landscape.md` |
| Grounding context | `<arch_dir>/grounding-context.md` |
| Feature spec | `$FEATURE_DIR/spec.md` |
| Feature plan | `$FEATURE_DIR/plan.md` |
| Feature scope | `$FEATURE_DIR/scope.json` |
| Verification matrix | `$FEATURE_DIR/verification/verification-matrix.json` |

**Feature dir resolution**: Use preflight-provided `FEATURE_DIR` when available. Otherwise read `Feature directory:` from session-state.md. If unresolved, emit:
`"Warning: FEATURE_DIR unresolved -- CI/CD guidance scope confidence is reduced."`
and continue (non-blocking).

---

## Skill: CI/CD Automation Guidance

Purpose: provide actionable CI/CD configuration guidance to ensure that quality gates, test coverage, and deployment automation are properly configured before merge.

## When to Use

| Situation | Trigger |
|-----------|---------|
| Preparing to merge a feature branch | `/gbm.push` stage -- verify CI pipeline will validate the change |
| Adding new test types (integration, E2E, performance) | Ensure test matrix covers new test categories |
| Introducing a new deployment target | Verify environment parity and deployment automation |
| Changing build configuration | Confirm build reproducibility is maintained |
| Adding or modifying CI workflow files | Validate pipeline structure and gate ordering |

## Anti-Rationalization Table

These are common rationalizations that signal skipped CI/CD discipline. Do not accept them:

- **"We'll add CI later."** -- If it's not in CI now, it won't be caught. The merge is the deadline.
- **"It works on my machine."** -- That is precisely the problem CI solves. Document the environment delta.
- **"The tests are too slow for CI."** -- Slow tests need parallelization or tiered execution, not removal. Split the matrix.
- **"We only changed one file."** -- One file can break transitive dependencies across the entire build graph. Run the full affected subset.
- **"The flaky test isn't related."** -- Flaky tests erode trust in the pipeline. Quarantine and track, do not ignore.
- **"We'll fix the build in a follow-up PR."** -- A broken build blocks everyone. Fix forward or revert.

## Red Flags

Flag each of the following when detected:

- **No CI configuration found**: Project has no `.github/workflows/`, `.gitlab-ci.yml`, `Jenkinsfile`, `.circleci/`, or equivalent. Emit: `"CI pipeline configuration not found -- changes will merge without automated validation."`
- **Tests not in pipeline**: Test commands exist locally but are not referenced in any CI workflow step.
- **Missing environment matrix**: CI runs on a single OS/runtime version when the project targets multiple (check `technology-stack.md` for declared targets).
- **No artifact caching**: Build steps download dependencies on every run without caching (`actions/cache`, `pip cache`, `node_modules` cache, Go module cache).
- **Hardcoded secrets in CI config**: Credentials, tokens, or API keys appear as plain text in workflow files instead of using secrets/environment variables.
- **No branch protection**: CI runs but results are not required for merge (no branch protection rules or required status checks).
- **Missing deployment gates**: Production deployment is not gated behind test success and review approval.
- **Build non-reproducibility signals**: No lockfile committed (`package-lock.json`, `poetry.lock`, `go.sum`, `uv.lock`), or lockfile is in `.gitignore`.
- **No test coverage reporting**: Tests run but coverage is not measured or reported.
- **Unbounded CI resource usage**: No timeout on CI jobs, no concurrency limits, no matrix exclusion for known-incompatible combinations.

## Verification / Exit Criteria

Before returning results, verify:

1. **Pipeline file exists**: At least one CI configuration file is present in the repository.
2. **Test step present**: The CI pipeline includes at least one step that runs the project's test suite.
3. **Environment coverage**: If `technology-stack.md` declares multiple runtimes or OS targets, the CI matrix covers them.
4. **Scope alignment**: Files in `scope.json` are within the build/test coverage of the CI pipeline.
5. **Lockfile committed**: A dependency lockfile exists and is tracked in version control.

### Prerequisite checks

1. If no CI configuration files are found, emit:
   `"Warning: No CI pipeline configuration detected. CI/CD guidance will be general-purpose only."`
   and continue (non-blocking).
2. If `$FEATURE_DIR/scope.json` is missing, emit:
   `"Warning: scope.json missing -- cannot verify CI coverage for changed files."`
   and continue (non-blocking).

### Guidance domains

**1. Quality gate pipelines**
- Pipeline should enforce: lint, type-check, unit test, integration test (if applicable), security scan.
- Gates should be ordered by speed: fast checks first (lint, format), slow checks last (E2E, performance).
- Failed gates must block merge -- advisory-only pipelines provide false confidence.
- Every gate must produce a clear pass/fail signal (exit code, check annotation, status badge).

**2. Test matrix configuration**
- Matrix dimensions: OS (Linux, macOS, Windows as applicable), runtime version (Python 3.11+, Node 18/20, Go 1.21+), database version (if applicable).
- Exclude known-incompatible combinations explicitly rather than letting them fail.
- Parallelize independent test suites across matrix entries.
- Include both minimum supported and latest versions to catch compatibility regressions.

**3. Deployment automation**
- Deployment must be triggered by CI, not by manual commands on developer machines.
- Environment promotion: staging must pass before production deploy is allowed.
- Deployment must be idempotent -- running the same deploy twice produces the same result.
- Rollback path must be documented and tested (not just "revert the commit").

**4. Environment parity**
- Development, CI, staging, and production environments must use the same dependency versions.
- Docker images used in CI should match production base images.
- Environment-specific configuration must be externalized (env vars, config files), not branched in code.
- Database migrations must be tested in CI against a database instance, not skipped.

**5. Build reproducibility**
- Lockfiles must be committed and used in CI (`--frozen-lockfile`, `--locked`, `pip install -r requirements.txt`).
- Pinned base images in Dockerfiles (use digest, not `latest` tag).
- Build artifacts must be deterministic given the same inputs (no timestamps in output, no random ordering).
- Cache invalidation must be intentional -- stale caches cause phantom successes.

**6. Artifact management**
- Build artifacts (binaries, Docker images, packages) should be versioned and stored in a registry.
- Artifacts must be traceable to the exact commit that produced them (embed commit SHA in artifact metadata).
- Retention policies must be defined (do not accumulate artifacts indefinitely).
- Artifacts used in deployment must come from CI, not from local builds.

### Output format

For each finding:
```
[SEVERITY] Domain: <domain>
Finding: <description>
Recommendation: <specific action>
```

Severities: HIGH | MEDIUM | LOW

Return in command response only:
- `CI_CD_REVIEW: PASS | NEEDS_ATTENTION`
- `Findings` (grouped by domain, severity-tagged)
- `Coverage Notes` (pipeline presence, matrix coverage, missing-context impacts)

### Gate note

This skill performs analysis only. It does not modify files, trigger pipelines, or enforce gates. The calling command (`/gbm.push`) decides how to act on the findings.

### Discovery rules

- Never fabricate findings. Every claim must reference a specific file or configuration.
- Mark uncertain claims as `[INFERRED]` with rationale.
- Do not create, update, or delete files as part of this skill.
