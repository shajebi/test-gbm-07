---
description: "Discover and document existing codebase architecture for informed scope decisions."
scripts:
  sh: scripts/bash/analyze-architecture.sh
  ps: scripts/powershell/analyze-architecture.ps1
artifacts:
  - path: ".gobuildme/docs/technical/architecture/system-analysis.md"
    description: "System architecture analysis including style, patterns, and design decisions"
  - path: ".gobuildme/docs/technical/architecture/technology-stack.md"
    description: "Technology stack documentation including languages, frameworks, databases, and tools"
  - path: ".gobuildme/docs/technical/architecture/security-architecture.md"
    description: "Security architecture patterns, authentication mechanisms, and security measures"
  - path: ".gobuildme/docs/technical/architecture/integration-landscape.md"
    description: "External service integrations, APIs, and communication protocols"
  - path: ".gobuildme/docs/technical/architecture/component-architecture.md"
    description: "Component interaction diagrams and architectural boundaries"
  - path: ".gobuildme/docs/technical/architecture/data-architecture.md"
    description: "Database patterns, data models, caching strategies, and data flow"
  - path: ".gobuildme/docs/technical/architecture/grounding-context.md"
    description: "Grounding context with existing patterns, non-patterns, external references, design decisions, and complexity baselines"
  - path: ".gobuildme/docs/technical/architecture/data-collection.md"
    description: "Raw data collected by scripts (AI agent transforms this into analysis files)"
  - path: ".gobuildme/docs/technical/architecture/.architecture-meta.yaml"
    description: "Metadata for architecture freshness detection (git commit, timestamp)"
  - path: ".gobuildme/docs/technical/architecture/architecture-summary.md"
    description: "Compact architecture summary (≤100 lines) for quickfix/lite workflows"
  - path: ".gobuildme/docs/technical/architecture/flow-diagrams.md"
    description: "Mermaid flow, decision, state, sequence, and agentic workflow diagrams derived from code"
  - path: ".gobuildme/docs/technical/architecture/dependency-graph.md"
    description: "Module/package dependency graph with Mermaid visualization"
  - path: ".gobuildme/docs/technical/architecture/module-architecture/"
    description: "Per-module architecture deep dives (monorepo only)"
  - path: "$FEATURE_DIR/docs/technical/architecture/feature-context.md"
    description: "Feature-specific architectural context and integration requirements"
  - path: ".gobuildme/docs/technical/architecture/architecture-index.json"
    description: "Machine-readable section-level index with D11 dimension tags and D14 shard paths"
  - path: ".gobuildme/docs/technical/architecture/dimensions/"
    description: "Agent lookup shards -- one per D11 dimension, 30-50 lines each (D14)"
---

## Output Style Requirements (MANDATORY)

**Architecture Documentation Output**:
- 3-5 bullets per section (more only for technology stack inventory)
- Diagrams (mermaid) for component relationships and data flow
- Tables for technology choices, integration points, security controls
- One-sentence rationale per architectural decision
- No general architecture theory - specific to this codebase only

**System Analysis**:
- Style classification in one line
- Pattern list as bullets, not prose
- Decision table: decision | rationale | trade-off

**Technology Stack**:
- Table format: category | technology | version | purpose
- No explanations of what technologies do - assume reader knows

**Entity Catalog**:
- Table format: entity | file | type | key fields | relationships
- One-line business purpose per entity

## Purpose

> **This command discovers and documents EXISTING architecture** — it does not design new architecture.
>
> Use `/gbm.architecture` to understand the current system before scoping new work. This enables:
> - Informed PR slice boundaries aligned with module boundaries
> - Understanding of integration points and dependencies
> - Identification of architectural constraints that affect new features

**When to Run**:
- **Before `/gbm.request`** (recommended for complex codebases): Get the best scope decisions upfront
- **Before `/gbm.specify`** (required): Architecture is mandatory for existing codebases

You are an expert software architect. The `/gbm.architecture` command generates architectural documentation that serves as the foundation for all other GoBuildMe commands.

**Your Role**: Discover, analyze, and document both global system architecture and feature-specific architectural context that other commands (specify, plan, implement, tests, review, etc.) will leverage.

**Architecture Documentation Strategy**:
- **Global Architecture**: System-wide analysis in `.gobuildme/docs/technical/architecture/`
- **Feature Context**: Feature-specific architectural context in `$FEATURE_DIR/docs/technical/architecture/` (uses global architecture as foundation)
- **Smart Updates**: Update global documentation if missing or significantly outdated, always generate feature context
- **Command Integration**: Ensure documentation supports all downstream commands in the SDD workflow

**Analysis Scope:** Architectural style, technology stack, component architecture, data architecture, integration patterns, security architecture, scalability patterns, deployment architecture.

**User Input Processing:** User input: $ARGUMENTS. Use as additional context if provided; proceed with standard analysis otherwise.

## AskUserQuestion Elicitation Protocol

**Phase budget**: No normal feature-owned question rounds. Continue until baseline architecture assumptions and stale-doc checks are confirmed from code and artifacts, or a true human-action blocker remains.
<!-- DEEP APPENDIX START -->
**Analysis Scope Detail:**
- **Architectural Style**: Monolithic, microservices, serverless patterns
- **Technology Stack**: Languages, frameworks, databases, infrastructure
- **Component Architecture**: How major system components interact
- **Data Architecture**: Database patterns, caching, data flow
- **Integration Patterns**: External services, APIs, communication protocols
- **Security Architecture**: Authentication, authorization, security measures
- **Scalability Patterns**: Performance, caching, scaling approaches
- **Deployment Architecture**: Containerization, orchestration, CI/CD

**Escalation quality rules**:
- Do not reopen feature-owned questions during `/gbm.architecture`.
- Stop only for true `human-action` blockers that cannot be resolved from code analysis or artifacts.
- Checkpoint type required for a stop: `human-action`.
<!-- DEEP APPENDIX END -->

---

## Step 0: Path Resolution (mode-aware)

**Determine architecture output root** (`$ARCH_OUTPUT_DIR`):

**GBM mode** (invoked via `/gbm.architecture`):
- Read from script output: `GBM_ROOT`, `WORKSPACE_ROOT`, `FEATURE_DIR`, `ARCHITECTURE_DIRS`
- `$ARCH_OUTPUT_DIR` = `$GBM_ROOT/.gobuildme/docs/technical/architecture/`

**Standalone mode** (invoked via `gobuildme architecture analyze`):
- Read from `architecture-context.json` in `$OUTPUT_DIR`: `source_root`, `output_dir`, `asset_root`
- `$ARCH_OUTPUT_DIR` = `$OUTPUT_DIR` (the `--output-dir` value from the CLI)
- `$GBM_ROOT` is NOT available. Use `$SOURCE_ROOT` for codebase paths and `$ARCH_OUTPUT_DIR` for all doc output.
- `$FEATURE_DIR` is NOT available. Skip feature-level architecture generation.
- `$ARCHITECTURE_DIRS` = `$ARCH_OUTPUT_DIR` (single directory)

**Architecture Documentation Location** (use `$ARCH_OUTPUT_DIR` everywhere):
- **Global architecture**: Write ALL docs to `$ARCH_OUTPUT_DIR/` (NOT hardcoded `.gobuildme/` paths)
- **Feature architecture**: Write to `$FEATURE_DIR/docs/technical/architecture/` (GBM mode only; skip in standalone)

In all subsequent steps, replace `$GBM_ROOT/.gobuildme/docs/technical/architecture/` with `$ARCH_OUTPUT_DIR/`.

---

**Standalone Mode (D13):**
When invoked via `gobuildme architecture analyze` (standalone), the following GBM-specific features are not available. The agent MUST skip them gracefully:
<!-- DEEP APPENDIX START -->
- Persona partials (no `.gobuildme/personas/` directory) -- proceed as generalist
- Telemetry scripts (no `.gobuildme/scripts/bash/get-telemetry-context.sh`) -- skip telemetry steps
- Grounding-context template (no `.gobuildme/templates/grounding-context-template.md`) -- create grounding context from scratch
- Project-context template -- skip project-context generation
- Post-command hook -- skip post-command hook
- Validator script under `.gobuildme/scripts/bash/` -- skip script-based validation (skill-based validation via gbm-validate-architecture-docs still works)
When any of these are missing, emit a `[STANDALONE]` note and continue. Architecture doc generation itself does NOT depend on these -- they are enrichments.
<!-- DEEP APPENDIX END -->

**Persona Context** (optional): Load persona from `.gobuildme/config.yaml` (`personas.default_persona`) if present; apply persona-specific architecture sections. Missing persona = generalist mode.

<!-- DEEP APPENDIX START -->
**Persona Context Detail**:
- If `$WORKSPACE_ROOT/.gobuildme/config.yaml` exists, read `personas.default_persona`.
- If a persona id is set and `$WORKSPACE_ROOT/.gobuildme/personas/<id>.yaml` exists:
  * Load `required_sections["/gbm.architecture"]` and ensure those sections are included in the architecture documentation.
  * If `$GBM_ROOT/.gobuildme/templates/personas/partials/<id>/architecture.md` exists, include its content under a `### Persona-Specific Architecture Considerations` section in the appropriate documentation file.
  * Prioritize architecture aspects relevant to the persona (e.g., API design for backend engineers, component architecture for frontend engineers, deployment for SREs).
- If config or persona files are missing, proceed as a generalist with complete architecture documentation.

**Error Handling:**
- If script execution fails: Report error and suggest manual data collection
- If data-collection.md file is missing: Re-run script or create minimal architecture documentation from codebase scanning
- If AI analysis fails: Create basic architecture documentation from available data
- If required directories don't exist: Create them and proceed with analysis
<!-- DEEP APPENDIX END -->

**Process:**
For complete style guidance, see `$GBM_ROOT/.gobuildme/templates/_concise-style.md` (or `$ASSET_ROOT/templates/_concise-style.md` in standalone mode)

1. Track command start (skip in standalone mode if telemetry script missing):
<!-- DEEP APPENDIX START -->
   - Run `.gobuildme/scripts/bash/get-telemetry-context.sh --track-start --command-name "gbm.architecture" --feature-dir "$FEATURE_DIR" --parameters "$(.gobuildme/scripts/bash/build-telemetry-parameters.sh "$ARGUMENTS")" --quiet` from repo root.
   - **CRITICAL**: Capture the JSON output and extract the `command_id` field. Store this value - you MUST use it in the final step for track-complete.
   - Example: If output is `{"command_id": "abc-123", ...}`, store `command_id = "abc-123"`
   - Initialize error tracking: `script_errors = []`
   - **Standalone**: If telemetry script not found, skip this step entirely. Set `command_id = null`.
<!-- DEEP APPENDIX END -->

2. **Architecture Documentation Check** (MANDATORY):
   - Check for existing architecture documentation in each directory listed in `$ARCHITECTURE_DIRS` (module → root order)
   - Determine if documentation needs refresh based on significant codebase changes
   - Identify current branch context: the script works on any branch. On protected branches (main, master, develop, dev, staging, production, prod): global architecture only (no feature-specific context). On feature branches: global + feature-specific context.

3. **Data Collection** (MANDATORY):
   - Run `{SCRIPT}` from the repository root to collect raw architectural data
   - The script generates structured data for AI agent analysis
   - Data includes: project structure, technology indicators, patterns, security/integration signals

4. **AI Agent Architectural Analysis** (MANDATORY):

   - **Step 1: Scan Codebase** (Foundation for all analysis):
   Fully scan of the codebase and read and analyze all the files to gather all the information needed to generate the architecture documentation.
<!-- DEEP APPENDIX START -->
     * **Project Structure**: Identify directory layout, module organization, separation of concerns
     * **Entry Points**: Locate main application files, startup scripts, CLI entry points
     * **Dependencies**: Analyze package.json, requirements.txt, pom.xml, go.mod, Cargo.toml, etc.
     * **Architectural Patterns**: Detect MVC, microservices, layered architecture, domain-driven design
     * **Technology Stack**: Identify frameworks, libraries, build tools, runtime environment
     * **Components/Modules**: Map major components, their responsibilities, and interactions
     * **Configuration**: Locate and analyze config files (env vars, yaml, json, ini)
     * **Database/ORM**: Identify database connections, migration scripts, ORM setup
     * **API Layer**: Find API routes, controllers, endpoint definitions
     * **Integration Points**: Detect external service calls, message queues, webhooks, database connections, etc. to identify all the integration points in the codebase.
     * **Security Patterns**: Identify auth mechanisms, middleware, security headers
     * **Test Structure**: Locate test directories, test frameworks, coverage setup
     * **Build/Deploy**: Analyze CI/CD configs, Dockerfiles, deployment scripts
<!-- DEEP APPENDIX END -->

   - **Step 2**: Read and analyze the data-collection.md file generated by the script (cross-reference with codebase scan)
   - **Step 3**: Load raw data from `$ARCH_OUTPUT_DIR/data-collection.md` (enrich with scan findings)
   - **Step 4**: Transform raw data into structured architectural understanding using AI intelligence + codebase scan insights
   - **Step 5**: Generate strategic insights with business-focused architectural analysis based on actual code patterns
   - **Step 6**: Focus on high-level patterns discovered in scan: architectural style, technology decisions, component relationships
   - **Step 7**: Identify architectural risks and opportunities from codebase scan: security concerns, performance bottlenecks, integration challenges
   - **Step 8**: **Entity Discovery** (CRITICAL for QA workflow independence) - Use codebase scan to locate all entities:
     * Use your knowledge of the codebase and also scan the codebase for entity/model definitions based on detected language and the language-specific patterns:
<!-- DEEP APPENDIX START -->
       - **Python**: SQLAlchemy models (`class.*\(.*Base\)`, `__tablename__`), Django models (`class.*\(models\.Model\)`), Pydantic models
       - **JavaScript/TypeScript**: Mongoose schemas, Sequelize models, TypeORM entities, Prisma schemas
       - **PHP**: Eloquent models (Laravel), Doctrine entities
       - **Java/Kotlin**: JPA entities (`@Entity`), Hibernate entities
       - **Go**: Struct definitions with GORM tags
       - **Ruby**: ActiveRecord models
       - **C#**: Entity Framework models
<!-- DEEP APPENDIX END -->
     * Extract entity information:
       - Entity name and file location
       - Fields/properties with types
       - Relationships (foreign keys, associations)
       - Validation rules
       - Business purpose (infer from name and context)
     * Document ALL entities in complete catalog for QA fixture generation

5. **Global Architecture Documentation Generation** (MANDATORY):
   - **CRITICAL**: You must create these files using AI analysis + codebase scan insights, not just copy raw data
   - **System Analysis**: Create/update `$ARCH_OUTPUT_DIR/system-analysis.md` with full architectural overview
   - **Technology Stack**: Create/update `$ARCH_OUTPUT_DIR/technology-stack.md` with technology decisions and rationale
   - **Security Architecture**: Create/update `$ARCH_OUTPUT_DIR/security-architecture.md` with security patterns
   - **Integration Landscape**: Create/update `$ARCH_OUTPUT_DIR/integration-landscape.md` with integration points
   - **Data Architecture**: Create/update `$ARCH_OUTPUT_DIR/data-architecture.md` with entity catalog, data flow, caching
   - **Architectural Decisions**: Document ADRs in `$ARCH_OUTPUT_DIR/architectural-decisions/`

<!-- DEEP APPENDIX START -->
   **Data Architecture Detail** — include in data-architecture.md:
     * **Database patterns**: Database design patterns, normalization approach, indexing strategy
     * **Entity Catalog**: Complete list of ALL entities/models in codebase with:
       - Entity name and location (file path)
       - Entity type (database model, API resource, domain entity, DTO)
       - Primary fields and data types
       - Relationships to other entities (one-to-many, many-to-many, etc.)
       - Business purpose (what the entity represents)
     * **Caching strategies**: Cache layers, invalidation strategies, cache keys
     * **Data flow**: How data moves through the system
     * **Data validation**: Validation rules and constraints

   **D11 Dimension Additions** (add these sections to the docs above):

   In **system-analysis.md**, add:
   - `## Architectural Intent` -- WHY the system is designed this way; guiding philosophy; key constraints that shaped the design
   - `## Concurrency Model` -- Event loop, thread pool, actor model, async/await patterns; what's safe to parallelize
   - `## Migration & Evolution Strategy` -- What's being deprecated, target state, active migrations in progress
   - `## Performance / SLO / Capacity Budgets` -- Latency budgets per endpoint/service, throughput limits, cost constraints
   - `## Runtime / Deployment Topology` -- Where code runs (K8s, Lambda, ECS, VMs); environment constraints (memory, timeout, filesystem)

   In **component-architecture.md**, add:
   - `## Key Abstractions & Domain Vocabulary` -- Core building blocks with definitions; domain-specific terms and their precise meaning
   - `## Repo / Module Ownership Boundaries` -- Which team/repo/module owns each component; cross-boundary change protocol

   In **integration-landscape.md**, rename/expand:
   - `## Interface Contracts & Versioning` -- Covers ALL interface types: REST APIs, GraphQL, gRPC, events/messages, queue contracts, schema registries; versioning strategy per type; backward compatibility policy

   In **technology-stack.md**, add:
   - `## Dependency Policy` -- Approved dependencies, forbidden dependencies (and why), evaluation criteria, license restrictions

   In **data-architecture.md**, add:
   - `## State Management` -- Where state lives per component type; ephemeral vs persistent; client-side vs server-side; cache as state vs optimization
<!-- DEEP APPENDIX END -->

5a. **Create Grounding Context** (MANDATORY - Hard Gate for Full Workflow):

   **CRITICAL**: This artifact is REQUIRED for full workflow downstream commands (specify, plan, implement).

   **Lite Mode**: Grounding context is required when architecture context exists or the planned change has architectural signals. Lite no longer downgrades missing grounding context to a soft default when the same risk would block full mode.
   **Quickfix Mode**: Grounding context remains recommended but not required.

   **Monorepo/Workspace Support**: Use get_architecture_dirs() to determine correct location:
   - Call get_grounding_context_path() to find existing grounding context (if any)
   - If not found, create at module-level (preferred) or workspace root
   - Module-level: `<module>/.gobuildme/docs/technical/architecture/grounding-context.md`
   - Workspace root: `<workspace>/.gobuildme/docs/technical/architecture/grounding-context.md`
   - Single repo: `.gobuildme/docs/technical/architecture/grounding-context.md`

   Load template from `$GBM_ROOT/.gobuildme/templates/grounding-context-template.md` and create grounding-context.md with sections: (a) Existing Patterns, (b) Non-Patterns, (c) External References, (d) Design Decisions, (e) Complexity Baselines, (f-l) D11 dimensions.

<!-- DEEP APPENDIX START -->
   **a) Existing Patterns We Must Follow**:
      - For each architectural pattern found (MVC, repository, service layer, etc.):
        * Pattern name
        * File references (with line numbers)
        * When to use this pattern
        * Example: "Repository pattern: src/repositories/*.py - Use for ALL database access"

   **b) Non-Patterns (What NOT to Do)**:
      - Anti-patterns found in codebase that should NOT be replicated
      - Technical debt patterns being phased out
      - Example: "DON'T use direct SQLAlchemy queries in controllers (legacy pattern)"
      - If no anti-patterns found, write "None - no anti-patterns identified"

   **c) External References** (if provided in request.md):
      - User-provided documentation links
      - Confluence pages, design docs, API specs
      - WebFetch summary + key decisions extracted
      - If no external references provided, write "None - no external references provided"

   **d) Design Decisions We Must Respect** (REQUIRED - substantive content ≥3 lines):
      - Architectural constraints from constitution
      - Technology choices already made (languages, frameworks, libraries)
      - Integration patterns with external services
      - Example: "All API auth uses OAuth2 with tokens from src/auth/oauth.py"
      - This section MUST have actual decisions - cannot be marked "None/N/A"
<!-- DEEP APPENDIX END -->

<!-- DEEP APPENDIX START -->
   **e) Complexity Baselines** (for future comparison):
      - Extract representative features: **target minimum 3 when available; warn if fewer**
      - Recommend 10+ for diverse codebases - more baselines = better comparison accuracy
      - For each baseline feature:
        * Feature name
        * Files changed (count from git log or manual count)
        * Lines of code added (approximate from git diff --stat or manual estimate)
        * Complexity assessment (simple/medium/complex based on file count and interdependencies)
      - Example: "User registration: 4 files, ~200 LoC, medium complexity"
      - Note: LoC is approximate - use git log to find recent features and extract metrics
      - **If <3 features available**: WARN user about insufficient history but allow proceeding with explicit "Insufficient history" note in complexity baselines table
<!-- DEEP APPENDIX END -->

   **D11 Grounding Context Additions** (sections f through l):

<!-- DEEP APPENDIX START -->
   **f) Use exact heading `## Boundaries & Invariants`**:
      - Hard rules: forbidden imports, required patterns, data flow constraints
      - Format: "NEVER: <what>" / "ALWAYS: <what>" with `file:line` evidence
      - Minimum 3 rules for existing codebases
      - E.g., "NEVER: direct DB access outside repository layer -- src/repositories/ owns all queries"

   **g) Use exact heading `## Error Handling Philosophy`**:
      - Throw vs return Result vs error boundaries
      - Logging pattern for errors (structured JSON? trace_id?)
      - How errors propagate between layers
      - Retry/circuit-breaker policies

   **h) Use exact heading `## Testing Expectations`**:
      - Test pyramid shape (unit/integration/e2e ratios)
      - Mock policy: real DB in tests? Mock external services?
      - Fixture patterns, test naming conventions
      - What needs unit tests vs integration vs e2e per component type

   **i) Use exact heading `## Observability Contract`**:
      - What to log (structured JSON, trace_id, span conventions)
      - What to trace, what to metric (counters, histograms)
      - Alert thresholds if documented

   **j) Use exact heading `## Resilience / Failure / Rollback Model`**:
      - Retry policies per service; timeout budgets
      - Idempotency requirements; circuit-breaker patterns
      - Compensation/rollback strategies
      - E.g., "All payment operations MUST be idempotent with client-generated keys"

   **k) Use exact heading `## Configuration / Secrets / Feature-Flag Policy`**:
      - Config injection pattern (env vars, config service, SSM)
      - Secrets management (Vault, AWS Secrets Manager); no hardcoded values
      - Feature flags: provider, naming convention, lifecycle (create -> rollout -> cleanup)
<!-- DEEP APPENDIX END -->

   **l) Use exact heading `## Naming Conventions`**:
      - Structural naming patterns per layer (Controllers: *Controller, Services: *Service, Repos: *Repository)
      - File naming (kebab-case, snake_case, etc.)
      - Test naming (test_<module>_<behavior>.py)

5b. **Flow Diagrams — Call Paths** (Conditionally required: validated by `validate-architecture-docs.sh` when codebase has source files AND `.architecture-meta.yaml` lists `flow-diagrams.md`):

<!-- DEEP APPENDIX START -->
   Trace actual call paths from entry points (from `## Entry Points` in data-collection.md) through layers.
   Generate Mermaid flowcharts for **critical paths** (max 5-7):
   - Request lifecycle (API → middleware → handler → service → store → response)
   - Data pipeline (input → parse → validate → transform → persist)
   - Error handling (exception → catch → retry/circuit-breaker → fallback)
   - Auth flow (if detected)
   - Config resolution (if detected)

   Every diagram node MUST reference `file_path[:symbol]` (e.g., `api/routes.py:create_user`).
   All Mermaid diagrams use: `%%{init: {'theme': 'base', 'themeVariables': { 'nodeBorder': 'none'}}}%%`

   Output: `$ARCH_OUTPUT_DIR/flow-diagrams.md` → `## Call Path Diagrams`
<!-- DEEP APPENDIX END -->

5c. **Decision & State Diagrams** (MANDATORY when codebase has source files):

<!-- DEEP APPENDIX START -->
   **Decision flows** (from branching/strategy patterns):
   - Strategy/provider selection, config resolution chains, factory methods
   - Derived from code: `if/elif/else` chains, strategy patterns, factory functions
   - Mermaid flowcharts with diamond decision nodes

   **State machines** (from `## State Patterns` in data-collection.md):
   - Pipeline states (PENDING → PROCESSING → COMPLETED/FAILED)
   - Circuit breaker states, session lifecycle
   - Mermaid `stateDiagram-v2`

   Output: `flow-diagrams.md` → `## Decision Flows` and `## State Machines`
<!-- DEEP APPENDIX END -->

5d. **Sequence Diagrams & Agentic Behavior** (when applicable):

<!-- DEEP APPENDIX START -->
   **Sequence diagrams**:
   - Cross-service calls, async workflows, external API integrations
   - Participants labeled with actual module/file names (`file_path[:symbol]`)

   **Agentic behavior** (if AI patterns detected):
   - Detect: `langchain`, `llama_index`, `openai`, `anthropic`, `litellm`, `autogen`, `crewai`, agent/tool/chain classes, prompt templates
   - Document: agent entry points, tool registrations, LLM call flows, retry/fallback, human-in-the-loop
   - If no agent patterns: skip subsection entirely

   Output: `flow-diagrams.md` → `## Sequence Diagrams` and `## Agentic Workflows`
<!-- DEEP APPENDIX END -->

5e. **Module-Level Architecture** (monorepo only — skip for single repos):

<!-- DEEP APPENDIX START -->
   For each module from `## Monorepo Modules` in data-collection.md:
   - Internal structure, public API surface, dependencies on siblings, key patterns, entry points
   - Include required metadata: `module_path: <relative/path/from-gobuildme-root>` (frontmatter or first section)
   - Each module doc ≤50 lines, table-heavy

   Output: `$ARCH_OUTPUT_DIR/module-architecture/<module-name>.md`
   Single repos: skip (use existing `component-architecture.md`)
<!-- DEEP APPENDIX END -->

5f. **Dependency Graph** (Conditionally required: validated by `validate-architecture-docs.sh` when listed in `.architecture-meta.yaml`):

<!-- DEEP APPENDIX START -->
   - Mermaid graph from `## Import Graph` + `## Monorepo Modules` in data-collection.md
   - Color-code by layer (presentation, business, data, infrastructure)

   Output: `$ARCH_OUTPUT_DIR/dependency-graph.md`
<!-- DEEP APPENDIX END -->

6. **Architecture Metadata & Summary Generation** (MANDATORY for lite/quickfix workflows):

   **a) Create `.architecture-meta.yaml`** in `$ARCH_OUTPUT_DIR/` with: version, last_generated, git_repo_root, git_commit, git_branch, and `documents:` list of every architecture file generated in this run. The validator uses this list to enforce conditional requirements.

   **b) Create `architecture-summary.md`** in `$ARCH_OUTPUT_DIR/` (≤100 lines HARD CAP): Information-dense tables and bullets only, no prose. Enough context for quickfix/lite workflows.

<!-- DEEP APPENDIX START -->
   **`.architecture-meta.yaml` format**:
   ```yaml
   version: 1
   last_generated: "{current ISO 8601 timestamp}"
   git_repo_root: "{absolute path to git root from `git rev-parse --show-toplevel`}"
   git_commit: "{full commit SHA from `git rev-parse HEAD`}"
   git_branch: "{current branch from `git rev-parse --abbrev-ref HEAD`}"
   documents:
     - system-analysis.md
     - technology-stack.md
     - security-architecture.md
     - integration-landscape.md
     - data-architecture.md
     - component-architecture.md
     - architecture-summary.md
     - grounding-context.md
     - flow-diagrams.md
     - dependency-graph.md
   ```

   **`architecture-summary.md` template**:
   ```markdown
   # Architecture Summary
   **Project**: {project name} | **Repo**: {repo path} | **Updated**: {date} ({commit_short})

   ## Structure (≤10 rows)
   | Area | Path | Purpose | Owner |
   |------|------|---------|-------|
   | {area} | {path} | {purpose} | {team/layer} |

   ## Stack (≤8 rows)
   | Layer | Tech | Version | Notes |
   |-------|------|---------|-------|
   | {layer} | {tech} | {version} | {notes} |

   ## Critical Paths (≤10 bullets)
   - `{path}` → {reason it's critical, e.g., "Security-sensitive, requires full workflow"}

   ## Integration Points (≤8 bullets)
   - {Service} → {Purpose} → {Key config/env var}

   ## Rules of Thumb (≤10 bullets)
   - {Pattern/convention, e.g., "Services throw, controllers catch"}

   ## Critical Rules (D11 distilled, ≤15 bullets)
   <!-- Distilled from grounding-context.md dimensions 16, 17, 19, 23, 27, 28.
        Format: ALWAYS/NEVER + rule + dimension reference.
        This section surfaces the most agent-critical rules for fast-load. -->
   - NEVER: {invariant from dim 16, e.g., "direct DB access outside repository layer"}
   - ALWAYS: {rule from dim 17, e.g., "structured JSON logging with trace_id"}
   - ALWAYS: {rule from dim 19, e.g., "integration tests for cross-service calls"}
   - NEVER: {rule from dim 28, e.g., "hardcoded secrets or config values"}

   ## Testing Runbook (≤8 bullets)
   - {Test type}: `{command}`
   ```

   **Summary Requirements**:
   - **HARD CAP**: 100 lines total (Structure ≤10 rows, Stack ≤8 rows, each bullet section ≤10 items)
   - **Information-dense**: Tables and bullets only, no prose
   - **Actionable**: Enough context for quickfix/lite workflows to make informed decisions
   - **Critical Paths**: Files/directories that should NOT be touched by quickfix (require full workflow)
<!-- DEEP APPENDIX END -->

7. **Feature-Specific Context** (If on feature branch):
   - Create feature-context.md, impact-analysis.md, and decisions.md in `$FEATURE_DIR/docs/technical/architecture/` using AI analysis + codebase scan insights.
<!-- DEEP APPENDIX START -->
   - **CRITICAL**: You must create these files using AI analysis + codebase scan insights of how the feature fits into the overall architecture
   - **Feature Architecture Context**: Create/update `$FEATURE_DIR/docs/technical/architecture/feature-context.md` with feature-specific considerations based on actual codebase patterns
   - **Architectural Impact Analysis**: Create/update `$FEATURE_DIR/docs/technical/architecture/impact-analysis.md` with impact assessment on existing architecture discovered in scan
   - **Feature-Specific Decisions**: Create/update `$FEATURE_DIR/docs/technical/architecture/decisions.md` with feature-specific architectural decisions aligned with scanned patterns
   - **Integration Points**: Document in feature-context.md how feature integrates with existing components and services found in codebase scan
<!-- DEEP APPENDIX END -->

8. **Project Context Refresh** (refresh `project-context.md` when re-running architecture):

   Create `$GBM_ROOT/.gobuildme/memory/project-context.md` from template if absent; refresh if stale relative to architecture docs.
<!-- DEEP APPENDIX START -->
   The file is the mid-level project state artifact — it sits between the constitution (principles) and grounding-context (code patterns). It is auto-loaded by request/specify/plan/implement when present.

   **When to create it** (first run on an existing codebase, or if file is absent):
   ```bash
   if [ ! -f "$GBM_ROOT/.gobuildme/memory/project-context.md" ]; then
       cp "$GBM_ROOT/.gobuildme/templates/project-context-template.md" \
          "$GBM_ROOT/.gobuildme/memory/project-context.md"
       echo "✅ project-context.md created — fill in: Active Epics, Known Tech Debt, Live Integration Points"
   fi
   ```

   **When to refresh it** (re-running architecture, or after prompt below):
   - Check if `project-context.md` exists and is older than the most recently updated architecture file
   - If stale (older than any architecture doc generated in this run), prompt: `project-context.md may be stale (last updated: {date}). Refresh now? [y/N]`
   - On yes (or if file is absent and codebase is not new): update from current codebase state:
     - **Active Epics**: scan `$GBM_ROOT/.gobuildme/specs/` for in-progress feature directories
     - **Live Integration Points**: cross-reference `integration-landscape.md` generated in step 1-6
     - **Tech Debt**: surface HIGH-severity items from `system-analysis.md` if found
   - Leave `## Team Conventions` and `## Context Refresh Triggers` sections for human review — do not overwrite with AI-generated content

   **Skip criteria** (do not create or update if):
   - Project is brand new (no existing specs or architecture docs in prior run)
   - `project-context.md` was updated less than 24 hours ago (already fresh)
<!-- DEEP APPENDIX END -->

**CODE-AS-TRUTH ENFORCEMENT (MANDATORY)**: All claims must cite `file_path[:symbol]`. Versions from dependency files, not memory. Diagrams use actual paths.
<!-- DEEP APPENDIX START -->
Citation contract: `file_path[:symbol]` (e.g., `src/api/routes.py:create_user`, `pyproject.toml`)
1. Every architectural claim MUST cite at least one `file_path[:symbol]`
2. Diagram nodes MUST use actual `file_path[:symbol]`, not abstract labels
3. Pattern claims require at least one concrete file reference
4. Versions come from dependency files (pyproject.toml, package.json), not memory
5. Module dependencies come from import analysis, not assumption
6. The verification step mechanically validates the `file_path` portion exists on disk
7. Root-level files (e.g., `pyproject.toml`, `Makefile`) are valid citations without a directory prefix — the validator accepts them when the file exists at the repo root
<!-- DEEP APPENDIX END -->

8. **Validation and Quality Assurance** (MANDATORY):
   - **8a. Run validator**: Execute `validate-architecture-docs.sh` and capture output. Pass `--ci` in CI environments.
   - **8b-8e**: Semantic checks, diagram completeness, cross-doc consistency, hallucination scan.
   - Verify file existence, content quality, consistency, integration readiness, and completeness.
<!-- DEEP APPENDIX START -->
   - **8a detail**:
     ```bash
     set +e
     validator_output="$(.gobuildme/scripts/bash/validate-architecture-docs.sh "$@" 2>&1)"
     validator_rc=$?
     set -e
     ```
     Pass `--ci` when running in a CI environment. The script auto-detects strict mode from protected branches otherwise.
   - **8b. Semantic checks**: Re-read key source files, confirm claims match code
   - **8c. Diagram completeness**: Every entry point has at least one flow diagram
   - **8d. Cross-doc consistency**: tech-stack and system-analysis don't contradict
   - **8e. Hallucination scan**: Verify ADR references, pattern claims have file evidence
   - **File Existence Check**: Verify all required architecture files were created (including new artifacts: `flow-diagrams.md`, `dependency-graph.md`, `module-architecture/`)
   - **Content Quality Check**: Ensure files contain meaningful architectural insights, not just raw data
   - **Consistency Check**: Verify feature-specific context aligns with global architecture
   - **Integration Readiness**: Confirm documentation format is compatible with downstream commands
   - **Completeness Check**: Ensure all architectural aspects from the scope are covered

   **Verification Gate Policy**:

   Precedence rule: `protected_branch` flag promotes interactive to CI-like behavior.
   A run is "strict" when: `--ci` flag passed to validator OR `$CI` env var is non-empty OR on a protected branch (canonical 7-branch set: `main|master|develop|dev|staging|production|prod`).

   | Mode     | Strict (CI or protected branch) | Non-strict (interactive, feature branch) |
   |----------|----------------------------------|------------------------------------------|
   | Full     | script errors → BLOCK, warnings → log | script errors → BLOCK, warnings → continue |
   | Lite     | script errors → BLOCK, warnings → log | script errors → LOG (continue), warnings → continue |
   | Quickfix | skip validation entirely         | skip validation entirely                  |
   | Setup    | script errors → BLOCK            | script errors → BLOCK + suggest re-run   |
<!-- DEEP APPENDIX END -->

8.5. **Skill-based architecture documentation validation** (after script validation):

   - Load and run `gbm-validate-architecture-docs` skill. Merge findings with Step 8 results.
<!-- DEEP APPENDIX START -->
   - Load from `$SKILLS_DIR/gbm-validate-architecture-docs/SKILL.md` or `skills/gbm-validate-architecture-docs/SKILL.md`
   - Validates D11 dimension coverage (presence, non-placeholder, substantive content)
   - Validates semantic quality (completeness, consistency, boundary ownership)
   - NOTE: Skip `architecture-index.json` freshness check here -- retrieval artifacts are generated in deterministic Step 9.5 after this step
   - Read the skill's `## Validation Summary` section; note caveats if WARN/FAIL
   - Merge skill findings with script validation results from Step 8
   - If skill not found: warn `"gbm-validate-architecture-docs skill not found -- skipping"` and continue
<!-- DEEP APPENDIX END -->

9. **Architecture Accuracy Guidelines** (CRITICAL):

   Enforce code-as-truth: verify auth classification (providers vs methods), data storage (direct connections only), ADR existence before referencing.
<!-- DEEP APPENDIX START -->
   **Authentication Classification:**
   - **Identity PROVIDERS** = WHO authenticates (Okta, Auth0, Keycloak, internal user service)
   - **Authentication METHODS** = HOW users authenticate (Password, Magic Links, MFA, SSO, OAuth flow)
   - **CRITICAL**: Magic Links is a METHOD, not a provider. List it under authentication methods, NOT identity providers.
   - Example: "Auth0 (provider) with Magic Link + Password methods" - NOT "Magic Links (Identity Provider)"

   **Data Storage Documentation:**
   - Only list databases the app connects to DIRECTLY
   - Check dependencies for database drivers (psycopg2, mysql2, mongoose, pg, typeorm, prisma)
   - If NO database drivers found: Document as "API-based persistence" or "Data persisted via [Service] API"
   - Example: "Data persisted via Classy APIv2" NOT "PostgreSQL (via API)" - the app doesn't connect to PostgreSQL directly
   - When unsure: Trace data persistence code to verify actual connection vs API call

   **ADR Documentation Guidelines (CRITICAL - NO HALLUCINATION):**
   - **Only reference ADRs that EXIST**: Before listing an ADR in system-analysis.md, verify the file exists in `$ARCH_OUTPUT_DIR/architectural-decisions/`
   - **Status must match reality**: Only mark ADR as "Created"/"Accepted" if the actual ADR-XXX.md file has been created
   - **Planned vs Documented**: Future/planned ADRs go in a "Future ADRs" section in the README, NOT in system-analysis.md as "Created"
   - **Detection**: Run `ls $ARCH_OUTPUT_DIR/architectural-decisions/` to see which ADRs actually exist
   - **DO NOT**: List ADR-002, ADR-003, etc. as "Created/Accepted" if only ADR-001.md exists

   **Accuracy Checklist (Human Review Recommended):**
   - [ ] Identity Providers are actual providers (not methods or protocols)
   - [ ] Databases listed only if app has direct connection (drivers in dependencies)
   - [ ] Each listed integration is actually USED in code (not just referenced)
   - [ ] Versions match dependency files (package.json, requirements.txt, composer.json)
   - [ ] Architectural style matches actual codebase structure
   - [ ] ADRs listed as "Created/Accepted" have actual files in architectural-decisions/
<!-- DEEP APPENDIX END -->

- **CRITICAL**: Use the EXACT `command_id` value you captured in step 1. Do NOT use a placeholder or fake UUID.

9.5. **Generate architecture index and dimension shards** (D8 + D14):

   After all canonical architecture docs are generated and validated, run the deterministic retrieval builder:
<!-- DEEP APPENDIX START -->
   ```bash
   gobuildme architecture build-retrieval --output-dir "$ARCH_OUTPUT_DIR"
   ```

   **Builder contract**:
   - Generates `$ARCH_OUTPUT_DIR/architecture-index.json`
   - Generates `$ARCH_OUTPUT_DIR/dimensions/<id>-<name>.md`
   - Uses canonical architecture docs as input only; do not hand-edit retrieval artifacts
   - Updates `.architecture-meta.yaml` when it already exists so `documents:` includes `architecture-index.json` and `dimensions/`
   - Emits machine-readable warnings/errors; surface them in command completion output instead of silently ignoring them

   **Standalone note**:
   - In standalone mode, `architecture-context.json` in `$ARCH_OUTPUT_DIR` gives the builder the source-root context
   - Do not re-run `gobuildme architecture analyze` here; run the retrieval builder after the canonical docs exist
<!-- DEEP APPENDIX END -->

10. Track command complete and trigger auto-upload:
   - Run `post-command-hook.sh` with `--command "gbm.architecture"`, `--status`, `--command-id`, `--feature-dir`, `--results` flags.
<!-- DEEP APPENDIX START -->
   - Prepare results JSON per schema `$GBM_ROOT/.gobuildme/docs/technical/telemetry-schemas.md#gbm-architecture` (include error details if command failed)
   - Run `.gobuildme/scripts/bash/post-command-hook.sh --command "gbm.architecture" --status "success|failure" --command-id "$command_id" --feature-dir "$SPEC_DIR" --results "$results_json" --quiet` (add `--error "$error_msg"` if failures occurred)
   - This handles both telemetry tracking AND automatic spec upload (if enabled in config.yaml)
   - If track-complete fails with "Command ID not found", you used the wrong command_id. Go back and check step 1 output.
<!-- DEEP APPENDIX END -->

<!-- DEEP APPENDIX START -->
**Global Architecture Documentation Output:**
- **System Analysis**: Information-dense architectural documentation covering style, patterns, and design decisions
- **Technology Stack**: Information-dense technology stack with rationale for choices
- **Security Architecture**: Authentication mechanisms, authorization patterns, security boundaries
- **Integration Landscape**: External services, APIs, communication protocols, data flows
- **Component Architecture**: Major system components and their relationships
- **Data Architecture**: Database patterns, caching strategies, data flow analysis
- **Scalability Patterns**: Performance optimizations, scaling approaches, resilience patterns
- **Deployment Architecture**: Containerization, orchestration, CI/CD, operational patterns
- **Project Context**: `$GBM_ROOT/.gobuildme/memory/project-context.md` — created if absent; refreshed if stale relative to architecture docs (active epics, tech debt, integration points)

**Feature-Specific Architecture Context Output:**
- **Feature Architecture Context**: How the feature aligns with global architecture
- **Architectural Impact Analysis**: Changes the feature will make to system architecture
- **Integration Requirements**: How the feature integrates with existing components
- **Security Considerations**: Security implications specific to the feature

**Command Integration Benefits:**
- **`/gbm.specify`**: Uses architecture context to create architecturally-aligned specifications
- **`/gbm.plan`**: Incorporates architectural constraints and patterns into implementation plans
- **`/gbm.implement`**: Generates code following established architectural patterns
- **`/gbm.verify`**: Creates tests that validate architectural boundaries and integration points
- **`/gbm.review`**: Reviews code for architectural compliance and pattern adherence
- **`/gbm.push`**: Validates architectural compliance before deployment
<!-- DEEP APPENDIX END -->

**Completion Report** (MANDATORY - Use this exact format):
<!-- DEEP APPENDIX START -->
## Architecture Analysis Complete

### Global Architecture Documentation
- **Status**: ✅ Created/Updated | ❌ Failed | ⚠️ Partial
- **System Analysis**: Path to system-analysis.md
- **Technology Stack**: Path to technology-stack.md
- **Security Architecture**: Path to security-architecture.md
- **Integration Landscape**: Path to integration-landscape.md
- **Architecture Meta**: Path to .architecture-meta.yaml (for freshness detection)
- **Architecture Summary**: Path to architecture-summary.md (for lite/quickfix workflows)
- **Project Context**: Path to project-context.md | ✅ Created | ✅ Refreshed | ⚠️ Skipped (new project / already fresh) | ❌ Failed

### Feature-Specific Context (if on feature branch)
- **Status**: ✅ Created | ❌ Failed | ⚠️ Partial | N/A (main branch)
- **Feature Context**: Path to feature-context.md
- **Impact Analysis**: Path to impact-analysis.md
- **Feature Decisions**: Path to decisions.md

### Key Architectural Insights
- **Primary Architecture Pattern**: [e.g., MVC, Microservices, Layered]
- **Technology Stack**: [e.g., Laravel/PHP, React/TypeScript, MySQL]
- **Critical Integration Points**: [e.g., Payment Gateway, Auth Service]
- **Security Approach**: [e.g., JWT + OAuth2, RBAC]
- **Scalability Considerations**: [e.g., Horizontal scaling, Caching strategy]

### Command Integration Status
- **Ready for /gbm.specify**: ✅ Yes | ❌ No - [reason]
- **Ready for /gbm.plan**: ✅ Yes | ❌ No - [reason]
- **Ready for /gbm.implement**: ✅ Yes | ❌ No - [reason]
<!-- DEEP APPENDIX END -->

**Next Steps** (always print at the end):
- **For New Features** (most common): Use `/gbm.request` to capture feature requests, then `/gbm.specify` to create specifications with architectural context
- **For Existing Feature Work**: If already on a feature branch with request.md, use `/gbm.specify` to create detailed specifications
<!-- DEEP APPENDIX START -->
- **For Implementation Planning**: Use `/gbm.plan` to create implementation plans respecting architectural constraints
- **For Architecture Validation**: Use `/gbm.review` with architecture validation focus to enforce architectural boundaries
- **For Architecture Updates**: Re-run `/gbm.architecture` when significant architectural changes occur
- **Optional - Verify Architecture Claims**: If architecture documentation includes technical claims (performance, scalability, framework capabilities), run `/gbm.fact-check $ARCH_OUTPUT_DIR/system-analysis.md` to verify authoritative sources

**Recommended Workflow After Architecture**:
- Constitution (WHY) → Persona (WHO) → Architecture (WHAT) → **Request (CAPTURE)** → Specify (DETAIL) → Plan (HOW)

## Optional: Architecture Repository Upload

After generating architecture documentation, you can optionally upload the docs to the centralized repository:

→ `/gbm.upload-spec` - Upload architecture docs to S3 for cross-project analysis

*Requires AWS credentials. Use `--dry-run` to validate access first.*
<!-- DEEP APPENDIX END -->

Next Steps (always print at the end):

Read `.gobuildme/config.yaml` and inspect `harness.execution_mode` before presenting final routing guidance.

**Autonomous mode**:
- Continue directly into the mandatory next `/gbm.*` phase in the same turn when architecture passed and no true blocker class or gate failure exists.
- Do **not** treat a reminder to review architecture docs as an approval boundary in this mode.
- Use the routing above to choose the continuation: `/gbm.request`, `/gbm.specify`, or `/gbm.plan` as applicable to the current artifact state.

**Human-in-the-loop mode**:
- Review the generated architecture content for alignment, completeness, and correctness before running the next command.
- Running the next command counts as approval + responsibility acceptance; no extra confirmation prompt is required.

**Not ready?**
- Manually edit architecture documentation in `$ARCH_OUTPUT_DIR/`
- Re-run `/gbm.architecture` to regenerate from updated codebase
- Run `/gbm.validate-architecture` to check boundary compliance
