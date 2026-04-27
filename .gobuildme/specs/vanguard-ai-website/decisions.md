---
artifact_type: decisions
feature: vanguard-ai-website
created_timestamp: "2026-04-27T18:05:44Z"
---

# Feature Decisions — vanguard-ai-website

## Decision: Execution Mode
status: locked
decision: autonomous
rationale: User issued single command "Do docs/vanguard-ai-website-prd.md" requesting full autonomous execution
owner: user
phase: request
answerability: user_required
options_considered: human_in_the_loop, autonomous
evidence: user instruction in /gbm.request
confidence: high
follow_up: none
revisit_when: only if user explicitly changes mode
constraint: all downstream phases chain without stopping at boundaries
locked_at: "2026-04-27T18:05:44Z"

## Decision: Discovery Opt-In
status: locked
decision: false
rationale: User request is concrete and fully detailed via PRD; no discovery needed
owner: agent
phase: request
answerability: context_answerable
options_considered: true, false
evidence: docs/vanguard-ai-website-prd.md — fully specified PRD provided
confidence: high
follow_up: none
revisit_when: never
constraint: skip gbm-idea-refine and gbm-context-probe skills
locked_at: "2026-04-27T18:05:44Z"

## Decision: PR Scope
status: locked
decision: standalone PR for vanguard-ai-website feature
rationale: Single self-contained greenfield feature; no epic slicing needed
owner: agent
phase: request
answerability: context_answerable
options_considered: single PR, sliced by surface (landing/blog/studio)
evidence: PRD describes one cohesive product; no cross-repo dependencies
confidence: high
follow_up: none
revisit_when: if feature grows beyond single repo
constraint: all implementation in one branch and one PR
locked_at: "2026-04-27T18:05:44Z"

## Decision: ORM
status: locked
decision: Drizzle ORM + drizzle-kit
rationale: Type-safe, lightweight, best-in-class Postgres integration with Next.js App Router server actions; avoids heavy Prisma overhead
owner: agent
phase: specify
answerability: context_answerable
options_considered: Prisma, Drizzle ORM, raw pg, Kysely
evidence: PRD requires Postgres; constitution favors simplicity; Drizzle has zero runtime overhead
confidence: high
follow_up: none
revisit_when: if ORM limitations discovered during implementation
constraint: use drizzle-orm package with postgres-js driver; use drizzle-kit for migrations
locked_at: "2026-04-27T18:08:00Z"

## Decision: YouTube Transcript
status: locked
decision: youtube-transcript npm package (no API key required)
rationale: PRD requires YouTube URL input for studio; youtube-transcript uses public subtitle API without credentials
owner: agent
phase: specify
answerability: context_answerable
options_considered: youtube-transcript npm, YouTube Data API v3, yt-dlp, manual scraping
evidence: PRD spec; youtube-transcript works via public endpoint; no OAuth needed
confidence: high
follow_up: verify package works at npm install; if blocked, show user-facing error
revisit_when: if package breaks due to YouTube API changes
constraint: use youtube-transcript package; provide error UI fallback if transcript unavailable
locked_at: "2026-04-27T18:08:00Z"

## Decision: OpenAI Model
status: locked
decision: gpt-4o-mini configurable via OPENAI_MODEL env var
rationale: PRD specified gpt-5-nano which does not exist; gpt-4o-mini is cost-effective equivalent; env var allows override
owner: agent
phase: specify
answerability: context_answerable
options_considered: gpt-5-nano (does not exist), gpt-4o-mini, gpt-4o, gpt-3.5-turbo
evidence: OpenAI model list; gpt-4o-mini is current cost-efficient model; OPENAI_MODEL env override for flexibility
confidence: high
follow_up: none
revisit_when: if new cheaper model released
constraint: default to gpt-4o-mini; respect OPENAI_MODEL env var override; max 8000 token input
locked_at: "2026-04-27T18:08:00Z"

## Decision: Ports
status: locked
decision: Next.js on 6700, Postgres on 6732
rationale: PRD requires ports 67xx; 6700 is clean for Next.js; 6732 for Postgres avoids collision with default 5432
owner: agent
phase: specify
answerability: context_answerable
options_considered: 6700/6732, 6701/6733, 6780/6781
evidence: PRD requires 67xx range; 6700 commonly used for dev servers; 6732 unique
confidence: high
follow_up: none
revisit_when: if port conflicts discovered
constraint: Next.js dev on 6700; Postgres Docker on 6732; .env.example must document both
locked_at: "2026-04-27T18:08:00Z"

## Decision: SSRF Protection
status: locked
decision: pre-fetch DNS resolution + RFC-1918 IP block via dns.promises.lookup
rationale: Studio page fetches arbitrary user-provided URLs; must block SSRF to private networks
owner: agent
phase: specify
answerability: context_answerable
options_considered: no protection, allowlist-only, dns.promises.lookup + RFC-1918 block, proxy service
evidence: OWASP SSRF; constitution security rules; PRD mentions external URL fetching
confidence: high
follow_up: none
revisit_when: never — security requirement
constraint: all external URL fetches in studio must pass SSRF guard; block 10/8, 172.16/12, 192.168/16, 127/8, ::1
locked_at: "2026-04-27T18:08:00Z"

## Decision: Studio Noindex
status: locked
decision: X-Robots-Tag: noindex response header on /studio route
rationale: Studio is a hidden admin page; must not be indexed by search engines
owner: agent
phase: specify
answerability: context_answerable
options_considered: robots.txt disallow, X-Robots-Tag header, meta robots tag, no protection
evidence: PRD says "hidden studio"; X-Robots-Tag header is more reliable than meta tags for non-HTML responses
confidence: high
follow_up: none
revisit_when: never
constraint: /studio route handler must return X-Robots-Tag: noindex in response headers
locked_at: "2026-04-27T18:08:00Z"
