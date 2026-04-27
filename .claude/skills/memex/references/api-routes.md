# API Reference

Current high-value HTTP and MCP routes for the shared `memex` service.

Bootstrap note:
- `POST /v1/memory/bootstrap` is the zero-install bootstrap route for Cursor and Claude
- it writes `.env`, `.cursor/mcp.json`, `.mcp.json`, `.cursor/rules/memex.mdc`, and
  optional managed Claude project-memory sync into `CLAUDE.md` and `MEMORY.md`
- it also writes `.claude/settings.json` and `.claude/hooks/memex-capture.sh`
- the Claude hook script forwards raw hook payloads to `/v1/memory/hooks/claude`
- target repos do not need a local `memex` install for this capture path
- when `MEMEX_API_BASE_URL` is configured, Cursor and Claude use remote MCP at `/mcp`
- principal-policy auth can now issue finer least-privilege tokens:
  - governed-read only for lookup/search/get/validity
  - governed-read plus evidence-read for `memory_profile`
  - evidence-write only for hook/capture/evidence flows
  - evidence-write plus governed-write for lesson promotion and other governed writebacks
- principal-policy auth can also scope tokens by `organizations`, `tribes`, `squads`, `projects`, `repos`, `pathPrefixes`, and `repoPathPrefixes`
- API and MCP now share the same tenant-scope behavior:
  - if exactly one organization/tribe/squad is allowed, it is auto-filled
  - if multiple values are allowed, tenant-aware routes and tools require an explicit choice
- it can sync managed `CLAUDE.md` and `MEMORY.md` handoffs, but it does not provide bidirectional Claude-native memory import

## HTTP API

Base URL:

```bash
BASE_URL="${MEMEX_API_BASE_URL:-http://127.0.0.1:8788}"
TOKEN="${MEMEX_API_TOKEN:-}"
```

Health:

```bash
curl -fsS "$BASE_URL/healthz"
```

Auth:
- bearer token for all protected routes
- the service can also run with organization/tribe/squad/project/repo/path-scoped principal tokens instead of one shared token
- principal tokens can also split governed-vs-evidence capabilities with:
  - `allowGovernedRead`
  - `allowGovernedWrite`
  - `allowEvidenceRead`
  - `allowEvidenceWrite`
- principal tokens can also be time-bounded with:
  - `notBefore`
  - `expiresAt`
- principal tokens can also use `tokenSha256` instead of a raw `token`
- `/healthz` may be left unauthenticated depending on server config
- remote MCP is served at `/mcp`
- remote MCP and Claude hook capture require `X-Agentd-Memory-Project`
- project-scoped API principals also require `X-Agentd-Memory-Project` on normal HTTP routes
- project-scoped remote MCP also enforces scope inside tool execution, including ID-only reads and mutations
- repo-scoped principals also enforce repo-aware HTTP routes and repo-aware MCP tools, including ID-backed capture/evidence references
- repo-path scope can also vary by repo through `repoPathPrefixes`, so one multi-repo token can allow different path prefixes in different repos
- tenant-scoped principals also enforce tenant-aware HTTP routes and MCP tools, including ID-backed governed/evidence reads that would otherwise cross organization/tribe/squad boundaries
- canonical versioned routes live under `/v1/memory/...`
- legacy `/api/memory/...` routes are retired and return `410 legacy_route_disabled`
- retirement responses include a `Link` header pointing at the matching `/v1/memory/...` route

### Governed Retrieval

```bash
POST /mcp
GET  /mcp
DELETE /mcp

POST /v1/memory/search
POST /v1/memory/search-preview
POST /v1/memory/lookup
POST /v1/memory/profile
GET  /v1/memory/entries
GET  /v1/memory/entries/{id}
GET  /v1/memory/history
GET  /v1/memory/manifests
GET  /v1/memory/validity
```

Search example:

```json
{
  "project": "my-app",
  "query": "retry exhaustion",
  "path": "src/payments",
  "category": ["engineering_guidance"],
  "enforcement": ["block", "warn", "advisory"],
  "semanticWeight": 0.5,
  "keywordWeight": 0.5,
  "limit": 10
}
```

Lookup example:

```json
{
  "project": "my-app",
  "repo": "acme/payments",
  "askType": "software_delivery",
  "workflowPatternId": "software_delivery",
  "executionIntent": "auto_execute",
  "stageId": "produce",
  "maxEntries": 10
}
```

### Governed Mutation

```bash
POST   /v1/memory/entries
PATCH  /v1/memory/entries/{id}
DELETE /v1/memory/entries/{id}
POST   /v1/memory/entries/{id}/deprecate
POST   /v1/memory/entries/{id}/invalidate
POST   /v1/memory/entries/{id}/state
POST   /v1/memory/entries/{id}/promote
```

### Collaboration Objects

```bash
GET/POST/PATCH/DELETE /v1/memory/context-items
GET/POST/PATCH/DELETE /v1/memory/intake-items
GET/POST/PATCH/DELETE /v1/memory/context-links
```

### Evidence Plane

```bash
GET/POST /v1/memory/capture-sessions
GET      /v1/memory/capture-sessions/{id}
POST     /v1/memory/capture-sessions/{id}/finish

GET/POST /v1/memory/observations
GET      /v1/memory/observations/{id}
POST     /v1/memory/hooks/claude

GET/POST /v1/memory/evidence-bundles
GET      /v1/memory/evidence-bundles/{id}

Evidence-bundle reads also return derived review signals:
- `feedback_signal`
- `feedback_score`
- `feedback_refs`
- `related_candidate_ids`
- `learning_signals`
- `learning_priority_score`

GET/POST /v1/memory/retrieval-feedback
GET      /v1/memory/retrieval-feedback/{id}

GET/POST /v1/memory/escalations
GET      /v1/memory/escalations/{id}

GET/POST /v1/memory/pr-outcomes
GET      /v1/memory/pr-outcomes/{id}
```

### Lesson Candidates

```bash
GET    /v1/memory/lesson-candidates
GET    /v1/memory/lesson-candidates/{id}
POST   /v1/memory/lesson-candidates/generate
POST   /v1/memory/lesson-candidates/{id}/review
POST   /v1/memory/lesson-candidates/{id}/promote
```

Use `generate` when the source is an evidence bundle, escalation event, or PR outcome. Do not bypass review by writing directly to governed memory unless the user explicitly wants a durable rule now.

### Claude Hook Ingest

```bash
POST /v1/memory/hooks/claude
Header: X-Agentd-Memory-Project: my-app
```

This route accepts raw Claude Code command-hook payloads and normalizes them
into capture sessions plus observations.

### Compact Profile

```bash
POST /v1/memory/profile
```

Use this when you need repo, file, or recent-run-focused orientation before exact recall.
It composes governed memory, context items, evidence bundles, lesson
candidates, escalations, and PR outcomes into a compact response. The request
can also include `repo`, `focusPaths`, `runIds`, and `captureSessionIds`.
Direct escalation and PR-outcome reads now also expose `feedback_signal`,
`feedback_refs`, `related_candidate_ids`, `learning_signals`, and
`learning_priority_score`, so those operational-precedent routes stay
review-oriented instead of acting like raw history only.

### Lookup Explain

```bash
POST /v1/memory/lookup-explain
```

Use this when you need the real lookup plan, matched records, excluded ids,
and enforcement-heavy selection summary before acting on stage-aware guidance.
It is the API equivalent of MCP `memory_lookup_explain`.

## MCP Surface

Current MCP tool set:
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

## MCP ↔ API Parity

The thin MCP surface has matching API equivalents for normal shared-service use:

- `memory_lookup` -> `POST /v1/memory/lookup`
- `memory_lookup_explain` -> `POST /v1/memory/lookup-explain`
- `memory_search` -> `POST /v1/memory/search-preview`, then `GET /v1/memory/entries/{id}`
- `memory_profile` -> `POST /v1/memory/profile`
- `memory_profile` now returns sections for governed memory, context, intake, evidence, lesson candidates, escalations, and PR outcomes
- `memory_get` -> `GET /v1/memory/entries/{id}`
- `memory_validity` -> `GET /v1/memory/validity`
- `capture_session_start` / `capture_session_finish` -> `/v1/memory/capture-sessions...`
- `observation_capture` -> `POST /v1/memory/observations`
- `evidence_bundle_add` -> `POST /v1/memory/evidence-bundles`
- `retrieval_feedback_add` -> `POST /v1/memory/retrieval-feedback`
- `escalation_record` -> `POST /v1/memory/escalations`
- `lesson_capture` -> `POST /v1/memory/lesson-candidates`
- `lesson_generate` -> `POST /v1/memory/lesson-candidates/generate`
- `lesson_review` -> `POST /v1/memory/lesson-candidates/{id}/review`
- `lesson_promote` -> `POST /v1/memory/lesson-candidates/{id}/promote`

Recommended MCP usage by agent type:

- **Cursor**: `memory_profile` for repo/file/recent-run orientation, including recent escalations and PR outcomes; `memory_search` -> `memory_get` for exact recall; `memory_lookup` for applicability; `memory_lookup_explain` for lookup audit/debug; capture via evidence tools only when configured
- **Codex**: same MCP flow, or richer adapter path when installed
- **Claude Code**: same MCP flow, or richer adapter path when installed
- **Claude Code bootstrap capture**: repo-local hook script -> `/v1/memory/hooks/claude`
- rollout shadow-read comparison is not a separate route family; it is an operator/runtime feature that replays the same governed lookup against another shared API target and records the diff plus cutover verdict in `memory-bundle.json -> provider.shadowComparison`
- the explicit rollout verdict fields are:
  - `cutoverStatus`
  - `cutoverReady`
  - `cutoverReasons`
- downstream `context-synthesis.json -> rolloutWarnings` can summarize that diff for agents, but there is still no separate public rollout-comparison route family

## Capture Bridge

Key routes:

```bash
GET  /healthz
POST /api/bridge/events
POST /api/bridge/events/batch
POST /api/bridge/replay
POST /api/bridge/buffer
```

Use the bridge for local adapter ingestion. It forwards normalized evidence events into the shared memory service and buffers transient failures for replay.
