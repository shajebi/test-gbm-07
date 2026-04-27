---
name: gbm-design-quality
description: >
  Pre-plan design quality gate for GoBuildMe Spec-Driven Development projects.
  Evaluates solution alternatives, secure-by-design risks, architecture quality,
  OOP/design principles, stateless service design, separation of concerns, object
  interaction quality, and stack best-practice fit. Invoked by /gbm.plan after
  plan draft generation, before gbm-plan-review. Blocks plan lock on
  DESIGN_NEEDS_REVISION.
user-invocable: false
allowed-tools:
  - Read
  - Glob
  - Grep
---

## GoBuildMe Context

> **Role**: Design quality gate for `/gbm.plan`.
> Runs after plan draft generation, before `gbm-plan-review`.
> `DESIGN_NEEDS_REVISION` blocks plan lock; revised design must re-pass before `/gbm.tasks`.
> Analysis-only skill: canonical report persistence is handled by `gobuildme harness design-quality`.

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
| Technology stack | `<arch_dir>/technology-stack.md` for each `<arch_dir>` in `ARCHITECTURE_DIRS` |
| Component architecture | `<arch_dir>/component-architecture.md` |
| Integration landscape | `<arch_dir>/integration-landscape.md` |
| Security architecture | `<arch_dir>/security-architecture.md` |
| Data architecture | `<arch_dir>/data-architecture.md` |
| Flow diagrams | `<arch_dir>/flow-diagrams.md` |
| Dependency graph | `<arch_dir>/dependency-graph.md` |
| Module architecture (monorepo) | `<arch_dir>/module-architecture/*.md` |
| Architecture summary | `<arch_dir>/architecture-summary.md` |
| Grounding context | `<arch_dir>/grounding-context.md` |
| Lessons learned | `<arch_dir>/lessons-learned.md` |
| Feature request | `$FEATURE_DIR/request.md` |
| Feature spec | `$FEATURE_DIR/spec.md` |
| Feature architecture context | `$FEATURE_DIR/docs/technical/architecture/feature-context.md` |
| Feature architecture impact | `$FEATURE_DIR/docs/technical/architecture/impact-analysis.md` |
| Feature architecture decisions | `$FEATURE_DIR/docs/technical/architecture/decisions.md` |
| Feature patterns | `$FEATURE_DIR/patterns.md` |
| Locked decisions | `$FEATURE_DIR/decisions.md` |

**Feature dir resolution**: Read `Feature directory:` from session-state.md, or derive from `git branch --show-current`.

---

## Skill: Design Quality

Purpose: validate design quality before plan lock. Block weak design early to avoid expensive implementation pivots.

### Prerequisite checks

1. If `$FEATURE_DIR/spec.md` is missing, emit:
   `"❌ spec.md missing. Run /gbm.specify before /gbm.plan design quality check."`
   and return `DESIGN_NEEDS_REVISION`.
2. If architecture docs are missing for an existing codebase, emit:
   `"⚠️ Architecture context missing or partial. Design quality confidence is reduced; run /gbm.architecture for stronger evidence."`
   and continue (non-blocking).

### Input contract

Load in this order:
1. `request.md` + `spec.md` — understand the problem and proposed solution
2. `grounding-context.md` + `patterns.md` — extract patterns to follow and anti-patterns
3. `component-architecture.md` + `integration-landscape.md` + `system-analysis.md` — boundary map and integration contracts
4. `data-architecture.md` + `flow-diagrams.md` + `dependency-graph.md` + `module-architecture/*.md` — data/flow/dependency constraints when present
5. `technology-stack.md` — stack constraints for dimension 10
6. `security-architecture.md` — security controls for dimension 2
7. `feature-context.md` + `impact-analysis.md` + feature `decisions.md` — feature-level architecture constraints (if available)
8. `lessons-learned.md`, feature `decisions.md`, and `constitution.md` — global constraints and prior decisions

### Evaluation dimensions

**1. Solution shape alternatives**
- Compare 2–3 viable approaches.
- For each: trade-offs, risk profile, and fit to current constraints.
- Require one explicit chosen approach with rationale.

**2. Secure-by-design**
- Identify trust boundaries and sensitive data paths.
- List top threats and mitigations for the chosen design.
- Flag missing controls as blocking if they affect auth, data integrity, secrecy, or compliance.

**3. Architecture quality**
- Check boundary ownership, layering, coupling/cohesion, and contract clarity.
- Verify consistency with documented architecture boundaries (from component-architecture.md and integration-landscape.md).
- Flag violations of locked architectural decisions as CRITICAL.
- Flag proposals that introduce a new architectural layer without justification.
- **Distributed monolith signal**: flag when proposed microservices share a database, share a deploy unit, or require synchronous calls to each other for every user request — this delivers the complexity of distribution without the decoupling benefits.
- **Abstraction leak**: flag any proposed design where infrastructure types (ORM entities, raw SQL rows, HTTP request objects, message broker primitives) appear in domain layer or service layer signatures — infrastructure concerns must be isolated behind abstractions.
- **Wrong level of abstraction**: flag when the proposed design introduces an abstraction layer that is either too thin (one-line pass-through) or too wide (combines unrelated concerns).

**4. Established pattern alignment** (enforce repo patterns from grounding-context.md and patterns.md)
- Load the "Existing Patterns We Must Follow" section from grounding-context.md.
- Load reuse candidates from patterns.md (if present).
- For each structural element proposed in the spec (new service, new data access layer, new event, new API endpoint): verify it follows the established pattern for that element type.
  - Example: if the repo uses Repository + Service Layer, a new data-access path must follow the same layering.
  - Example: if the repo uses event-driven updates for async side effects, a new async operation must use the same mechanism.
- Flag proposals that introduce a divergent structural pattern without explicit justification in decisions.md.
- Surface relevant anti-patterns from "Non-Patterns (What NOT to Do)" in grounding-context.md.

**5. Design pattern fit** (GoF and architectural patterns — apply only when the problem calls for it)
- **Behavioral**: Strategy (varies algorithm), Command (encapsulates request), Observer (event/subscription), Template Method (skeleton + hooks), State (behavior by state)
- **Creational**: Factory Method / Abstract Factory (creation polymorphism), Builder (complex object construction), Singleton (shared resource — flag overuse)
- **Structural**: Repository (data access abstraction), Adapter (interface translation), Facade (simplified interface), Decorator (behavior extension)
- **Architectural**: CQRS (separate read/write paths), Saga (distributed transaction), Circuit Breaker (resilience), Outbox (reliable event emission)

For each pattern: check (a) is it applicable to the problem? (b) if the spec proposes it, is the pattern correctly scoped? (c) is a simpler approach sufficient? Flag pattern misapplication (e.g., Strategy where a simple if/else suffices) as ADVISORY. Flag missing pattern where one is clearly needed (e.g., no Repository for complex data-access logic) as WARN.

**6. SOLID / design-principle compliance**
- **SRP**: each proposed class/module has one reason to change.
- **OCP**: extension points are explicit; core logic is not modified to add new cases.
- **LSP**: subtypes are substitutable (flag when inheritance is used for code reuse only).
- **ISP**: interfaces are narrow; clients do not depend on methods they don't use.
- **DIP**: high-level modules depend on abstractions, not concrete implementations.
- **DRY**: no duplicated domain logic across the proposed modules. DRY applied at the right level — not at the cost of coupling unrelated modules.
- Avoid speculative abstractions: no base classes, generics, or extension points for hypothetical future requirements not in the spec.

**7. Object interaction quality**
- **Law of Demeter**: each module/service should only interact with its direct collaborators — flag designs where a service must traverse two or more hops to reach its data (`a.getB().getC().process()`); prefer injecting the dependency directly.
- **Feature Envy**: flag proposed methods that primarily operate on data from another class/service rather than their own — the method likely belongs in the other module.
- **Separation of concerns** (structural enforcement):
  - Domain/business logic must live exclusively in the domain or service layer — not in API handlers, controllers, queue consumers, or infrastructure adapters.
  - API handlers/controllers: validate input, call service, serialize response. Zero business logic.
  - Service layer: orchestrate domain operations. No direct infrastructure calls (DB, HTTP, message broker) — go through abstractions (repositories, ports).
  - Domain entities: pure domain logic only. No imports of infrastructure types, HTTP types, or ORM annotations that couple them to a specific technology.
  - Infrastructure adapters: implement ports defined by the domain/service layer — never define the contract themselves.
  - Flag any proposed design that mixes these concerns.
- **Backward compatibility of interfaces**: flag new required fields added to existing public API contracts; flag non-backward-compatible schema changes without explicit versioning strategy.
- **Missing error contract**: every proposed service/component interface must specify what it returns or throws on failure — not just the happy path.

**8. Stateless service design**
- Service layer instances must not store user/session/request-scoped state as instance variables or class-level mutable singletons.
- Request-scoped data (user ID, tenant ID, correlation/request ID, locale) must be passed explicitly through function parameters or a request context object — never stored on the service.
- Endpoints must be idempotent by design where retries are possible (POST-that-creates must accept an idempotency key; PUT and DELETE must be naturally idempotent).
- Background jobs and queue consumers must handle redelivery without double-applying side effects (deduplicated via message ID, idempotency key, or state check before acting).
- Flag any proposed design where a service field is set on one request and read on a subsequent request — this breaks horizontal scaling and is a correctness bug under concurrent load.
- Flag shared mutable state accessed by concurrent request handlers without explicit synchronization.

**9. Modern architecture fit** (when relevant)
- Validate sync vs. async/event-driven choice against the problem's latency and consistency requirements.
- Validate boundary pattern fit (clean/hexagonal) for the feature risk and complexity profile.
- For distributed features: confirm data consistency strategy (eventual vs. strong) is explicit.
- **Cache masking query problem**: flag any proposal to add caching before confirming the underlying query is correct and performs acceptably without it — caching should optimize, not hide bugs or N+1 patterns.
- **Idempotency and retry strategy**: for any operation exposed over an unreliable transport (HTTP, message queue, gRPC), flag if the design does not specify the idempotency model.

**10. Stack best-practice fit**
- Apply stack-specific checks based on language/framework detected in technology-stack.md:
  - **API layer**: correct status codes, request validation at boundary, no business logic in controllers/handlers
  - **Data layer**: parameterised queries only, no ORM entity leakage to service layer, migration strategy stated
  - **Error handling**: typed errors, explicit propagation, no swallowed exceptions
  - **Observability**: logging/tracing/metrics hooks identified for new code paths; metric label cardinality is bounded (no user IDs or request IDs as label values)
  - **Caching**: cache invalidation strategy is explicit when caching is proposed; cache is not used to mask slow queries
- Require explicit rationale in decisions.md for any deviation from current project best practice.

### Output contract

Emit one status: `DESIGN_APPROVED` or `DESIGN_NEEDS_REVISION`.

Output must include:
- Chosen solution with alternatives summary
- Key risks and mitigations
- Unresolved blocking items (if any)
- Evidence pointers to context artifacts used

Return in command response only. Do not create, update, or delete files as part of this skill.

To persist canonical reports, run:
`gobuildme harness design-quality "<feature_or_branch>" --mode <full|lite|quickfix> --enforcement <enforce|advisory> --json`

That command writes:
- `$FEATURE_DIR/validation/design-quality.json` (machine-readable)
- `$FEATURE_DIR/validation/design-quality.md` (human-readable)

## When to Use

**Positive triggers** — run this skill when:
- A plan draft has been generated and needs design quality validation before `gbm-plan-review`.
- `/gbm.plan` is executing its design quality gate after plan draft generation.
- A design has been revised after a previous `DESIGN_NEEDS_REVISION` and needs re-evaluation.
- The user explicitly asks to evaluate or validate design quality.

**Negative exclusions** — do NOT run this skill when:
- No `spec.md` exists yet (design quality requires a spec to evaluate against).
- The feature is in quickfix mode (quickfix does not run design quality).
- Only `tasks.md` or implementation files changed (design quality is a pre-plan-lock gate).
- `gbm-plan-review` has already approved the plan (design quality runs before plan review, not after).

## Anti-Rationalization Table

| Excuse | Factual rebuttal |
|--------|-----------------|
| "Standard approach, no alternatives needed." | Even standard approaches have trade-offs. Documenting 2-3 alternatives with explicit rationale for the chosen approach prevents revisiting the decision during implementation and provides audit trail for future maintainers. |
| "The design follows existing patterns." | Following patterns is necessary but not sufficient. Design quality also evaluates security, SOLID compliance, stateless service design, object interaction quality, and stack fit. Pattern alignment is one of ten dimensions. |
| "Over-engineering to evaluate all these dimensions." | The dimensions are a checklist, not a requirement to add complexity. Most checks confirm the design is appropriately simple. The evaluation catches when unnecessary complexity is being introduced, not when it is absent. |
| "AI-generated designs cover everything." | AI-generated designs are prone to AI slop: fake alternatives (variants of the same idea presented as distinct options), kitchen-sink architectures with unnecessary layers, and pattern misapplication (Strategy pattern where an if/else suffices). Each alternative must be genuinely distinct. |
| "We will refactor if the design is wrong." | Design-level refactoring after implementation is 10-50x more expensive than catching it at the design gate. The purpose of this skill is to prevent expensive pivots. |

## Red Flags

Observable signs this skill is being bypassed or undermined:

1. **DESIGN_APPROVED with only one alternative evaluated** — the skill requires 2-3 viable approaches; a single-option evaluation is incomplete.
2. **Alternatives are variants of the same idea** — "use microservices" vs "use microservices with a different framework" is not a genuine alternative. Alternatives must differ in architectural approach, not implementation detail.
3. **Secure-by-design dimension has zero findings** — any non-trivial feature has trust boundaries and data paths to evaluate; zero findings suggests the dimension was skipped.
4. **SOLID compliance check does not reference specific proposed classes/modules** — generic "design follows SOLID" without naming the classes evaluated is not verified.
5. **Architecture quality passes without loading component-architecture.md** — boundary consistency cannot be verified without the architecture docs.
6. **Stack best-practice fit skipped** — if technology-stack.md was not loaded, dimension 10 was not performed.
7. **Pattern alignment passes with no reference to grounding-context.md** — established patterns cannot be enforced without loading the pattern source.
8. **Distributed monolith signals not checked** — for features proposing service decomposition, the distributed monolith signal check (shared DB, shared deploy, synchronous coupling) must be explicitly addressed.

## Verification / Exit Criteria

The design quality evaluation is complete when ALL of the following are true:

- [ ] All 10 evaluation dimensions have been assessed.
- [ ] At least 2-3 genuinely distinct solution alternatives were compared with trade-offs.
- [ ] One approach is explicitly chosen with rationale.
- [ ] Secure-by-design risks are identified with mitigations for trust boundaries and sensitive data paths.
- [ ] Architecture quality was verified against documented boundaries (or missing-context noted).
- [ ] SOLID principles were checked against specific proposed classes/modules.
- [ ] Stateless service design was validated (no request-scoped state in instance variables).
- [ ] Stack best-practice fit was evaluated using technology-stack.md (or missing-context noted).
- [ ] Output is one of: `DESIGN_APPROVED` or `DESIGN_NEEDS_REVISION`.
- [ ] Evidence pointers to context artifacts are included in the output.

### Gate behavior

- `DESIGN_APPROVED` → allow `gbm-plan-review` to proceed.
- `DESIGN_NEEDS_REVISION` → block plan lock; revised design must re-pass before `/gbm.tasks`.
