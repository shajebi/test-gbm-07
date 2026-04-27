---
name: gbm-git-workflow
description: >
  Reference guidance for trunk-based development, atomic commits, meaningful
  commit messages, and feature branch hygiene. Classification: reference.
  Loaded during /gbm.implement and /gbm.push to enforce git discipline.
  One logical change per commit. Never commit generated files with source
  changes. Non-mutating: does not create, update, or delete files.
user-invocable: false
allowed-tools:
  - Read
  - Glob
  - Grep
---

## GoBuildMe Context

> **Role**: Reference guide for git workflow discipline during implement and push.
> Provides trunk-based development patterns and commit hygiene rules.
> Classification: **reference** -- a discipline guide, not a git automation tool.

**Path resolution (workspace-aware):**
- Use preflight-resolved variables when available: `GBM_ROOT`, `ARCHITECTURE_DIRS`, `CONSTITUTION_PATH`, `FEATURE_DIR`.
- Fall back to nearest `.gobuildme/` only when preflight variables are unavailable.

Load before executing (skip silently if not found):

| Resource | Path |
|----------|------|
| Constitution | `$CONSTITUTION_PATH` |
| Grounding context | `<arch_dir>/grounding-context.md` |
| Feature scope | `$FEATURE_DIR/scope.json` |
| Feature plan | `$FEATURE_DIR/plan.md` |

---

## Skill: Git Workflow Guidance

Purpose: Enforce disciplined git practices so that commits are atomic, meaningful, and reviewable, and branches stay short-lived and clean.

### Trunk-Based Development

- **Main branch is always deployable.** Every commit to main must pass all gates.
- **Feature branches are short-lived.** Days, not weeks. Long-lived branches accumulate merge conflicts and drift from main.
- **Merge frequently from main.** Rebase or merge main into the feature branch at least daily to minimize divergence.
- **Delete branches after merge.** Merged branches serve no purpose. Delete them immediately.

### Atomic Commits

Each commit must represent exactly one logical change:

- **One concern per commit**: A bug fix is one commit. A refactoring is a separate commit. A feature addition is a separate commit. Never mix them.
- **Tests with code**: Tests for a change belong in the same commit as the code they test. Tests should never be committed separately from the code they verify.
- **Generated files separate**: Never commit generated files (`.genreleases/`, compiled output, bundled assets) in the same commit as source changes. Run `make package` and commit the generated output in a dedicated follow-up commit.
- **Configuration with code**: Config changes that support a code change belong in the same commit. Standalone config changes get their own commit.
- **Migrations with schema**: Database migrations belong with the code that requires them, not in a separate commit.

### Commit Message Format

```
<type>: <concise description of what changed>

<optional body explaining why, not what>

<optional footer with references>
```

**Types**: `feat`, `fix`, `refactor`, `test`, `docs`, `style`, `chore`, `perf`, `ci`, `build`

**Rules**:
- Subject line: imperative mood, lowercase, no period, under 72 characters.
- Body: Explain **why** the change was made, not what. The diff shows what.
- Reference issues, specs, or plan items when applicable.
- Never use generic messages: "fix bug", "update code", "misc changes", "WIP".

**Examples**:

Good:
```
feat: add retry logic to API client for transient failures

The upstream service returns 503 during deployments. Exponential backoff
with jitter prevents thundering herd on recovery.

Ref: spec.md AC-3
```

Bad:
```
updated api client
```

### Feature Branch Hygiene

- **Branch naming**: `<type>/<short-description>` (e.g., `feat/retry-api-client`, `fix/null-pointer-auth`).
- **No force-pushing shared branches**: Force-push only on personal branches that no one else has pulled.
- **Squash with care**: When squashing, ensure the final commit message captures all logical changes. Do not squash a feature + refactor + fix into one opaque commit.
- **Clean up before PR**: Remove debugging statements, temporary comments, and `console.log`/`print` statements before pushing for review.

### Scope Alignment

- Commits must stay within the scope defined by `scope.json`. Files outside scope require explicit justification.
- If a commit touches files outside the feature scope, it likely belongs in a separate PR.
- Cross-cutting changes (formatting, linting, dependency updates) belong in dedicated PRs, not mixed with feature work.

### GoBuildMe-Specific Rules

- **Source vs. generated**: Changes to `templates/`, `scripts/`, `docs/`, or `.gobuildme/` require `make package` and a separate commit for the generated `.genreleases/` output.
- **Cross-platform parity**: Bash script changes must have corresponding PowerShell script changes in the same commit.
- **Version bumps**: Version updates in `pyproject.toml` and CHANGELOG.md changes belong in the same commit.
- **Test coverage**: New code must include tests in the same commit. Do not defer test writing to a follow-up.

---

## When to Use

- During `/gbm.implement` when preparing commits for review.
- During `/gbm.push` when finalizing the commit history.
- When reviewing commit history for cleanliness before creating a PR.
- When the push gate rejects due to scope violations or mixed concerns in commits.

## Anti-Rationalization Table

| Temptation | Why it fails |
|------------|-------------|
| "I will split the commits later" | Later never comes. Commit atomically from the start. |
| "One big commit is easier to review" | Reviewers cannot distinguish intentional changes from incidental ones in a large diff. |
| "WIP commits are fine on feature branches" | WIP commits obscure the logical progression. Interactive rebase before PR if needed. |
| "Generated files change anyway, commit them together" | Mixed source+generated commits make `git bisect` unreliable and diffs unreadable. |
| "The commit message does not matter much" | Commit messages are the primary documentation for future maintainers debugging regressions. |
| "Force-push to clean up history" | Force-push on shared branches destroys others' local state. Coordinate first. |

## Red Flags

- Commits that mix unrelated changes (feature + formatting + dependency update).
- Generic commit messages ("fix", "update", "changes", "WIP").
- Generated files committed alongside source changes.
- Feature branches older than one week without rebase from main.
- Force-push on branches with multiple contributors.
- Commits that touch files outside `scope.json` without justification.

## Verification / Exit Criteria

This is a reference skill. There is no completion gate or verification matrix entry. The skill has served its purpose when:

1. Each commit in the feature branch represents exactly one logical change.
2. Commit messages follow the format and explain why, not what.
3. Generated files are committed separately from source changes.
4. The branch is up to date with main and ready for review.

## Non-Mutation Contract

Do not create, update, or delete files as part of this skill.

Git workflow guidance only. When git operations are needed, they are performed by the agent operating under `/gbm.implement` or `/gbm.push`, not by this skill directly.
