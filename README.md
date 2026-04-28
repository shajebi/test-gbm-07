# Vanguard AI Website

Marketing website for Vanguard AI — an AI consulting agency. Built with Next.js 14 App Router, TypeScript 5 strict mode, Tailwind CSS, Drizzle ORM, and Postgres.

## Stack

| Layer | Technology |
|---|---|
| Framework | Next.js 14 App Router |
| Language | TypeScript 5 (strict) |
| Styling | Tailwind CSS v3 + design tokens |
| ORM | Drizzle ORM + drizzle-kit |
| Database | Postgres 16 (Docker, port 6732) |
| AI | OpenAI SDK (gpt-4o-mini) |
| E2E Tests | Playwright |
| Port | 6700 (dev + test) |

## Prerequisites

- Node.js 20+
- Docker (for Postgres)
- An OpenAI API key (for the studio page)

## Setup

```bash
# 1. Copy environment variables
cp .env.example .env.local
# Edit .env.local and fill in your OPENAI_API_KEY

# 2. Install dependencies
npm install

# 3. Start Postgres
docker compose up -d

# 4. Run migrations
npm run db:migrate

# 5. Start the dev server
npm run dev
```

The app runs at **http://localhost:6700**.

## Environment Variables

| Variable | Required | Description |
|---|---|---|
| `DATABASE_URL` | Yes | Postgres connection string |
| `OPENAI_API_KEY` | Yes (for studio) | OpenAI API key |
| `OPENAI_MODEL` | No | Model override (default: `gpt-4o-mini`) |
| `NEXT_PUBLIC_BASE_URL` | Yes | Public base URL for OG tags and sharing |

## Routes

| Route | Description |
|---|---|
| `/` | Marketing landing page |
| `/blog` | Blog post list (published posts) |
| `/blog/[slug]` | Blog post detail with comments, reactions, OG meta |
| `/studio` | Hidden AI post generator (not linked from nav) |

## Make Targets

```bash
make dev          # Start dev server
make build        # Production build
make db-up        # Start Postgres in Docker
make db-down      # Stop Postgres
make db-migrate   # Run migrations
make db-studio    # Open Drizzle Studio
make test-e2e     # Run Playwright E2E tests
make lint         # ESLint
make type-check   # TypeScript type check
make setup        # Full setup: install + db-up + db-migrate
```

## E2E Tests

Tests require a running dev server and Postgres. The `playwright.config.ts` starts the dev server automatically.

```bash
# Run all E2E tests
npm run test:e2e

# Run a specific suite
npx playwright test tests/e2e/landing.spec.ts
npx playwright test tests/e2e/blog.spec.ts
npx playwright test tests/e2e/studio.spec.ts
```

The studio YouTube generation test (`EST-05`) is skipped unless `OPENAI_API_KEY` is set.

## Design System

See [docs/DESIGN.md](docs/DESIGN.md) for the complete visual design specification (color tokens, typography, component rules).

## Architecture

### Data Model

- **posts** — blog posts with slug, title, body (markdown), excerpt, publishedAt
- **leads** — contact form submissions
- **waitlist** — email waitlist (unique constraint, idempotent upsert)
- **comments** — post comments with authorName and body
- **reactions** — emoji reactions per visitor per post (toggle logic)

### SSRF Protection

The studio page validates all submitted URLs via `lib/ssrf.ts`:
1. Parses the URL and checks protocol (http/https only)
2. Rejects localhost and loopback addresses directly
3. DNS-resolves the hostname and blocks any RFC-1918 or loopback IP addresses

### Security

- Input sanitization: react-markdown + rehype-sanitize for all markdown rendering
- SSRF guard on all external URL fetches in the studio
- X-Robots-Tag: noindex on all /studio routes (via next.config.ts headers)
- No authentication required; studio access is URL-only as specified
