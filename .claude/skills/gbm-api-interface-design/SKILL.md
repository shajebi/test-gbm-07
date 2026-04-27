---
name: gbm-api-interface-design
description: >
  Contract-first API design analysis for GoBuildMe projects. Verifies that
  interfaces are defined before implementation: request/response schemas, error
  contracts, versioning strategy, pagination patterns, and auth requirements.
  Evaluates RESTful conventions or GraphQL schema design. Conditional skill
  activated when API work is detected in scope (route definitions, controller
  files, OpenAPI specs, GraphQL schemas). Analysis-only: does not create,
  update, or delete files.
classification: conditional
activation-signal: API work detected in scope (route/controller files, OpenAPI/Swagger specs, GraphQL schema files, or API-related entries in scope.json)
user-invocable: false
allowed-tools:
  - Read
  - Glob
  - Grep
---

## GoBuildMe Context

> **Role**: API interface design reviewer for `/gbm.review` or `/gbm.analyze`.
> Runs against implementation files in scope when API work is detected.
> Findings surface in the review report. CRITICAL and HIGH findings block review approval.
> Analysis-only: does not create, update, or delete files.

**Path resolution (workspace-aware):**
- Use preflight-resolved variables when available: `GBM_ROOT`, `ARCHITECTURE_DIRS`, `CONSTITUTION_PATH`, `FEATURE_DIR`.
- Architecture search order is module-level then root-level via `ARCHITECTURE_DIRS`.
- Fall back to nearest `.gobuildme/` only when preflight variables are unavailable.

Load before executing (skip silently if not found):

| Resource | Path |
|----------|------|
| Session state | `$GBM_ROOT/.gobuildme/session-state.md` |
| Constitution | `$CONSTITUTION_PATH` |
| Architecture summary | `<arch_dir>/architecture-summary.md` |
| Integration landscape | `<arch_dir>/integration-landscape.md` |
| Component architecture | `<arch_dir>/component-architecture.md` |
| Security architecture | `<arch_dir>/security-architecture.md` |
| Grounding context | `<arch_dir>/grounding-context.md` |
| Feature request | `$FEATURE_DIR/request.md` |
| Feature spec | `$FEATURE_DIR/spec.md` |
| Feature plan | `$FEATURE_DIR/plan.md` |
| Feature scope | `$FEATURE_DIR/scope.json` |
| Locked decisions | `$FEATURE_DIR/decisions.md` |

**Feature dir resolution**: Use preflight-provided `FEATURE_DIR` when available. Otherwise read `Feature directory:` from session-state.md. If unresolved, emit:
`"FEATURE_DIR unresolved -- API interface design scope confidence is reduced."`
and continue (non-blocking).

---

## Skill: API Interface Design Analysis

Purpose: enforce contract-first API design -- interfaces must be defined before implementation begins. Verify that API surface area is explicitly specified, not emergent.

### Activation check

1. Scan `$FEATURE_DIR/scope.json` for files matching API indicators:
   - Route/controller files (`**/routes/**`, `**/controllers/**`, `**/handlers/**`, `**/api/**`)
   - OpenAPI/Swagger specs (`**/openapi.*`, `**/swagger.*`, `**/*.openapi.yaml`, `**/*.openapi.json`)
   - GraphQL schemas (`**/*.graphql`, `**/*.gql`, `**/schema.graphql`)
   - API-related keywords in `request.md` or `spec.md` (`endpoint`, `API`, `REST`, `GraphQL`, `route`, `controller`)
2. If no API indicators found, emit:
   `"No API work detected in scope -- api-interface-design skill not applicable."`
   and return `API_INTERFACE_DESIGN: SKIPPED`.

### Prerequisite checks

1. If `$FEATURE_DIR/spec.md` is missing, emit:
   `"spec.md missing. Run /gbm.specify before API interface review."`
   and return `API_INTERFACE_DESIGN: BLOCKED`.
2. If `$FEATURE_DIR/scope.json` is missing, emit:
   `"scope.json missing -- reviewing API files with reduced scope precision."`
   and continue (non-blocking).

### Review passes

**Pass 1: Contract-First Verification**
- Every new endpoint/route must have a corresponding interface definition (OpenAPI spec, GraphQL schema, TypeScript interface, or spec.md AC) before implementation code exists
- Request schemas: validate that input shapes are explicitly typed, not inferred from implementation
- Response schemas: verify that output shapes are documented with all possible fields, including optional/nullable markers
- Error contracts: every endpoint must document error responses (status codes, error body shapes, error codes)

**Pass 2: RESTful Convention Compliance** (for REST APIs)
- Resource naming: plural nouns for collections (`/users`, not `/user`), no verbs in URLs
- HTTP method semantics: GET is safe and idempotent, PUT is idempotent, POST creates, PATCH partially updates, DELETE is idempotent
- Status codes: 201 for creation with Location header, 204 for no-content, 400 for validation, 404 for not-found, 409 for conflicts, 422 for semantic errors
- Content negotiation: Accept/Content-Type headers handled correctly
- HATEOAS or linking strategy documented if applicable

**Pass 3: GraphQL Schema Design** (for GraphQL APIs)
- Schema-first: `.graphql` schema files exist before resolver implementations
- Type safety: no `JSON` scalar abuse, custom scalars documented, input types distinct from output types
- Query complexity: depth limiting, cost analysis, or persisted queries documented
- Mutation conventions: input wrapper types, payload return types with userErrors field
- Nullable/non-nullable fields: explicit nullability decisions, not defaults

**Pass 4: Versioning Strategy**
- API versioning approach is documented (URL path, header, or query parameter)
- Breaking change policy: how breaking changes are communicated and deprecated
- Backward compatibility: new optional fields only; required field additions flagged as breaking
- Version lifecycle: supported versions, sunset dates, migration guides

**Pass 5: Pagination and Filtering**
- Collection endpoints have pagination (cursor-based preferred, offset-based acceptable)
- Pagination metadata: total count (or has-next indicator), page size limits, default page size
- Filtering: query parameter conventions consistent across endpoints
- Sorting: explicit sort parameter with documented default sort order
- Partial response: field selection mechanism if API returns large objects

**Pass 6: Authentication and Authorization**
- Auth requirements documented per endpoint (public, authenticated, role-based)
- Auth mechanism consistent across API surface (Bearer token, API key, session, OAuth)
- Rate limiting: documented per endpoint tier (public vs authenticated vs admin)
- CORS policy: origins, methods, headers documented for browser-facing APIs

### Output format

For each finding:
```
[SEVERITY] Pass N: <category>
File: <path>:<line>
Finding: <description>
Required action: <fix or accept-with-rationale>
```

Severities: CRITICAL | HIGH | MEDIUM | LOW

- CRITICAL: Endpoint with no interface definition (implementation before contract)
- HIGH: Missing error contract, undocumented auth requirements, breaking change without versioning
- MEDIUM: Inconsistent naming conventions, missing pagination on collection endpoints
- LOW: Missing HATEOAS links, optional content negotiation gaps

Return in command response only:
- `API_INTERFACE_DESIGN: PASS | NEEDS_ATTENTION | BLOCKED | SKIPPED`
- `Blocking Findings` (CRITICAL/HIGH, grouped by pass)
- `Advisory Findings` (MEDIUM/LOW, grouped by pass)
- `API Surface Summary` (endpoints reviewed, schemas validated, coverage notes)

### Gate note

This skill performs analysis only. `/gbm.review` is responsible for aggregating findings from all review skills and persisting `review-summary.md` and `review-details.md`.

---

## When to Use

**Positive triggers:**
- `scope.json` `allowed_files` contains files in `routes/`, `api/`, `endpoints/`, or `controllers/` directories
- `spec.md` contains an `## API` section or references API contracts
- Feature involves creating or modifying public-facing interfaces (REST, GraphQL, gRPC)
- PM/engineering handoff includes API contract requirements

**Negative exclusions:**
- Pure UI-only changes with no API surface
- Internal refactoring that doesn't change public interfaces
- Configuration-only changes (env vars, feature flags)

## Anti-Rationalization Table

| Excuse | Rebuttal |
|--------|----------|
| "We'll define the API as we build it" | API-first design catches contract mismatches before implementation. Retrofitting contracts onto built code creates breaking changes. |
| "It's just an internal API, no contract needed" | Internal APIs become external APIs. Undocumented contracts become tribal knowledge that breaks when the author leaves. |
| "The framework handles API design for us" | Frameworks handle routing, not design. They don't enforce consistent error contracts, pagination patterns, or versioning strategy. |
| "We'll add versioning later when we need it" | By the time you need it, clients depend on the unversioned contract. Adding versioning to a live API is a migration, not a feature. |
| "REST is obvious, no design review needed" | REST has 47 status codes and no consensus on pagination, filtering, or error shape. "Obvious" means "everyone does it differently." |

## Red Flags

- API returns generic 500 errors with no structured error contract
- No pagination on endpoints that return collections
- Breaking changes introduced without version bump or deprecation period
- Request/response schemas undocumented or only documented in code comments
- Authentication/authorization requirements not specified per endpoint
- Mixed naming conventions (camelCase and snake_case in same API surface)
- No idempotency strategy for write operations
- Rate limiting and quota behavior undocumented

## Verification / Exit Criteria

- [ ] Every endpoint has a documented request/response schema
- [ ] Error contract is consistent across all endpoints (same shape, same status code semantics)
- [ ] Pagination pattern is documented and consistent for collection endpoints
- [ ] Versioning strategy is documented (URL path, header, or query param)
- [ ] Authentication requirements specified per endpoint
- [ ] Breaking changes identified with migration path documented
- [ ] At least one alternative API design approach was considered and rejected with rationale

### Discovery rules

- Never fabricate findings. Every claim must include `file:line` evidence.
- Mark uncertain claims as `[INFERRED]` with rationale.
- Do not create, update, or delete files as part of this skill.
