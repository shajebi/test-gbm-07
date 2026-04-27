# Runtime Contract

Current runtime contract for `memex` memory and the shared `memex` service.

## Deployment Shape

Primary production shape:
- shared **Postgres-backed** memory service
- consumed over **HTTP API** or **MCP**

## Access Methods

| Method | When to use |
|---|---|
| HTTP API (`/healthz`, `/v1/memory/...`) | shared services, adapters, automation, remote agents |
| MCP (`/mcp`) | Claude Code, Cursor, Codex, IDE/editor agents |

Rule: agents should use the API or remote MCP surfaces, not internal TypeScript modules or a local CLI in client repos.

## Connector Validation

Current live-connector validation bar:
- Claude live suite proves governed-memory retrieval over MCP
- Claude live suite proves capture-observation write-back over MCP
- Cursor live suite proves the same behaviors when `cursor-agent` already has an authenticated session

If `cursor-agent status` is not logged in, the live Cursor suite should skip cleanly rather than be reported as a product failure.

## Runtime Shape

- remote MCP uses the same shared bearer-token auth and project header as the HTTP API
- target repos should depend on `MEMEX_API_BASE_URL` plus token/project wiring, not a local Postgres URL
- if neither a usable API base URL nor remote MCP config is available, memory stays disabled

## Repo Bootstrap

Use the shared API bootstrap route:

```bash
curl -fsS \
  -H "Authorization: Bearer ${MEMEX_API_TOKEN}" \
  -H "Content-Type: application/json" \
  -X POST "${MEMEX_API_BASE_URL}/v1/memory/bootstrap" \
  -d '{"project":"memex"}'
```

That route manages repo-local onboarding files for Cursor and Claude:
- `.env`
- `.cursor/mcp.json`
- `.mcp.json`
- `.cursor/rules/memex.mdc`
- `.claude/settings.json`
- `.claude/hooks/memex-capture.sh`
- `.claude/generated/memex.md`
- optional managed `CLAUDE.md` and `MEMORY.md` project-memory blocks

It is a connection/capture bootstrap with managed `CLAUDE.md` and `MEMORY.md` sync, not a bidirectional Claude-native memory import flow.
The generated Claude hook script posts raw hook payloads to
`POST /v1/memory/hooks/claude` over `curl`, so target repos do not need a local
`memex` install for capture.
When `MEMEX_API_BASE_URL` is configured, Cursor and Claude also use the
shared remote MCP endpoint at `/mcp` instead of spawning a local process.
In project-scoped principal mode, that remote MCP path is enforced at both the
transport and tool-execution layers, so a connector cannot authenticate for one
project and then operate on another. Principal policies can also be scoped by
organization, tribe, squad, repo, and path, and tenant-aware plus repo-aware
writes now reject foreign capture/evidence entities by ID instead of trusting
the caller’s filters. When a principal has exactly one allowed organization,
tribe, or squad, API/MCP calls auto-fill it; when multiple are allowed, the
caller must choose the tenant explicitly. Principal policies can
also be narrower than simple read-only:
- governed-read only for exact governed retrieval
- governed-read plus evidence-read for mixed profile/orientation retrieval
- evidence-write only for hook/capture/evidence flows
- evidence-write plus governed-write for lesson promotion or other reviewed governed writes
- principals can also be time-bounded with `notBefore` and `expiresAt`
- principal-policy config can also store `tokenSha256` instead of raw bearer material
- path scope can be global (`pathPrefixes`) or repo-specific (`repoPathPrefixes`) when one principal spans multiple repos

## Two-Plane Model

### Governed Plane

Canonical private knowledge:
- memory entries
- lifecycle/history
- retrieval manifests
- validity review

Characteristics:
- enforcement-aware
- scope-aware
- review-gated promotion from lesson candidates
- used for rules, conventions, anti-patterns, reviewer focus, escalation precedents, operational heuristics

### Evidence Plane

Operational evidence and learning inputs:
- capture sessions
- observations
- evidence bundles
- retrieval feedback
- escalation events
- PR outcomes
- lesson candidates

Characteristics:
- append-heavy
- non-canonical by default
- supports search, audit, lesson generation, and provenance

Rule: automatic capture writes to the evidence plane, never directly to governed memory.
The bridge also suppresses short-window duplicate capture bursts before they create duplicate
evidence writes or duplicate spool files.

## Search and Retrieval

### `search`

Primary query endpoint for targeted recall.

Behavior:
- with `query`: query-driven search
- API can do keyword, semantic, or hybrid
- MCP `memory_search` currently defaults to **keyword-first search** and supports an explicit `query`
- `search-preview` supports `detailLevel=compact|expanded`
- expanded preview adds a larger preview plus explicit `whyThisMatched` reasons without returning the full record payload
- after search, agents should call `get` before acting on a record

### `profile`

Primary orientation endpoint for repo, path/file, or recent-run-focused recall.

Behavior:
- combines governed memory, context, intake, evidence, recent escalations, recent PR outcomes, and lesson candidates
- accepts `repo`, `focusPaths`, `runIds`, and `captureSessionIds` to narrow orientation to one repo or one recent execution context before deeper retrieval
- because `memory_profile` spans both planes, least-privilege principals need both governed-read and evidence-read to use it
- evidence and candidate sections prioritize fresher signals
- repeated evidence from the same run/subject is diversity-penalized so one noisy session does not dominate the bundle
- positive retrieval feedback and stronger candidate review priority now also boost profile ordering for evidence/candidate sections
- evidence bundles now also expose derived learning signals on read (`feedbackSignal`, `feedbackRefs`, `relatedCandidateIds`, `learningPriorityScore`)
- escalation and PR-outcome reads now also expose derived learning signals on read, and PR outcomes can use linked-observation retrieval feedback for review-oriented ordering
- evidence bundle review ordering now applies explicit recency bands plus run/session diversity caps so repeated bundles from one noisy run are deferred behind other relevant runs before review
- the bootstrap bundle can render a generated Markdown companion from this same profile surface and sync managed project-memory handoffs into both `CLAUDE.md` and `MEMORY.md`
- if `memory-bundle.json` includes `provider.shadowComparison`, use it only to explain rollout deltas and cutover readiness (`cutoverStatus`, `cutoverReady`, `cutoverReasons`); do not treat the shadow target as authoritative guidance for the run
- if `context-synthesis.json` includes `rolloutWarnings`, carry those forward as rollout cautions while still grounding execution and policy decisions in the primary memory bundle

### `lookup`

Primary endpoint for “what guidance applies right now?” style retrieval.

Inputs that matter:
- `project`
- `askType`
- `workflowPatternId`
- `executionIntent`
- optional `stageId`
- optional `layers`
- optional `repo`
- optional `maxEntries`

Behavior:
- scope-aware
- stage/layer-aware
- returns retrieval manifest details for audit

## Scope Model

Scope cascades from broad to narrow:

```text
organization -> tribe -> squad -> project -> repo/path
```

Use the narrowest safe scope. Broad scopes (`squad`, `tribe`, `organization`) are high-risk.

## Knowledge Layers

| Layer | Typical use |
|---|---|
| `business` | compliance, finance, legal, policy |
| `product` | PM decisions, routing, requirements |
| `architecture` | contracts, boundaries, technology choices |
| `implementation` | coding conventions, debugging heuristics, reviewer focus |

## Enforcement

- `block`
- `warn`
- `advisory`

Enforcement floor: a broader stronger rule is never downgraded by a narrower weaker one for the same effective rule set.

## Key IDs

Common prefixes in current implementations:
- memory entry: `mem:...`
- context item: `ctxi:...`
- intake item: `inti:...`
- context link: `clnk:...`
- capture session: `caps_...`
- observation: `obs_...`
- evidence bundle: `ebnd_...`
- retrieval feedback: `rfbk_...`
- escalation event: `escl_...`
- PR outcome: `pro_...`
- lesson candidate: `lesson_...`

Lesson generation behavior:
- `lesson_generate` from an evidence bundle may cluster related bundles from the same project/path scope before building one typed candidate
- duplicate rediscovery reinforces the existing candidate (`reinforcementCount`, `lastReinforcedAt`)
- stale unreviewed candidates can auto-reject lazily on read/list/promote; governed memory does not decay this way
- generated/listed candidates may also include `reviewSignals`, `reviewPriorityScore`, `conflictRefs`, and `conflictSummary` to help reviewers spot reinforcement, feedback trends, and possible contradictions with governed memory

Do not hard-code exact IDs when the service can return them. Read the created record back.

## MCP Tool Surface

Current thin MCP surface:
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

Recommended agent patterns:
- retrieval: `memory_search` -> `memory_get`
- orientation: `memory_profile`
- applicable guidance: `memory_lookup`
- lookup audit/explain: `memory_lookup_explain`
- session capture: `capture_session_start` -> `observation_capture` -> `evidence_bundle_add` -> `capture_session_finish`
- learning: `lesson_generate` -> `lesson_review` -> `lesson_promote`
- retrieval feedback: `retrieval_feedback_add` after a manifest-backed retrieval to bias later ranking modestly without bypassing governance; bundle/observation feedback now also enriches later evidence-driven `lesson_generate` output
- API parity:
  - `memory_lookup` -> `POST /v1/memory/lookup`
  - `memory_lookup_explain` -> `POST /v1/memory/lookup-explain`
  - `memory_search` -> `POST /v1/memory/search-preview`, then `GET /v1/memory/entries/{id}`
  - `memory_profile` -> `POST /v1/memory/profile`
  - `memory_validity` -> `GET /v1/memory/validity`
  - write-side evidence and lesson tools -> matching `/v1/memory/...` routes

Server-side ingest redaction is now broader than observations alone. Secret markers are scrubbed on entry, context, intake, evidence-bundle, and lesson-candidate writes as well, so MCP/API callers should not expect raw sensitive strings to persist verbatim.

`memory_search` responses include a `bestMatchId` plus a `nextAction` hint for
exact-recall flows. Follow that directly with `memory_get` instead of looping
through repeated searches or answering from preview metadata.
The preview payload also includes `requiresFollowupGet=true` and a `replyGuard`
reminder. Treat that as a hard contract for exact recall: titles, excerpts, and
match reasons from `memory_search` are discovery metadata, not the final
governed record.

## Coding-Agent Integration Status

- **Claude Code**: rich adapter path exists in addition to MCP
- **Claude Code zero-config capture**: repo bootstrap can install a managed
  hook script that forwards raw hook payloads to `/v1/memory/hooks/claude`
- **Claude Code convenience export**: the bootstrap bundle writes `.claude/generated/memex.md` and syncs repo-local `CLAUDE.md` and `MEMORY.md` project-memory handoffs
- **Codex**: rich adapter path exists in addition to MCP
- **Cursor**: MCP-first today; no richer Cursor capture adapter is shipped yet

Current connector acceptance priority:
- **required**: Claude Code and Cursor
- **deferred hardening**: Codex

## Degraded Behavior

If memory is unavailable:
- report `disabled`, `unconfigured`, or `unavailable`
- continue with repo-local GoBuildMe artifacts only
- do not fabricate memory results
