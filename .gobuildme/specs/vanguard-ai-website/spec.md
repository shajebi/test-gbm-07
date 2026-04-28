---
artifact_type: specify
feature: vanguard-ai-website
created_timestamp: "2026-04-27T18:05:44Z"
created_by: "Saeed Hajebi"
spec_version: "1.0"
---

# Feature Specification — vanguard-ai-website

## Overview

Greenfield Next.js 14 App Router marketing website for Vanguard AI agency. Three surfaces: marketing landing page, public blog, and hidden AI studio. All persistence in Postgres. SpaceX-inspired dark design (docs/DESIGN.md).

## Stack

| Layer | Technology |
|-------|-----------|
| Framework | Next.js 14 App Router + TypeScript 5 |
| Styling | Tailwind CSS (design tokens from docs/DESIGN.md) |
| ORM | Drizzle ORM + drizzle-kit |
| Database driver | postgres-js |
| Database | Postgres 16 (Docker port 6732) |
| AI | OpenAI SDK, gpt-4o-mini default (OPENAI_MODEL env var) |
| YouTube | youtube-transcript npm |
| Markdown | react-markdown + rehype-sanitize |
| E2E | Playwright |
| Dev port | 6700 |

## Data Model

### Table: posts
| Column | Type | Notes |
|--------|------|-------|
| id | uuid PK | gen_random_uuid() |
| slug | text UNIQUE NOT NULL | URL-safe identifier |
| title | text NOT NULL | |
| body | text NOT NULL | Markdown source |
| excerpt | text | Auto-generated or manual |
| og_image | text | URL or null |
| created_at | timestamptz | DEFAULT NOW() |
| published_at | timestamptz | NULL = draft |

### Table: leads
| Column | Type | Notes |
|--------|------|-------|
| id | uuid PK | |
| name | text NOT NULL | |
| email | text NOT NULL | |
| message | text | |
| created_at | timestamptz | DEFAULT NOW() |

### Table: waitlist
| Column | Type | Notes |
|--------|------|-------|
| id | uuid PK | |
| email | text UNIQUE NOT NULL | Idempotent upsert target |
| name | text | |
| interest | text | |
| created_at | timestamptz | DEFAULT NOW() |

### Table: comments
| Column | Type | Notes |
|--------|------|-------|
| id | uuid PK | |
| post_id | uuid FK → posts.id | ON DELETE CASCADE |
| name | text NOT NULL | |
| email | text | Optional, never displayed |
| body | text NOT NULL | max 2000 chars |
| created_at | timestamptz | DEFAULT NOW() |

### Table: reactions
| Column | Type | Notes |
|--------|------|-------|
| id | uuid PK | |
| post_id | uuid FK → posts.id | ON DELETE CASCADE |
| emoji | text NOT NULL | e.g. '👍', '❤️', '🔥' |
| visitor_id | text NOT NULL | localStorage browser ID |
| created_at | timestamptz | DEFAULT NOW() |
| UNIQUE | (post_id, emoji, visitor_id) | Toggle via insert/delete |

## Functional Requirements

### Landing Page
- System renders hero section with headline, subheadline, and CTA button
- System renders services grid with at least 3 service cards
- System renders about section with company description
- System captures lead form submissions (name, email, message) to leads table
- System handles waitlist email signup with idempotent upsert (same email = update, not duplicate)
- System validates form inputs client-side before submission; server action returns typed errors

### Blog
- System lists all published posts (published_at IS NOT NULL) ordered by published_at DESC
- System renders individual post pages at /blog/[slug] with react-markdown body
- System sanitizes markdown output via rehype-sanitize before render
- System generates Open Graph meta tags per post via generateMetadata()
- System renders social sharing links (Twitter/X, LinkedIn, copy-link) on post pages
- System accepts comment submissions (name required, email optional, body ≤2000 chars)
- System displays approved comments ordered by created_at ASC
- System renders emoji reaction buttons with current aggregate counts
- System toggles reactions: insert if absent, delete if present (unique constraint)
- System tracks reactions by visitor_id from localStorage (generated on first visit)

### Studio
- System accepts URL or YouTube video URL as input
- System detects YouTube URLs and uses youtube-transcript to fetch transcript
- System fetches non-YouTube URLs via HTTP with SSRF guard
- SSRF guard resolves hostname via dns.promises.lookup before fetch; blocks RFC-1918 and loopback addresses
- System sends fetched content (max 8000 tokens) to OpenAI API with structured prompt
- System saves generated post (title, slug, body, excerpt) to posts table as draft (published_at = null)
- System returns generated post slug on success for immediate review
- System sets X-Robots-Tag: noindex on all /studio responses
- System is not linked from public navigation

## API Contracts

### POST /api/reactions
Request: `{ postId: string, emoji: string, visitorId: string }`
Response 200: `{ toggled: "added" | "removed", counts: Record<string, number> }`
Logic: check unique constraint; insert if missing → "added"; delete if present → "removed"; return fresh counts

### POST /api/comments
Request: `{ postId: string, name: string, email?: string, body: string }`
Response 201: `{ id: string, name: string, body: string, createdAt: string }`
Validation: body ≤2000 chars; name required; postId must exist

### POST /api/leads (server action or route handler)
Request: `{ name: string, email: string, message?: string }`
Response 200: `{ success: true }`

### POST /api/waitlist (server action or route handler)
Request: `{ name: string, email: string, interest?: string }`
Response 200: `{ success: true, status: "created" | "updated" }`

## Acceptance Criteria

### Surface: Landing Page

#### AC-L-01 — Hero section renders
- **Given** the user navigates to `/`
- **When** the page loads
- **Then** a hero section is visible with headline text containing "Vanguard AI", a subheadline, and a visible CTA button

#### AC-L-02 — Services section renders
- **Given** the user navigates to `/`
- **When** the page loads
- **Then** at least 3 service cards are visible in the services section, each with a title and description

#### AC-L-03 — Lead form submission succeeds
- **Given** the user fills in name, email, and message on the contact form
- **When** the user submits the form
- **Then** the form shows a success state, the submission is persisted to the leads table, and the form does not navigate away

#### AC-L-04 — Lead form validation fires
- **Given** the user submits the contact form with an empty email field
- **When** the form submission fires
- **Then** a validation error is shown next to the email field and no database write occurs

#### AC-L-05 — Waitlist signup succeeds
- **Given** the user enters a new email in the waitlist field and submits
- **When** the server action completes
- **Then** the email is inserted into the waitlist table and the user sees a success message

#### AC-L-06 — Waitlist signup is idempotent
- **Given** the user submits the waitlist form with email alice@example.com
- **When** the same email is submitted a second time
- **Then** the waitlist table still contains exactly one row for alice@example.com and the user sees a success message on both submissions

### Surface: Blog

#### AC-B-01 — Blog list page renders
- **Given** at least one published post exists in the database
- **When** the user navigates to `/blog`
- **Then** post titles are visible and each title links to the corresponding `/blog/[slug]` URL

#### AC-B-02 — Blog post page renders markdown
- **Given** a post with markdown body exists in the database
- **When** the user navigates to `/blog/[slug]`
- **Then** the post title and rendered HTML body are visible; raw markdown syntax (`**`, `#`) is not shown as literal characters

#### AC-B-03 — Open Graph meta tags present
- **Given** a post exists with title "Test Post" and excerpt "Test excerpt"
- **When** the page HTML for `/blog/[slug]` is inspected
- **Then** `<meta property="og:title">` contains "Test Post" and `<meta property="og:description">` contains "Test excerpt"

#### AC-B-04 — Social sharing links render
- **Given** the user is on a blog post page
- **When** the page loads
- **Then** visible social sharing links for Twitter/X and LinkedIn are present, each with an href that encodes the post URL

#### AC-B-05 — Comment submission succeeds
- **Given** the user is on a blog post page
- **When** the user enters a name and body (≤2000 chars) and submits the comment form
- **Then** the comment appears in the comment list below the form within the same page view or after reload

#### AC-B-06 — Comment body length validation
- **Given** the user enters a comment body exceeding 2000 characters
- **When** the form is submitted
- **Then** a validation error is displayed and no comment is persisted to the database

#### AC-B-07 — Emoji reaction increments
- **Given** a visitor with a browser ID has not yet reacted with 👍 on a post
- **When** the visitor clicks the 👍 reaction button
- **Then** the 👍 count increments by 1 and the button shows an active/selected state

#### AC-B-08 — Emoji reaction toggles off
- **Given** a visitor has already reacted with 👍 on a post
- **When** the visitor clicks the 👍 reaction button again
- **Then** the 👍 count decrements by 1, the row is deleted from reactions, and the button returns to inactive state

#### AC-B-09 — Visitor ID persists across page loads
- **Given** a visitor has a stored visitor_id in localStorage
- **When** the visitor navigates away and returns to the same post
- **Then** the previously toggled reactions are shown as active (matching the stored visitor_id state from DB)

### Surface: Studio

#### AC-S-01 — Studio page accessible
- **Given** the user navigates directly to `/studio`
- **When** the page loads
- **Then** an input form is visible accepting a URL or YouTube link; the page is not linked from the main navigation

#### AC-S-02 — Studio generates post from YouTube URL
- **Given** the user enters a valid YouTube video URL in the studio form
- **When** the user submits the form
- **Then** a blog post is generated and saved to the posts table (published_at = null), and the user sees the generated post title and a link to preview it

#### AC-S-03 — Studio generates post from web URL
- **Given** the user enters a valid public web URL (non-RFC-1918, non-loopback)
- **When** the user submits the form
- **Then** content is fetched, a blog post is generated and saved as a draft, and the user sees the generated post title

#### AC-S-04 — SSRF guard blocks private IP
- **Given** the user enters a URL whose hostname resolves to an RFC-1918 address (e.g., 192.168.1.1)
- **When** the studio form is submitted
- **Then** the server returns a 400 error with message "URL not allowed" and no outbound HTTP request is made to the target

#### AC-S-05 — SSRF guard blocks loopback
- **Given** the user enters a URL whose hostname is "localhost" or resolves to 127.0.0.1
- **When** the studio form is submitted
- **Then** the server returns a 400 error and no outbound HTTP request is made

#### AC-S-06 — Studio response has noindex header
- **Given** any request to any /studio path
- **When** the response is returned
- **Then** the response includes header `X-Robots-Tag: noindex`

#### AC-S-07 — Studio not linked from nav
- **Given** the user is on any public page (/, /blog, /blog/[slug])
- **When** the navigation is inspected
- **Then** no link to /studio exists in the navigation

### Non-Functional Requirements

#### AC-E-01 — Lighthouse performance score
- **Given** the landing page is served in production build mode
- **When** Lighthouse audit runs
- **Then** performance score ≥ 80

#### AC-E-02 — TypeScript strict mode
- **Given** the project has `strict: true` in tsconfig.json
- **When** `tsc --noEmit` runs
- **Then** zero type errors are reported

#### AC-E-03 — Lint passes
- **Given** the project has ESLint configured
- **When** `npm run lint` runs
- **Then** zero errors are reported

#### AC-E-04 — Database migrations idempotent
- **Given** migrations have already been applied
- **When** `npm run db:migrate` is run again
- **Then** no errors occur and no duplicate schema changes are made

#### AC-E-05 — Environment variables documented
- **Given** the project root contains `.env.example`
- **When** the file is inspected
- **Then** all required variables (DATABASE_URL, OPENAI_API_KEY, OPENAI_MODEL, NEXT_PUBLIC_BASE_URL) are present with placeholder values and inline comments

## End-State Scenarios (EST)

The following est-* scenarios define Playwright E2E suites. All must pass before push.

- EST-01 — Landing page fully renders and captures a lead (happy path E2E)
- EST-02 — Waitlist upsert idempotency proven via two sequential submissions with same email
- EST-03 — Blog post page renders, comment submitted, comment visible in list
- EST-04 — Emoji reaction toggle increments then decrements count in DB
- EST-05 — Studio generates a blog post from a YouTube URL and post is accessible at /blog/[slug]
- EST-06 — Studio SSRF guard rejects RFC-1918 URL without making outbound HTTP call
- EST-07 — /studio response has X-Robots-Tag: noindex header
- EST-08 — Open Graph meta tags on blog post contain correct post data

## Assumptions

| ID | Assumption | Status | Risk | Resolution Plan | Resolution |
|----|-----------|--------|------|-----------------|------------|
| A-01 | Postgres 16 available via Docker Compose | Accepted | HIGH | Required for all data; Docker Compose infra target | Accepted: Docker Compose infra is part of DoD |
| A-02 | OpenAI API key available in environment | Accepted | HIGH | Required for studio; documented in .env.example | Accepted: .env.example documents OPENAI_API_KEY |
| A-03 | No authentication required for studio | Accepted | MEDIUM | PRD explicitly says hidden by URL only | Accepted: per PRD; URL-only access is spec'd behavior |
| A-04 | youtube-transcript package works at implement time | Assumption | MEDIUM | Verify at npm install; fallback to error message if blocked | Accepted: verifiable at npm install; error UI fallback covers blocked transcripts |
| A-05 | Tailwind CSS v3 compatible with Next.js 14 | Accepted | LOW | Standard pairing; well-documented | Accepted: standard pairing |
| A-06 | react-markdown + rehype-sanitize sufficient for XSS | Accepted | MEDIUM | Industry-standard markdown rendering with sanitization | Accepted: rehype-sanitize is maintained by unified team |

## Out of Scope

- User authentication / accounts
- Admin panel beyond /studio
- Payment processing
- CDN or image optimization pipeline
- Rate limiting or abuse prevention
- Email delivery / transactional email
- Analytics beyond what Postgres captures
- Multi-language / i18n
- Dark/light mode toggle (design is dark-only)

## End-State Verification Outcomes

- EST-01 — Landing page fully renders and captures a lead (happy path E2E)
- EST-02 — Waitlist upsert idempotency proven via two sequential submissions with same email
- EST-03 — Blog post page renders, comment submitted, comment visible in list
- EST-04 — Emoji reaction toggle increments then decrements count in DB
- EST-05 — Studio generates a blog post from a YouTube URL and post is accessible at /blog/[slug]
- EST-06 — Studio SSRF guard rejects RFC-1918 URL without making outbound HTTP call
- EST-07 — /studio response has X-Robots-Tag: noindex header
- EST-08 — Open Graph meta tags on blog post contain correct post data

## Constitution Alignment

- **simplicity-first**: Greenfield Next.js App Router site with one Drizzle client, thin server actions, no abstraction layers beyond what Next.js provides. No caching, no queuing, no middleware beyond SSRF guard. Simplest possible solution to the stated AC set.
- **evidence-before-claims**: All AC claims are backed by Playwright E2E tests (EST-01..EST-08) run against a live Postgres instance. No mock evidence; test seed provides deterministic test data.
- **reuse-first**: All dependencies are established npm packages (Next.js, Drizzle, OpenAI SDK, react-markdown, youtube-transcript, rehype-sanitize). No custom implementations where a library exists. No duplicated logic across surfaces.
- **pr-slicing-rules**: Single PR for greenfield implementation. All 50 tasks represent net-new work with no logical independent slice boundary.

## Relevant Context

- [Context] No feature-specific policy or memory items materially changed this feature.

## User-Facing Routes

| Route | Kind | Purpose |
|-------|------|---------|
| / | page | Marketing landing page: hero, services, about, lead form, waitlist |
| /blog | page | Blog post list: published posts ordered by date |
| /blog/[slug] | page | Blog post detail: markdown body, comments, reactions, OG meta, sharing |
| /studio | page | Hidden AI studio: URL/YouTube input → OpenAI → Postgres draft post |
