# Vanguard AI Website — Product Requirements Document

## Overview

Build a website for a small AI agency called **Vanguard AI**. The site serves as a marketing presence, a content hub via a blog, and includes a hidden studio tool for generating blog posts from external URLs using the OpenAI SDK.

## Goals

- Establish a professional online presence for Vanguard AI.
- Capture inbound leads via a contact form.
- Grow a waiting list of prospective clients and interested followers for future updates and early access.
- Publish thought-leadership content through a blog stored as markdown in the repo.
- Enable rapid blog authoring by transforming YouTube videos or article URLs into first-person founder-voice posts via the OpenAI SDK.

## Pages

### 1. Landing Page (`/`)

A marketing site for the agency, containing:

- **Hero section** — headline, subheadline, and primary CTA.
- **Services section** — 3–4 services that make sense for an AI agency (e.g., AI strategy consulting, custom LLM integrations, AI product development, agentic workflow automation).
- **About / Why Us section** — positioning, differentiators, and founder/team story.
- **Lead-capture form** — fields: name, email, message. Submissions persisted to Postgres.
- **Waiting list** — a dedicated section (and matching CTA in the hero) for visitors who aren't ready to start an engagement but want early access / future updates. Fields: email (required), name (optional), interest (optional free-text, e.g., "what are you hoping we build?"). Submissions persisted to Postgres with timestamp, source page, and a unique signup token. Shows an inline success state on submit and prevents duplicate emails (idempotent — re-submitting the same email updates the record rather than creating a new row).
- **Footer** — standard links, social, copyright.

### 2. Blog (`/blog`)

A public blog with:

- **List view** — shows each post's thumbnail, title, excerpt, and date.
- **Individual post pages** — full post content rendered from Postgres-stored records (body persisted as markdown text).
- **Storage** — posts stored in Postgres (title, slug, excerpt, body, thumbnail URL, publish date, and other metadata as columns/JSONB).
- **Comments** — readers can post comments on individual blog posts. Fields: name, (optional) email, body. Comments persisted to Postgres and rendered under the post in chronological order. No authentication required; basic spam/length validation on submit.
- **Reactions** — lightweight emoji reactions (e.g., 👍 ❤️ 🚀 🤔) on each post. Counts persisted in Postgres; a visitor can toggle a reaction (tracked by a per-browser anonymous ID, no login).
- **Social sharing** — share buttons on each post for X/Twitter, LinkedIn, and copy-link. Open Graph and Twitter Card meta tags populated from the post's title, excerpt, and thumbnail.

### 3. Hidden Studio Page (blog generator)

A blog generator not linked in the navigation (hidden URL, no authentication).

**Behavior:**

1. Single input field accepting either a YouTube video URL or an article URL.
2. On submit, the app:
   - Fetches content from the URL.
   - Sends it to GPT via the OpenAI SDK.
   - Produces a clean blog post in a first-person founder voice.
   - Grabs a thumbnail / hero image from the source.
   - Saves the result as a new blog post row in Postgres (markdown body plus metadata columns).
3. UI shows a loading state while processing and displays the generated output on completion.
4. Visual design follows the system defined in `docs/DESIGN.md` (see Design section below).

## Stack

- **Framework:** Next.js (App Router) + TypeScript + Tailwind CSS
- **AI:** OpenAI SDK with `gpt-5-nano` (API key provided via `OPENAI_API_KEY`)
- **Database:** Postgres is the single source of truth for all application data (blog posts, lead submissions, and any other persisted state). Connection configured via `DATABASE_URL`.
- **Content storage:** Blog posts stored in Postgres (markdown body + metadata).
- **Lead submissions:** Stored in Postgres.

## Design

The visual design system is defined in [`docs/DESIGN.md`](./DESIGN.md) (SpaceX-inspired) and is the single source of truth. The entire site — landing, blog, and studio — must conform to it. Summary of the binding rules:

## Non-Functional Requirements

- The studio page is unlisted; access is via direct URL.
- Loading and error states must be visible to the user on the studio page.
- Use ports 67xx for all services.

## Out of Scope

- User authentication / accounts.
- Full CMS or editorial workflow.
- Production-grade analytics and SEO tooling.

## Definition of Done
### E2E Test
- Evidence of end to end tests (functional, UI, visual, AI features, etc.) is needed.
- All features and all pages must work seamlessly and we need a proof for that.

### Documents + Make file
- README, User guides, technical docs, etc. are needed.
- Make file with targets for dev, test, deploy (docker compose) are needed.
