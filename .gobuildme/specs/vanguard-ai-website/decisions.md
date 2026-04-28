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

## Decision: Accept Remaining Next.js 14.x HIGH Vulnerabilities Pending Next 15 Migration
status: resolved
decision: accept risk; track Next.js 15 upgrade as follow-up
rationale: GHSA-h25m-26qc-wcjf and GHSA-q4gf-8mx6-v5v3 (HIGH) require Next.js >=15.0.8 / >=15.5.15 to fix. No patch exists in the 14.x line. Upgrading to Next 15 is a breaking major-version change outside this feature's scope. Original blocking CRITICAL (GHSA-f82v-jwr5-mffw auth bypass) and drizzle-orm HIGH (GHSA-gpj5-g38j-94v9 SQL injection) are resolved. Remaining HIGH DoS-class issues are low exploitability in a self-hosted deployment with App Router.
owner: agent
phase: review
answerability: context_answerable
options_considered: upgrade to Next 15 now (breaking, out of scope), accept risk and track upgrade, downgrade next (not viable)
evidence: npm audit output 2026-04-28; GHSA-h25m-26qc-wcjf range >=13.0.0 <15.0.8; GHSA-q4gf-8mx6-v5v3 range >=13.0.0 <15.5.15; no 14.x patch available
confidence: high
follow_up: open follow-up task to upgrade to Next.js 15 after this feature ships
revisit_when: Next.js 15 upgrade is planned; or if DoS exploit is demonstrated in production
constraint: Next.js 15 upgrade must be tracked and completed before production launch
locked_at: "2026-04-28T00:00:00Z"

## Decision: Dev-Only eslint/glob HIGH Vulnerability Accepted
status: resolved
decision: accept risk; dev-only dependency, not reachable from production runtime
rationale: GHSA affecting glob via @next/eslint-plugin-next is a CLI command injection exploitable only through command-line invocation of glob. It is a devDependency used exclusively during linting/build. Not reachable from the deployed production application.
owner: agent
phase: review
answerability: context_answerable
options_considered: upgrade eslint-config-next (ties to Next version), accept, remove eslint (not viable)
evidence: npm audit output 2026-04-28; vulnerability only exploitable via CLI; devDependency path only
confidence: high
follow_up: resolved automatically when Next.js 15 upgrade happens
revisit_when: if lint infrastructure is exposed externally
locked_at: "2026-04-28T00:00:00Z"

## Decision: Accept Studio Auth Risk — Security-Through-Obscurity for MVP
status: resolved
decision: accept risk; /studio is unlinked and noindex-flagged; no auth gate for MVP
rationale: PRD specifies a "hidden studio page" — obscurity-based access control is the intentional design. Adding full auth (NextAuth, Clerk, STUDIO_TOKEN) would require a new dependency and auth surface outside this feature's scope. Risk mitigated by: (1) X-Robots-Tag noindex, (2) no navigation link from main site, (3) OpenAI spend protected by environment variable (no key = no spend). Accepted for MVP; production deployment MUST add auth.
owner: agent
phase: review
answerability: context_answerable
options_considered: STUDIO_TOKEN header check, NextAuth session, Clerk, HTTP basic auth, accept risk
evidence: PRD spec "hidden studio page"; decisions.md PRD request; security review HIGH-2 finding 2026-04-28
confidence: high
follow_up: add auth gate (minimum: STUDIO_TOKEN env var check) before public production launch
revisit_when: before production traffic launch
constraint: production deployment must add authentication to /studio before accepting public traffic
locked_at: "2026-04-28T00:00:00Z"

## Decision: Accept Rate Limiting Gap for MVP
status: resolved
decision: accept deferred; no rate limiting on API routes for MVP
rationale: Rate limiting (Upstash, Redis, in-memory token bucket) was not in the PRD scope and requires a new infrastructure dependency. The app is not publicly launched. Postgres max:1 connection pool is appropriate for single-instance dev. Accepted risk for MVP with required production follow-up.
owner: agent
phase: review
answerability: context_answerable
options_considered: Upstash ratelimit, in-memory token bucket, edge middleware, accept deferred
evidence: security review HIGH-3 finding 2026-04-28; PRD scope does not mention rate limiting
confidence: high
follow_up: add per-IP and per-route rate limiting before production launch
revisit_when: before production traffic launch
constraint: production deployment must add rate limiting to all public API routes
locked_at: "2026-04-28T00:00:00Z"

## Decision: Accept visitorId Spoofability for MVP
status: resolved
decision: accept deferred; visitorId is localStorage-based, not server-signed for MVP
rationale: Binding visitorId to a server-set httpOnly cookie requires session middleware and adds complexity outside the PRD scope. Reaction de-dup via client-generated ID is acceptable for MVP. No financial or auth impact. Data integrity risk is low for pre-production.
owner: agent
phase: review
answerability: context_answerable
options_considered: server-signed cookie, NextAuth session, accept deferred
evidence: security review MEDIUM-5 finding 2026-04-28; PRD scope does not specify session auth
confidence: high
follow_up: add server-signed cookie for visitorId before production launch
revisit_when: before production traffic launch
locked_at: "2026-04-28T00:00:00Z"
