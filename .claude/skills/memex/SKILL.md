---
name: memex
description: >
  Governed memory retrieval, evidence capture, and disciplined mutation for
  the standalone `memex` service and client repos. Use when an agent needs private
  project/org memory, stage-aware lookup, evidence-plane capture, lesson
  generation, escalation/PR outcome recording, or explicit read/write
  operations over the shared memory API or remote MCP server. Read-first by default;
  only mutate governed memory when the user explicitly asks or a reviewed
  lesson-promotion flow applies.
allowed-tools:
  - Read
  - Grep
  - Glob
  - Bash
user-invocable: true
---

## GoBuildMe Context

> **Role**: Route a coding agent to the right private memory surface without
> confusing governed memory with repo artifacts or raw capture evidence.

**Path resolution (workspace-aware):**
- Use preflight-resolved variables when available: `GBM_ROOT`, `FEATURE_DIR`, `CONSTITUTION_PATH`, `ARCHITECTURE_DIRS`, `WORKSPACE_ROOT`.
- Fall back to nearest `.gobuildme/` only when preflight variables are unavailable.

Load before executing (skip silently if not found):

| Resource | Path |
|----------|------|
| Feature request | `$FEATURE_DIR/request.md` |
| Feature spec | `$FEATURE_DIR/spec.md` |
| Feature plan | `$FEATURE_DIR/plan.md` |
| Feature tasks | `$FEATURE_DIR/tasks.md` |
| Constitution | `$CONSTITUTION_PATH` |
| Architecture summary | `<arch_dir>/architecture-summary.md` |
| Lessons learned | `<arch_dir>/lessons-learned.md` |
| Grounding context | `<arch_dir>/grounding-context.md` |

**Authority and precedence:**
- Current user intent wins over older memory.
- Current repo artifacts win over stale or conflicting memory.
- Governed memory is the private overlay for policies, lessons, anti-patterns, design decisions, architecture constraints, coding conventions, routing signals, and reviewer focus.
- Evidence-plane records are not canonical truth. They support recall, lesson generation, and audit.

## When to Use

Use this skill when the task needs governed memory rather than repo-local artifacts:
- stage-aware lookup for request/specify/plan/implement/review work
- exact recall of a prior lesson, policy, anti-pattern, reviewer focus, or architecture rule
- evidence-plane capture, retrieval feedback, escalation logging, PR-outcome logging, or reviewed lesson promotion
- orientation across repo/org memory where local files are not the authoritative source

Do not use this skill for ordinary repo inspection when the answer is already in `request.md`, `spec.md`, `plan.md`, `tasks.md`, tests, or code.

## Anti-Rationalization Table

| Rationalization | Rebuttal |
|---|---|
| "Search results are enough; I do not need to read the record." | Search is preview metadata only. Fetch the exact record before relying on it. |
| "I can write directly to governed memory because the lesson seems obvious." | Governed memory mutation is explicit and high-bar. Default to evidence-plane capture unless the user asked for a durable write or a reviewed lesson-promotion flow exists. |
| "If memory is unavailable, I can infer what it probably said." | Missing memory is a blocker for memory-backed claims. Fall back to repo artifacts and state that memory was unavailable. |
| "Evidence capture can go straight into durable memory." | Evidence belongs in the evidence plane first. Promotion into governed memory is reviewed, scoped, and explicit. |

## Red Flags

- Acting on `memory_search` output without a follow-up `memory_get`
- Widening retrieval scope beyond manifest-governed namespaces without justification
- Treating evidence-plane observations as canonical project truth
- Writing governed memory without reading existing records and verifying the final write
- Guessing project keys, tenant scope, or auth state instead of discovering them from the live service

## Verification / Exit Criteria

- The chosen plane is explicit: governed read/write versus evidence capture
- Retrieval scope matches manifest/project context or a justified narrower subset
- Exact-recall answers read the record itself, not just preview metadata
- Any mutation uses the narrowest scope and is verified by reading the created/updated record
- When memory is unavailable or unauthorized, the response says so and falls back to local GoBuildMe artifacts only

## Skill: memex

Purpose: use the current `memex` system the way coding agents actually do today:

- **API-first**
- **remote MCP for editor-native integrations**
- **central Postgres-backed service as the primary deployment shape**
- **shared Postgres-backed service as the only supported backend**
- **no local CLI requirement in client repos**

### Product Model

There are **two planes**. Pick the right one before doing anything.

**Governed plane**:
- durable rules and guidance
- entries, history, manifests, reviewer-facing validity
- enforcement semantics: `block`, `warn`, `advisory`
- review-gated lesson promotion into durable memory

**Evidence plane**:
- capture sessions
- observations
- evidence bundles
- retrieval feedback
- escalation events
- PR outcomes
- lesson candidates generated from evidence

Rule: **automatic capture goes to the evidence plane, not directly into governed memory.**

### Access Order

Use the narrowest surface that solves the job:

1. **HTTP API** for services, adapters, shared agent backends, and programmatic workflows
2. **Remote MCP** for editor agents like Claude Code, Cursor, and Codex when the editor already exposes the shared `/mcp` endpoint

For target repos, the intended connector shape is:
- shared HTTP API at `/v1/memory/...`
- shared remote MCP at `/mcp`
- repo-local rules / skills / hook files only
- no local `memex` install required for normal Claude, Cursor, or Codex use

Never import TypeScript memory internals directly to do agent work.
Do not invoke a local `memex` CLI from this skill.

### Runtime Detection

Prefer the shared API health route:

```bash
curl -fsS "${MEMEX_API_BASE_URL:-http://127.0.0.1:8788}/healthz"
```

**Local Docker deployment** (this repo):
- `docker compose up -d` starts Postgres (pgvector) + API on port **8788**
- No auth required in development (`APP_ENV=development`)
- All governed memory entries use `project=_global` with organization/tribe/squad scoping
- To list all entries: `GET /v1/memory/entries?project=_global`
- To filter by scope: add `&organization=`, `&tribe=`, or `&squad=` query params
- The Docker Postgres is on host port **5434** (`postgres://memex:memex@127.0.0.1:5434/memex`)

**Important: project key convention**:
- All entries use `project=_global` — do not guess project keys like `gfm-ai-incubation`
- Scoping is done via `organization`, `tribe`, and `squad` filters, not project keys
- If you don't know the exact squad/tribe name, first list all entries unfiltered (`GET /v1/memory/entries?project=_global`) and inspect the `organization`, `tribe`, and `squad` fields in the response to discover available scopes
- Alternatively, query distinct values: `SELECT DISTINCT organization, tribe, squad FROM memory_records ORDER BY organization, tribe, squad` via the Postgres connection

For a fresh repo-local Claude/Cursor setup, bootstrap through the shared API:

```bash
curl -fsS \
  -H "Authorization: Bearer ${MEMEX_API_TOKEN}" \
  -H "Content-Type: application/json" \
  -X POST "${MEMEX_API_BASE_URL}/v1/memory/bootstrap" \
  -d '{"project":"memex"}'
```

That route returns repo-local `.env`, Cursor MCP/rule files, managed Claude hook files, a repo-local `.mcp.json` for Claude, and managed Claude project-memory handoffs for `CLAUDE.md` and `MEMORY.md`. It is a bootstrap/capture onboarding step, not a bidirectional Claude-native memory import flow.

**Auto-enable behavior**:
- shared remote MCP uses the same `MEMEX_API_BASE_URL` and bearer token as the HTTP API
- target repos should not depend on a local Postgres URL or a local memory binary

Primary central-service setup:

```bash
export MEMEX_API_BASE_URL="https://memory.example.com"
export MEMEX_API_TOKEN="..."
curl -fsS "${MEMEX_API_BASE_URL}/healthz"
```

If health returns `disabled`, `unconfigured`, or `unavailable`, surface the blocker and continue with local GoBuildMe artifacts only. Do not invent memory results.

### Read Workflows

Use this order by default.

**1. Stage-aware retrieval**
- Use `lookup` / `memory_lookup` when the task is tied to a current workflow or execution stage.
- This is the right tool for “what rules/guidance apply right now?”
- Use `memory_lookup_explain` when the task is “why did this lookup select or exclude these records?” and you need the real lookup plan, exclusion reasons, and enforcement-heavy matches before acting.

Inputs that matter:
- `project`
- `askType`
- `workflowPatternId`
- `executionIntent`
- `stageId` and/or `layers`
- `repo`
- `maxEntries`

**2. Query retrieval**
- Use `search` / `memory_search` when you know a phrase, concept, bug pattern, policy name, or token to recall.
- `memory_search` expands common coding shorthand like `k8s -> kubernetes`, `pg -> postgres`, and `auth -> authentication` before ranking.
- `memory_search` now returns `bestMatchId` and a `nextAction` hint so agents can move directly to `memory_get` instead of repeatedly re-searching.
- Treat `memory_search` titles, excerpts, and match reasons as preview metadata only. For exact recall, do not answer until `memory_get` succeeds.
- In exact-recall flows, `memory_search` is only the discovery step that gives you the right ID. It is not enough to justify a final answer on its own.
- API users also have progressive-disclosure preview surfaces via `POST /v1/memory/search-preview`.
- `detailLevel=expanded` is for debugging flows when you need a larger preview plus explicit match reasons before choosing which record to fetch.
- `retrieval_feedback_add` is worth using after a manifest-backed retrieval because accepted/helpful feedback now slightly boosts later ranking for the same memory record, while stale/false-positive feedback slightly lowers it.
- That same feedback is also carried into later evidence-driven `lesson_generate` flows when it targets the evidence bundle or linked observations, so feedback now influences both ranking and reviewable lesson synthesis without bypassing governance.
- Shared-service principals can now also be scoped by organization, tribe, squad, repo, and repo path. Repo-path scope can be either one global `pathPrefixes` list or a repo-specific `repoPathPrefixes` map for multi-repo connectors. Tenant-aware and repo-aware HTTP/MCP flows reject foreign capture/evidence entities by ID instead of trusting caller-supplied filters, auto-fill a single allowed organization/tribe/squad when unambiguous, and require explicit tenant selection when the principal spans multiple values.
- Shared-service principals can also split governed-memory versus evidence-plane access. Use the least-privilege token that still fits the task:
  - governed-read for lookup/search/get/validity
  - governed-read plus evidence-read for `memory_profile`
  - evidence-write for capture and evidence review flows
  - evidence-write plus governed-write for lesson promotion
- Shared-service principals can also be time-bounded with `notBefore` and `expiresAt`. If a connector call fails because the principal is not active yet or has expired, surface that auth issue instead of retrying with broader mutation tools.
- Shared-service principal config can also store `tokenSha256` instead of a raw bearer token. Treat that as an operator hardening detail, not as something agents need to mutate on their own.
- After search, **always** follow with `get` / `memory_get` before acting on the result or composing the answer.
- The direct API equivalent is `POST /v1/memory/search-preview` followed by `GET /v1/memory/entries/{id}`.

**3. Profile retrieval**
- Use `profile` / `memory_profile` when you need compact repo, file, or recent-run-focused orientation before choosing exact records.
- `memory_profile` is the right tool for "what should I know about this repo, this part of the repo, or this recent run?" because it combines governed memory, shared context, recent evidence, recent escalations, recent PR outcomes, and lesson candidates into a token-efficient summary.
- `memory_profile` also accepts `repo`, `focusPaths`, `runIds`, and `captureSessionIds` so agents can narrow that orientation to one repo or one recent execution context before deeper search/get work.
- The evidence and candidate sections now prioritize fresher signals, apply a diversity penalty so one noisy repeated run does not dominate the orientation bundle, and boost evidence/candidates that already have positive retrieval feedback or stronger review priority.
- Evidence bundle list/get surfaces now also expose derived learning signals such as `feedbackSignal`, `feedbackRefs`, `relatedCandidateIds`, and `learningPriorityScore`, and the review queue now applies recency-aware ordering plus run/session diversity caps so one noisy run does not dominate evidence review.
- Escalation and PR-outcome list/get surfaces now also expose derived learning signals and review-oriented ordering. PR outcomes can pick up linked-observation retrieval feedback, and both surfaces can surface related lesson candidates instead of acting like raw chronology only.
- For Claude Code specifically, the bootstrap bundle can materialize a compact generated handoff into `.claude/generated/memex.md` and sync managed project-memory handoffs into both `CLAUDE.md` and `MEMORY.md` for convenience. Treat those files as generated handoffs, not the source of truth.
- The direct API equivalent is `POST /v1/memory/profile`.
- If runtime artifacts include `memory-bundle.json -> provider.shadowComparison`, treat the primary bundle entries as authoritative and treat the shadow diff plus `cutoverStatus` / `cutoverReady` / `cutoverReasons` as rollout telemetry only.
- If `context-synthesis.json` includes `rolloutWarnings`, preserve those warnings in your reasoning and summaries, but do not replace the primary memory guidance with shadow-only results unless a human explicitly asks for rollout analysis.

**4. Audit / explain**
- Use `memory_lookup_explain` for “why did this lookup select or exclude these records?”
- Use history/manifests/validity for “is this stale?” or “what changed?”
- The direct API equivalents are `POST /v1/memory/lookup-explain`, `GET /v1/memory/history`, `GET /v1/memory/manifests`, and `GET /v1/memory/validity`.

### Mutation Rules

**Governed memory mutation is explicit and high-bar.**

Do it only when:
- the user explicitly asks to create/update/deprecate/invalidate/promote durable memory
- or you are executing a reviewed lesson-promotion flow

Before mutating governed memory:
1. Read existing records first
2. Choose the narrowest safe scope
3. Choose the right layer and family
4. Verify write-back by reading the created/updated record

**Evidence-plane mutation is the default for automatic agent learning.**

Use evidence-plane writes when:
- recording agent activity
- preserving run observations
- summarizing a run/task/review
- attaching retrieval feedback
- recording escalations
- recording PR outcomes
- generating lesson candidates from evidence

Server-side ingest now applies secret redaction as a backstop across the main writable surfaces:
- observations
- governed memory entries
- context items
- intake items
- evidence bundles
- lesson candidates

Adapter-side redaction is still expected, but direct API/MCP callers should assume common secret markers will be scrubbed before persistence.

### Scope Guidance

Use the narrowest scope that matches the knowledge:

- `path` for module/file-area specific guidance
- `repo` for repo-wide coding guidance
- `project` for cross-repo initiative or service-family guidance
- `squad`, `tribe`, `organization` only with strong justification

High-risk rule: do not widen to `squad` / `tribe` / `organization` without the user asking or clearly authorizing a broad policy update.

### Layer Guidance

| Layer | Use for |
|---|---|
| `business` | compliance, legal, finance, policy mandates |
| `product` | feature requirements, PM decisions, routing/product constraints |
| `architecture` | contracts, service boundaries, system patterns, technology choices |
| `implementation` | coding conventions, debugging heuristics, test strategies, reviewer focus |

### Coding-Agent MCP Patterns

#### Read path for Cursor / Codex / Claude Code

Use this sequence:

1. `memory_profile` for repo, path/file, or recent-run-focused orientation
2. `memory_search` for a targeted query
3. `memory_get` on the matching ID
4. `memory_lookup` when you need stage-aware applicable guidance rather than free-form recall

For Cursor specifically:
- Cursor is currently **MCP-first**
- ensure the workspace MCP server is approved/enabled
- use the shared Postgres-backed service for real runs
- live Cursor connector validation is intentionally gated on an authenticated `cursor-agent` session; if `cursor-agent status` is not logged in, skip the live Cursor suite instead of treating the environment as a memory failure

For Claude Code specifically:
- the rich adapter path still exists for capture
- repo bootstrap can also install `.claude/settings.json` plus a managed hook
  script that forwards raw Claude hook payloads to `/v1/memory/hooks/claude`
  over `curl`
- that path is designed for shared API use and does not require a local
  `memex` install in the target repo
- if you want a repo-local Markdown handoff, refresh it through the managed bootstrap bundle instead of hand-editing the generated files
- do not edit the generated export by hand if you plan to regenerate it
- the current live Claude connector acceptance bar proves two behaviors against a running API/MCP server: governed-memory retrieval over MCP and capture-observation write-back over MCP

#### Capture path for agent sessions

Use this sequence:

1. `capture_session_start`
2. `observation_capture` for important steps, failures, decisions, and outcomes
3. `evidence_bundle_add` to summarize the run/task/review
4. `retrieval_feedback_add` when guidance helped, was stale, or missed context
5. `capture_session_finish`

#### Evidence -> lesson path

Preferred path:

1. create observations / evidence
2. `lesson_generate` from:
   - `evidenceBundleId`
   - `escalationEventId`
   - `prOutcomeId`
3. `lesson_review` the generated candidate to approve or reject it
4. `lesson_promote` only after approval

If `lesson_generate` rediscovers an equivalent candidate, it returns the existing
candidate with an increased `reinforcementCount` instead of creating another row.
When the source is an evidence bundle, the service also clusters related bundles
from repeated runs before generating the candidate, so review sees one stronger
pattern with combined evidence references.

Unreviewed candidates now decay lazily: stale `captured` items are auto-rejected
on read/list/promote with a review note explaining the elapsed reinforcement window.

Generated/listed candidates can also carry:
- `reviewSignals`
- `reviewPriorityScore`
- `conflictRefs`
- `conflictSummary`

Treat those as reviewer aids, not automatic verdicts.

Use `lesson_capture` only for an explicit manual candidate when you already know the lesson text and want to store a reviewable candidate directly.

### Current MCP Tool Surface

The thin MCP surface currently exposes 20 tools:

- `memory_lookup`
- `memory_lookup_explain`
- `memory_add`
- `memory_update`
- `memory_search`
- `memory_profile`
- `memory_get`
- `memory_deprecate`
- `memory_history`
- `memory_validity`
- `capture_session_start`
- `capture_session_finish`
- `observation_capture`
- `evidence_bundle_add`
- `retrieval_feedback_add`
- `escalation_record`
- `lesson_capture`
- `lesson_generate`
- `lesson_review`
- `lesson_promote`

Read-mostly tools:
- `memory_lookup`
- `memory_lookup_explain`
- `memory_search`
- `memory_profile`
- `memory_get`
- `memory_history`
- `memory_validity`

Evidence-plane write tools:
- `capture_session_start`
- `capture_session_finish`
- `observation_capture`
- `evidence_bundle_add`
- `retrieval_feedback_add`
- `escalation_record`
- `lesson_capture`
- `lesson_generate`
- `lesson_review`

Governed-memory write tools:
- `memory_add`
- `memory_update`
- `memory_deprecate`
- `lesson_promote`

### API Shortcuts

Use the shared API directly:

```bash
BASE="${MEMEX_API_BASE_URL:-http://127.0.0.1:8788}"

# Health
curl -fsS "$BASE/healthz"

# Step 1: Discover available scopes (organizations, tribes, squads)
curl -s "$BASE/v1/memory/entries?project=_global" \
  | jq '[.records[] | {organization, tribe, squad}] | unique'

# Step 2: Filter by scope values found in step 1
curl -s "$BASE/v1/memory/entries?project=_global&squad=<squad-from-step-1>"

# Governed lookup
curl -fsS \
  -H "Content-Type: application/json" \
  -X POST "$BASE/v1/memory/lookup" \
  -d '{"project":"_global","organization":"gofundme","askType":"software_delivery","workflowPatternId":"software_delivery","executionIntent":"auto_execute"}'

# Query search
curl -fsS \
  -H "Content-Type: application/json" \
  -X POST "$BASE/v1/memory/search-preview" \
  -d '{"project":"_global","query":"litellm"}'

# Compact repo or recent-run profile
curl -fsS \
  -H "Content-Type: application/json" \
  -X POST "$BASE/v1/memory/profile" \
  -d '{"project":"_global","focusPaths":["src/payments/retry.ts"]}'

# Evidence-plane capture
curl -fsS \
  -H "Content-Type: application/json" \
  -X POST "$BASE/v1/memory/capture-sessions" \
  -d '{"project":"_global","agentName":"cursor-agent"}'
```

### Output Contract

Return structured text only.

When you read memory, report:
- surface used: API / MCP
- whether the result came from governed memory or evidence
- IDs used
- why the result is relevant

When you mutate governed memory, report:
- route used
- scope
- layer
- affected IDs
- final status
- verification read-back

When you mutate evidence-plane records, report:
- record type
- affected IDs
- whether the write is canonical or only evidence/candidate

Do not create or modify repo files as part of this skill unless the user explicitly asked for file changes outside memory itself.

### References

Read these when needed:

- [Runtime Contract](references/runtime-contract.md) — current planes, IDs, retrieval behavior, MCP expectations
- [API Routes](references/api-routes.md) — HTTP and MCP surfaces for the shared service
- [Lifecycle Guide](references/lifecycle-guide.md) — when to create/update/deprecate governed memory vs capture evidence or promote lessons
