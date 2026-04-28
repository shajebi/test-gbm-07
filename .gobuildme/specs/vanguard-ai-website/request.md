---
artifact_type: request
feature: vanguard-ai-website
created_timestamp: "2026-04-27T18:05:44Z"
created_by: "Saeed Hajebi"
workflow_mode: full
execution_mode: autonomous
---

# Feature Request — vanguard-ai-website

## Summary

Build the Vanguard AI marketing website — a greenfield Next.js 14 App Router application with TypeScript, Tailwind CSS, Postgres persistence, and an OpenAI-powered hidden blog-generator studio. Three surfaces: marketing landing page, public blog, and hidden AI studio.

## Goals

- Deliver a production-ready marketing site for Vanguard AI agency
- Capture leads and waitlist signups with idempotent email upsert
- Publish blog posts stored in Postgres with markdown rendering
- Enable anonymous reader engagement via emoji reactions and comments
- Provide a hidden studio for AI-assisted blog post generation from URLs/YouTube
- All persistence in Postgres (no CMS, no file system storage)
- E2E test coverage for all 8 critical user journeys (EST-01 through EST-08)
- Makefile-driven developer workflow
- SpaceX-inspired dark design system (docs/DESIGN.md)
- README and technical documentation

## Non-Goals

- User authentication / accounts (anonymous interactions only)
- Payment processing
- Multi-tenancy
- CMS admin UI (studio is the only content entry point)
- SEO optimization beyond OG tags
- CDN / image optimization pipeline
- Rate limiting (out of scope for MVP)

## Surfaces

### 1. Landing Page (`/`)
- Hero section with CTA
- Services section
- About section
- Contact form (lead capture → leads table)
- Waitlist section (idempotent upsert by email → waitlist table)

### 2. Blog (`/blog`, `/blog/[slug]`)
- Post list page with pagination
- Post detail page with markdown body rendered from DB
- Comments section (anonymous, name + optional email + body)
- Emoji reactions (anonymous, browser ID via localStorage, toggle)
- Open Graph meta tags per post (title, description, og:image)
- Social sharing links

### 3. Hidden Studio (`/studio`)
- URL or YouTube video input
- Fetch content (SSRF-protected for URLs; youtube-transcript for YouTube)
- Send to OpenAI gpt-4o-mini (OPENAI_MODEL env var configurable)
- Save generated blog post to Postgres
- X-Robots-Tag: noindex header
- Accessible via direct URL only (not linked from public nav)

## Stack

- Next.js 14 App Router + TypeScript 5
- Tailwind CSS
- Drizzle ORM + drizzle-kit (postgres-js driver)
- Postgres 16 (Docker, port 6732)
- OpenAI SDK (gpt-4o-mini default, OPENAI_MODEL env var)
- youtube-transcript npm
- react-markdown + rehype-sanitize
- Playwright (E2E tests)
- Ports: Next.js 6700, Postgres 6732

## Open Questions (Resolved)

### OQ-01: OpenAI model selection
Status: Resolved
Resolution: Use gpt-4o-mini (gpt-5-nano from PRD does not exist); configurable via OPENAI_MODEL env var

### OQ-02: Anonymous reaction tracking
Status: Resolved
Resolution: Browser ID via localStorage (no cookies, no auth); unique constraint on (post_id, emoji, visitor_id)

### OQ-03: Waitlist idempotency
Status: Resolved
Resolution: Drizzle onConflictDoUpdate targeting email column; returns same row on duplicate

## Epic & PR Slice (Incremental Delivery)

- **Delivery shape**: single PR (full feature, greenfield repo — no existing users, no migration risk)
- **PR**: https://github.com/shajebi/test-gbm-07/pull/1 — `vanguard-website` → `main`
- **Slicing rationale**: all three surfaces (landing, blog, studio) are tightly coupled via shared DB schema and actions; splitting into multiple PRs would require partial schema migrations and stub implementations

## References

- `docs/vanguard-ai-website-prd.md` — source PRD
- `docs/DESIGN.md` — SpaceX-inspired design system

## Assumptions

- A-01: Postgres 16 available via Docker Compose (HIGH risk — required for all data; verified by infra setup)
- A-02: OpenAI API key available in environment (HIGH risk — required for studio; documented in .env.example)
- A-03: No authentication required for studio (MEDIUM risk — hidden by URL only; accepted per PRD)
- A-04: youtube-transcript package works at implement time (MEDIUM risk — Accepted: verifiable at npm install; error UI fallback covers blocked transcripts)
