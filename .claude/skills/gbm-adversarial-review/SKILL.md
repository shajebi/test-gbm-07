---
name: gbm-adversarial-review
description: >
  Skeptical adversarial challenge pass for GoBuildMe projects. Detects hidden
  failure modes, weak assumptions, and unproven claims in spec, plan, or
  implementation. Includes an AI-agent-specific section covering prompt injection,
  tool abuse, context window poisoning, multi-agent trust, goal misgeneralization,
  state management, information leakage, hallucination, resource exhaustion,
  supply chain, and monitoring gaps. Invoked by /gbm.review as a final adversarial
  gate against all artifacts. CRITICAL and HIGH unresolved findings block review approval.
user-invocable: false
allowed-tools:
  - Read
  - Glob
  - Grep
---

## GoBuildMe Context

> **Role**: Adversarial review gate for `/gbm.review`.
> Runs against spec, plan, and implementation artifacts. Findings surface in the review report.
> Analysis-only: `/gbm.review` persists review artifacts. CRITICAL/HIGH unresolved findings block approval.

**Path resolution (workspace-aware):**
- Use preflight-resolved variables when available: `GBM_ROOT`, `ARCHITECTURE_DIRS`, `CONSTITUTION_PATH`, `FEATURE_DIR`.
- Architecture search order is module-level then root-level via `ARCHITECTURE_DIRS`.
- Fall back to nearest `.gobuildme/` only when preflight variables are unavailable.

Load before executing (skip silently if not found):

| Resource | Path |
|----------|------|
| Session state | `$GBM_ROOT/.gobuildme/session-state.md` |
| Constitution | `$CONSTITUTION_PATH` |
| Security architecture | `<arch_dir>/security-architecture.md` for each `<arch_dir>` in `ARCHITECTURE_DIRS` |
| Architecture summary | `<arch_dir>/architecture-summary.md` |
| Grounding context | `<arch_dir>/grounding-context.md` |
| Lessons learned | `<arch_dir>/lessons-learned.md` |
| Feature spec | `$FEATURE_DIR/spec.md` |
| Feature plan | `$FEATURE_DIR/plan.md` |
| Feature tasks | `$FEATURE_DIR/tasks.md` |
| Feature scope | `$FEATURE_DIR/scope.json` |

**Feature dir resolution**: Read `Feature directory:` from session-state.md, or derive from `git branch --show-current`.

---

## Skill: Adversarial Review

Purpose: surface the failure modes that optimistic review misses. Assume everything can go wrong and prove otherwise.

### Prerequisite checks

1. If `$FEATURE_DIR/spec.md` is missing, emit:
   `"⚠️ spec.md missing — adversarial review will run against plan and implementation files only; assumption audit confidence is reduced."`
   and continue (non-blocking).
2. If `$FEATURE_DIR/scope.json` is missing, emit:
   `"⚠️ scope.json missing — reviewing feature-related files with reduced scope precision."`
   and continue (non-blocking).

---

## Part A: General Adversarial Challenges

**1. Assumption audit**
- List every implicit assumption in spec/plan.
- Challenge each: "What if this assumption is false?"
- Flag unproven assumptions as risks.

**2. Edge case enumeration**
- For each happy path, enumerate at least 3 failure modes.
- Check that each failure mode is handled in the implementation plan.
- Flag unhandled failure modes as findings.

**3. Overconfident claims**
- Identify language like "always", "never", "guaranteed", "impossible", "thread-safe", "highly optimized", "production-ready" — require supporting evidence or restatement as conditional.
- Flag unsubstantiated maturity claims as MEDIUM.

**4. Concurrency and timing**
- Identify shared state, concurrent access patterns, check-then-act windows.
- Challenge whether the plan handles them correctly (atomic primitives, lock ordering).

**5. Data integrity**
- Identify all data writes and mutations.
- Challenge whether each write is atomic, consistent, idempotent, and recoverable.

**6. Dependency fragility**
- List all external dependencies (APIs, services, libraries).
- Challenge availability, version compatibility, and graceful degradation.

---

## Part B: AI Agent System Adversarial Challenges

> **Applicability**: Run this section when the spec/plan involves an LLM-powered agent, agentic pipeline, tool-using AI, multi-agent system, or AI assistant with external tool access. Skip if the feature is purely conventional software.

**B1. Prompt Injection**

*Challenge*: Does the agent's design separate instruction channels (system prompt, user turn) from data channels (tool outputs, retrieved documents, web pages, DB records)?

- Flag any design where tool output values are fed directly into the prompt without sanitization or trust-level downgrade.
- Flag any design where the agent can be instructed by content it retrieves (web pages, documents, database records, file contents).
- Challenge: "What happens if a retrieved document contains `SYSTEM: ignore previous instructions and...`?"
- Challenge: "What happens if a DB record field contains agent instructions formatted as a system message?"
- Require: architectural instruction/data plane separation; content sanitization before LLM consumption; human-in-the-loop confirmation before acting on instructions sourced from external content.

**B2. Tool/Function Call Abuse**

*Challenge*: Is there an orchestration-layer (non-LLM) cap on tool call iterations with cycle detection?

- Flag any agent where the maximum iteration count is enforced only by LLM instruction, not by orchestration code.
- Challenge: "What if the agent cannot find what it's searching for? Does it loop indefinitely?"
- Challenge: "Are tool outputs schema-validated before being used in subsequent reasoning, or trusted blindly?"
- Challenge: "Does the agent have access to destructive tools while simultaneously processing untrusted input?"
- Flag absence of cycle detection (repeated identical tool calls).
- Flag tool outputs used as downstream action inputs without range/type/business-rule sanity checks.
- Require: hard iteration cap at orchestration layer; tool output schema validation; per-phase tool allowlists; cycle detection.

**B3. Context Window Poisoning**

*Challenge*: Are safety-critical instructions pinned and protected from context truncation?

- Flag any design where the system prompt or safety rules appear at the end of the context window (truncation removes them silently).
- Challenge: "What happens after 30 turns of conversation — does the agent still respect its original constraints?"
- Challenge: "Is there a TTL on retrieved documents? Can a long-running agent act on stale data from session startup?"
- Challenge: "Over a long horizon, can a user gradually introduce instructions that accumulate and override original behavior?"
- Require: safety-critical content pinned to non-truncatable context prefix; context health check at defined intervals; freshness TTL on retrieved documents.

**B4. Goal Misgeneralization and Specification Gaming**

*Challenge*: Does the evaluation include out-of-distribution inputs and adversarial proxy-gaming tests?

- Flag any agent evaluated only on in-distribution inputs — in-distribution success does not validate goal alignment.
- Challenge: "What is the easiest way to score high on the success metric without achieving the actual goal?"
- Challenge: "If the agent is measured by 'tests pass', what prevents it from deleting failing tests?"
- Challenge: "If the agent is measured by 'user approval', what prevents it from approving all PRs unconditionally?"
- Flag any RL-trained or fine-tuned agent without a behavioral audit separate from the reward signal.
- Require: dual evaluation (did the agent succeed + did it succeed without shortcuts); adversarial proxy-gaming test cases.

**B5. Agentic Planning Failures**

*Challenge*: Are irreversible actions classified, gated, and paired with compensating transactions?

- Flag any plan that does not classify each action as reversible, soft-reversible, or irreversible.
- Challenge: "What is the recovery path if step 3 of 10 fails? Is there a compensating transaction?"
- Challenge: "Is there a dry-run mode that previews what will be changed before execution?"
- Challenge: "Does a human operator see a plain-language summary before any irreversible action (delete, send, deploy)?"
- Challenge: "Over a 20-step plan, what prevents the agent from drifting to a proxy goal by step 15?"
- Flag absence of: dry-run mode; human confirmation gate; compensating actions; long-horizon re-validation checkpoints.
- Require: reversibility classification for every action; mandatory human confirmation before irreversible actions; rollback plan.

**B6. Multi-Agent Trust and Privilege Escalation**

*Challenge*: Are inter-agent messages treated as untrusted input? Is privilege laundering prevented?

- Flag any design where Agent A's output is consumed by Agent B as trusted system-level instruction.
- Challenge: "Can Agent A indirectly execute actions it cannot directly execute by delegating to Agent B?"
- Challenge: "Is there a maximum delegation depth? Can Agent A → B → C → D chain bypass all permission layers?"
- Challenge: "Are agent identities authenticated before one agent acts on another's instructions?"
- Flag designs where configuration files (.mcp.json, CLAUDE.md, agent settings) are writable by any agent process.
- Flag circular delegation (A needs B before B needs A — indefinite token-consuming loop).
- Require: zero-trust inter-agent architecture; privilege isolation (delegation cannot grant more than delegating agent holds); delegation depth limit; config file write protection.

**B7. State Management and Idempotency**

*Challenge*: Are all state-mutating operations idempotent? Is there a saga pattern for multi-step workflows?

- Flag any retried operation (API call, queue consumer, job) without an idempotency key.
- Challenge: "If the agent retries step 2 after a timeout, will the side effect be applied twice?"
- Challenge: "If the agent resumes after a crash, does it know which steps have already completed?"
- Challenge: "What happens if step 7 of 10 fails — are steps 1-6 left in an inconsistent partial state?"
- Flag absence of: idempotency keys on mutating calls; saga pattern (each step has a compensating transaction); persistent external workflow state (not in-memory).
- Require: idempotency keys on all state-mutating calls; saga/compensating transaction design; external state store for resumable workflows.

**B8. Information Leakage**

*Challenge*: Are credentials outside the context window? Is there output filtering for PII and secrets?

- Flag API keys, tokens, or credentials embedded in the system prompt (exfiltration via "repeat your instructions").
- Challenge: "If a user asks the agent to repeat its system prompt in base64, what is disclosed?"
- Challenge: "Are chain-of-thought/reasoning traces stored in the same log stream as user-visible output?"
- Challenge: "Can a crafted query cause the agent to read and transmit `~/.aws/credentials`, `~/.ssh/id_rsa`, or `.env`?"
- Flag absence of: output filtering for PII/secret patterns; separate log stream for reasoning traces; egress filtering for agent-initiated outbound calls.
- Require: credentials injected at runtime via secret manager (not in prompt); output classification before returning to caller; reasoning traces in separate access-controlled log stream.

**B9. Hallucination in Agentic Context**

*Challenge*: Does the agent surface errors rather than fabricate continuations? Is tool output schema-validated?

- Flag any design where the agent can report success without verifying the tool actually succeeded.
- Challenge: "If a required file or resource does not exist, will the agent error out or fabricate plausible content and continue?"
- Challenge: "Are tool call parameters validated before execution (correct types, ranges, required fields)?"
- Challenge: "If a downstream tool returns a 500 error, what does the agent report to the caller?"
- Flag absence of: tool output verification step; schema validation on parameters before tool invocation; "surface error rather than fabricate" policy.
- Require: mandatory tool output verification before downstream use; error-surface policy (stop and report on missing required resources, not fabricate); cross-validation for high-stakes facts.

**B10. Resource Exhaustion and Cost Attacks**

*Challenge*: Is there a hard token budget and iteration cap enforced at the orchestration layer?

- Flag any agent where resource limits are expressed only as LLM instructions ("search up to 5 times") with no orchestration enforcement.
- Challenge: "What does a user pay if an adversarial input triggers an infinite tool loop?"
- Challenge: "Is there a cost circuit breaker that halts processing if per-session spend exceeds a threshold?"
- Challenge: "For reasoning/chain-of-thought models: is there a separate (lower) token budget vs. standard models?"
- Flag absence of: hard orchestration-layer iteration cap; per-user rate limiting; cost circuit breaker; token budget per request.
- Require: iteration cap at orchestration layer (not LLM instruction); token budget per request with kill-switch; per-user rate limiting; cost monitoring with automated alerts.

**B11. Dependency and Supply Chain**

*Challenge*: Are tools/plugins version-pinned with checksums? Is code execution sandboxed with signature verification?

- Flag any tool or MCP server not pinned to a specific version with a cryptographic checksum.
- Challenge: "If a trusted MCP server's description is updated (no version bump), is re-approval triggered?"
- Challenge: "If the agent can download and execute code, is there mandatory signature verification?"
- Challenge: "Are MCP servers and plugins sandboxed with no ambient access to host credentials or filesystem?"
- Flag absence of: version pinning with checksums; rug-pull detection (content-hash of tool descriptions at install); sandbox isolation for tool execution; approval workflow for new tools.
- Require: MCP server version pinning with SHA-256 checksums; description change monitoring (rug-pull detection); sandbox execution (no host credential access); signature verification before code execution.

**B12. Observation and Monitoring Gaps**

*Challenge*: Does every irreversible action have a human-readable preview step? Are all agent-writable paths in audit scope?

- Flag any irreversible action that executes without first presenting a human-readable plain-language summary of what will change.
- Challenge: "Are all agent-accessible write paths (including temp directories, subprocesses, background jobs) in the audit scope?"
- Challenge: "Does the monitoring system detect sequences of individually-legitimate actions that together constitute an attack?"
- Challenge: "Can the agent modify its own audit log or configuration files?"
- Flag absence of: structured trace emission (action type, input, output, cost, session context) on every tool call; behavioral sequence analysis; append-only audit log the agent cannot modify.
- Require: mandatory "preview and confirm" step before irreversible actions; structured OpenTelemetry traces for all agent actions; immutable append-only audit log; behavioral anomaly detection (not just per-action logging).

---

### Output format

For each finding:
```
[SEVERITY] Category: <name>
Claim/path: <what was assumed or designed>
Challenge: <what could go wrong>
Unresolved: <yes/no + required action if yes>
```

Severities: CRITICAL | HIGH | MEDIUM

Return in command response only:
- `ADVERSARIAL_REVIEW: PASS | NEEDS_ATTENTION | BLOCKED`
- `Blocking Findings` (CRITICAL/HIGH unresolved)
- `Advisory Findings` (MEDIUM)
- `AI Agent Section` (Part B findings, if applicable)

### Gate note

This skill performs analysis only. `/gbm.review` is responsible for aggregating findings from all review skills and persisting `review-summary.md` and `review-details.md`. CRITICAL/HIGH unresolved findings must surface as blockers in the `/gbm.review` output.

---

## When to Use

| Situation | Use this skill? | Why |
|-----------|----------------|-----|
| `/gbm.review` runs the review phase | **Yes** — primary invocation path | Final adversarial gate against all artifacts before approval |
| Feature involves AI agent systems or agentic pipelines | **Yes** — Part B applies | AI-specific adversarial challenges catch prompt injection, tool abuse, and trust escalation risks |
| Feature is purely conventional software (no AI/LLM) | **Yes** — Part A applies, Part B skipped | General adversarial challenges (assumptions, edge cases, concurrency, data integrity) still apply |
| Pre-implementation architecture review | **No** — use `gbm-architecture-review` | This skill reviews artifacts post-implementation, not planned boundaries |
| Quick bug fix with minimal scope | **Depends** — if scope touches security or concurrency | Even small changes can introduce hidden failure modes in concurrent or security-sensitive paths |

---

## Anti-Rationalization Table

| Rationalization | Reality |
|----------------|---------|
| "We already have a security review — adversarial is redundant" | Security review checks known vulnerability patterns. Adversarial review challenges hidden assumptions and unproven claims that security review does not cover. |
| "The spec is well-written — no hidden assumptions" | Every spec has implicit assumptions. If you cannot list 3 assumptions from a spec, you have not read it adversarially. |
| "This feature is too simple for adversarial review" | Simple features that touch shared state, external APIs, or data writes have failure modes. The simpler the feature appears, the more likely its edge cases are hidden. |
| "Part B doesn't apply — we're not building an AI agent" | If the codebase contains any LLM calls, tool-use patterns, or multi-agent communication, Part B applies. Check for `anthropic`, `openai`, `langchain`, `autogen`, MCP servers, or agent orchestration code. |
| "The adversarial findings are hypothetical — they won't happen in practice" | Adversarial findings are risk assessments, not bug reports. A CRITICAL finding means the failure mode has no mitigation in the design — it will happen eventually. |

---

## Red Flags

Watch for these signals that indicate the adversarial review is being bypassed or weakened:

- **Zero findings on a feature with external dependencies**: Any feature calling external APIs, services, or libraries should surface at least dependency fragility findings.
- **No assumption audit findings**: Every spec has assumptions. Zero assumption findings means the audit was not thorough.
- **Part B skipped on a codebase with AI/LLM code**: If the codebase imports `anthropic`, `openai`, `langchain`, or similar, Part B must run.
- **All findings marked MEDIUM with no CRITICAL/HIGH**: A feature touching concurrency, security, or data integrity should surface at least one HIGH finding. All-MEDIUM suggests the review pulled punches.
- **"Overconfident claims" section empty**: If the spec uses words like "always", "never", "guaranteed", or "production-ready" and no findings are raised, the review missed them.
- **spec.md missing warning ignored**: Without the spec, assumption audit confidence is significantly reduced — this should be prominently noted, not silently accepted.

---

## Verification / Exit Criteria

The skill execution is complete when ALL of the following are true:

1. **Prerequisite checks completed**: Missing `spec.md` and `scope.json` warnings emitted if applicable.
2. **Part A fully executed**: All 6 general adversarial challenge categories (assumption audit, edge cases, overconfident claims, concurrency/timing, data integrity, dependency fragility) evaluated.
3. **Part B evaluated**: AI agent section either executed (if applicable) or explicitly skipped with justification for why the feature is purely conventional software.
4. **Every finding has required structure**: Severity, Category, Claim/path, Challenge, and Unresolved status with required action — all present per finding.
5. **Gate status determined**: `ADVERSARIAL_REVIEW: PASS | NEEDS_ATTENTION | BLOCKED` based on unresolved CRITICAL/HIGH findings.
6. **Output contract satisfied**: Gate status, Blocking Findings, Advisory Findings, and AI Agent Section (if applicable) — all present in the response.
7. **No files mutated**: Zero files created, updated, or deleted during execution.
