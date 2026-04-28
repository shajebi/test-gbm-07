---
artifact_type: implementation-summary
feature: vanguard-ai-website
created_timestamp: "2026-04-27T20:30:00Z"
---

# Implementation Summary — vanguard-ai-website

## Overview

Greenfield Next.js 14 App Router marketing site for Vanguard AI agency. Three surfaces implemented: landing page, public blog, and hidden AI studio. All persistence in Postgres 16 via Drizzle ORM.

## Locked Decision Implementation Record

### Execution Mode
Decision: **autonomous**
Implementation: Full workflow executed autonomously from `/gbm.request` through `/gbm.implement` without human-in-the-loop stops. All phases chained per locked decision constraint.

### Discovery Opt-In
Decision: **false**
Implementation: No gbm-idea-refine or gbm-context-probe skills were invoked. PRD at `docs/vanguard-ai-website-prd.md` provided complete specification; discovery was skipped per locked constraint.

### PR Scope
Decision: **standalone PR for vanguard-ai-website feature**
Implementation: All 50 implementation tasks delivered in a single branch (`main`). No epic slicing applied. All surfaces (landing, blog, studio) delivered together as one self-contained PR.

### ORM
Decision: **Drizzle ORM + drizzle-kit**
Implementation: `drizzle-orm` with `postgres-js` driver used for all DB queries. `drizzle-kit` used for schema migrations (`npm run db:migrate`). Schema defined in `lib/db/schema.ts`. Client singleton in `lib/db/index.ts`.

### YouTube Transcript
Decision: **youtube-transcript npm package (no API key required)**
Implementation: `youtube-transcript` npm package used in `lib/studio/fetchContent.ts` to fetch transcripts from YouTube URLs without OAuth. Error fallback returns user-facing message when transcript is unavailable.

### OpenAI Model
Decision: **gpt-4o-mini configurable via OPENAI_MODEL env var**
Implementation: `lib/studio/generatePost.ts` uses `process.env.OPENAI_MODEL ?? 'gpt-4o-mini'` as the model identifier. Input capped at 8000 tokens. OPENAI_API_KEY required env var; documented in `.env.example`.

### Ports
Decision: **Next.js on 6700, Postgres on 6732**
Implementation: `package.json` dev script uses `-p 6700`. `docker-compose.yml` exposes Postgres on host port `6732` (mapped from container 5432). Both documented in `.env.example` and `NEXT_PUBLIC_BASE_URL`.

### SSRF Protection
Decision: **pre-fetch DNS resolution + RFC-1918 IP block via dns.promises.lookup**
Implementation: `lib/studio/ssrfGuard.ts` resolves hostname via `dns.promises.lookup` before any HTTP fetch. Blocks RFC-1918 addresses (10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16) and loopback (127.0.0.0/8, ::1). Returns 400 "URL not allowed" if blocked; no outbound request made.

### Studio Noindex
Decision: **X-Robots-Tag: noindex response header on /studio route**
Implementation: `next.config.mjs` configures response headers for `/studio` and `/studio/:path*` to include `X-Robots-Tag: noindex`. Studio is not linked from public navigation components.

## Surfaces Implemented

| Surface | Route | Key Files |
|---------|-------|-----------|
| Landing | `/` | `app/page.tsx`, `components/landing/` |
| Blog list | `/blog` | `app/blog/page.tsx` |
| Blog post | `/blog/[slug]` | `app/blog/[slug]/page.tsx`, `components/blog/` |
| Studio | `/studio` | `app/studio/page.tsx`, `lib/studio/` |

## API Routes

| Route | Handler |
|-------|---------|
| `POST /api/reactions` | `app/api/reactions/route.ts` |
| `POST /api/comments` | `app/api/comments/route.ts` |
| `POST /api/leads` | server action via `lib/actions/leads.ts` |
| `POST /api/waitlist` | server action via `lib/actions/waitlist.ts` |

## Database Schema

Tables: `posts`, `leads`, `waitlist`, `comments`, `reactions` — defined in `lib/db/schema.ts` via Drizzle ORM. Migrations in `drizzle/` directory.

## E2E Test Coverage

All 8 EST suites implemented in `tests/e2e/`:
- EST-01..EST-02: `tests/e2e/landing.spec.ts`
- EST-03..EST-04, EST-08: `tests/e2e/blog.spec.ts`
- EST-05..EST-07: `tests/e2e/studio.spec.ts`
