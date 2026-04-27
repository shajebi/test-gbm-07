# Feature Decisions

> **Purpose**: Record design decisions for this feature before and during spec/plan work.
> **Load order**: constitution → decisions (here) → project-context → architecture → feature artifacts.
> **Rules**:
> - `status: locked` decisions are hard constraints — downstream spec/plan/implement/review must not violate them.
> - `status: resolved` records capture decisions made during clarify/specify/plan.
> - `status: deferred` records are open questions that must be resolved before the phase that depends on them.
> - Agent-made or `answerability: context_answerable` decisions must record the alternatives considered, evidence used, confidence, and a revisit trigger.
> **Created by**: `/gbm.request` (initial lock-in), `/gbm.clarify`, `/gbm.specify`, `/gbm.plan`.

Feature: $FEATURE_SLUG
Created: <timestamp>

---

## Canonical Record Format

```markdown
## Decision: <short title>
status: locked|resolved|deferred
decision: <selected option or pending question>
rationale: <why>
owner: user|agent
phase: request|clarify|specify|plan
answerability: context_answerable|user_required
supersedes: <earlier decision title or locked_at timestamp when this replaces a prior choice>
options_considered: <short list of viable options considered>
evidence: <paths, URLs, tests, memory entries, or artifact names that grounded the choice>
confidence: high|medium|low
follow_up: <next action if applicable>
revisit_when: <trigger that would reopen this choice>
constraint: <hard constraint on downstream phases; required when status=locked>
locked_at: <ISO-8601 timestamp when status=locked>
```

---

## Decision: Use uv for Python dependency management
status: locked
decision: Use uv for dependency installation, lockfiles, and command execution
rationale: Align with project preference and keep Python toolchain consistent
owner: user
phase: request
answerability: user_required
options_considered: Use uv | Use pip-tools | Use poetry
evidence: User instruction in /gbm.request; existing repo tooling docs
confidence: high
follow_up: Reflect in spec constraints, plan commands, implementation docs, and review checks
revisit_when: Only if the user explicitly reopens the Python toolchain choice
constraint: Do not introduce pip or poetry as the primary workflow
locked_at: <ISO-8601>

## Decision: Clarification round 2 API pagination choice
status: resolved
decision: Cursor pagination on list endpoints
rationale: Better stability for frequently changing datasets
owner: user
phase: clarify
answerability: user_required
options_considered: Cursor pagination | Offset pagination
evidence: User clarification; changing dataset requirement in request.md
confidence: high
follow_up: Add explicit acceptance criteria and endpoint contract details to spec.md
revisit_when: Revisit if downstream consumers require numbered pages for compatibility

## Decision: Cache invalidation strategy
status: deferred
decision: Choose between TTL-based and event-driven invalidation
rationale: Depends on expected write volume and existing event bus maturity
owner: user
phase: plan
answerability: user_required
options_considered: TTL-based invalidation | Event-driven invalidation
evidence: Current write-volume expectation is still unclear in request.md/spec.md
confidence: low
follow_up: Resolve before finalizing rollout and observability sections in plan.md
revisit_when: Revisit once expected write volume and event-bus constraints are known
