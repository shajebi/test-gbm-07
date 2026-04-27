# Development Environment

> This file tells AI agents how to run the application.
> It is the project-level source of truth for install, run, test, build, and lint commands.
> It is read during `/gbm.implement` and `/gbm.qa.implement` orientation.
> Project-level locked decisions from `/gbm.request`, `/gbm.clarify`, `/gbm.specify`, and `/gbm.plan` should be promoted here when they define tooling, runtime, service topology, or execution commands.
> Feature-local decisions that do not change how the project is built or run should remain only in `decisions.md`.

## Technology Stack
- **Languages & Runtimes**: [APP_LANGS]
  <!-- Example: Node.js 18+, Python 3.11+, Go 1.21+ -->
- **Frameworks & Libraries** (approved): [APP_FRAMEWORKS]
  <!-- Example: Express.js, FastAPI, Gin; React 18+, Vue 3+ -->
- **Database Technologies**: [DATABASE_STACK]
  <!-- Example: PostgreSQL 14+, Redis for caching, Elasticsearch for search -->

## How to Run

```bash
# Development server
[DEV_SERVER_COMMAND]
<!-- Example: npm run dev, python manage.py runserver, go run ./cmd/server -->

# Run tests
[TEST_COMMAND]
<!-- Example: npm test, pytest, go test ./..., make test -->

# Build for production
[BUILD_COMMAND]
<!-- Example: npm run build, python setup.py build, go build -o bin/app -->

# Lint/format check
[LINT_COMMAND]
<!-- Example: npm run lint, ruff check ., golangci-lint run -->
```

## Prerequisites
- **Runtime**: [RUNTIME_VERSION]
  <!-- Example: Node.js 18+, Python 3.11+, Go 1.21+ -->
- **Package Manager**: [PACKAGE_MANAGER]
  <!-- Example: npm 9+, poetry 1.5+, uv, go modules -->
- **Environment Variables**: See `.env.example`

## Required Environment

| Type | Name | Required | Details |
|---|---|---|---|

## Quick Start

```bash
# 1. Install dependencies
[INSTALL_COMMAND]
<!-- Example: npm install, poetry install, go mod download -->

# 2. Set up environment
[ENV_SETUP_COMMAND]
<!-- Example: cp .env.example .env, source .envrc -->

# 3. Start development
[START_COMMAND]
<!-- Example: npm run dev, make dev, docker-compose up -->
```

## Agent Execution Contract
- **Operational Source of Truth**: This runbook is authoritative for install, env-setup, run, test, build, lint, and container commands once populated.
- **Bootstrap / Scaffolding Strategy**: [BOOTSTRAP_STRATEGY]
  <!-- Example: Prefer approved ecosystem-native generators/initializers inferred from package manager and repo signals; hand-author only when needed -->
- **Approved Bootstrap Tooling**: [BOOTSTRAP_TOOLING]
  <!-- Example: package-manager-native init/create/new commands or project scaffolding tools already approved by the repo -->
- **Manual Manifest Authoring Policy**: [MANUAL_MANIFEST_POLICY]
  <!-- Example: Allowed only when the approved generator cannot express the required layout or settings; document the reason in implementation notes -->
- **Operational Sync Rule**: If implementation changes install/run/test/build/lint/container workflow, update this runbook before marking the feature complete.

## System Architecture
- **Service Architecture**: [SERVICE_ARCHITECTURE]
- **Layering & Domain Boundaries**: [LAYERS_RULES]
  - **Forbidden couplings**: [FORBIDDEN_COUPLINGS]
- **Data Storage & Messaging**: [DATA_MESSAGING]

## Infrastructure & Operations
- **Deployment & Runtime**: [DEPLOY_RUNTIME]
- **Observability Standards**: [OBSERVABILITY]
  <!-- OPTIONAL -->
- **Performance & SLO Budgets**: [PERF_SLOS]
  <!-- OPTIONAL -->
- **Compatibility & Migration Policy**: [COMPAT_POLICY]
  <!-- OPTIONAL -->
