---
artifact_type: research
feature: vanguard-ai-website
phase: plan
---

# Research — vanguard-ai-website

## Evidence Sources

| Topic | Source | Key Finding |
|-------|--------|-------------|
| Next.js 14 App Router server actions | Next.js docs / context7 | `'use server'` directive; `revalidatePath()` for cache invalidation after mutations |
| Drizzle ORM upsert | Drizzle docs | `.insert(table).values(data).onConflictDoUpdate({ target: col, set: {...} })` |
| Drizzle aggregate query | Drizzle docs | `db.select({ emoji: reactions.emoji, count: sql<number>\`count(*)\` }).from(reactions).where(eq(reactions.postId, id)).groupBy(reactions.emoji)` |
| Playwright locators | Playwright docs | `page.locator('meta[property="og:title"]').getAttribute('content')` — use locator API, not evaluate |
| youtube-transcript npm | npmjs.com | `YoutubeTranscript.fetchTranscript(videoId)` — no API key; extracts public subtitles |
| OpenAI SDK Node.js | OpenAI docs | `new OpenAI({ apiKey })` → `client.chat.completions.create({ model, messages, max_tokens })` |
| SSRF prevention | OWASP / dns.promises | `dns.promises.lookup(hostname)` returns IP; check against RFC-1918 ranges before fetch |
| react-markdown sanitization | rehype-sanitize docs | `<ReactMarkdown rehypePlugins={[rehypeSanitize]}>` — default schema strips scripts and events |
| Next.js generateMetadata | Next.js docs | `export async function generateMetadata({ params })` in page.tsx returns `{ title, description, openGraph }` |
| Drizzle-kit migration | drizzle-kit docs | `drizzle-kit generate` → `drizzle-kit migrate`; connection via `drizzle.config.ts` |
| Next.js route handlers | Next.js docs | `app/api/route/route.ts` exports `GET`, `POST` functions returning `NextResponse` |

## Design System Compliance

- Background: `#0A0A0A` (--color-canvas)
- Accent: `#FF1D1D` (--color-signal)
- Font: Geist Sans + Geist Mono
- No border-radius (sharp corners throughout)
- Space-inspired aesthetic per docs/DESIGN.md

## Architecture Decisions Confirmed

- Drizzle ORM chosen over Prisma: zero runtime overhead, better Next.js App Router server action compatibility
- postgres-js driver chosen: async-native, works cleanly in Node.js serverless contexts
- youtube-transcript chosen: no API key required, works with public YouTube subtitle API
- SSRF guard: dns.promises.lookup pre-resolution before any HTTP fetch; blocks at DNS level

## Risks Identified

- youtube-transcript may fail for videos with disabled captions → error UI fallback required
- OpenAI rate limits → graceful error state in studio form
- Postgres connection pooling in Next.js serverless context → use postgres-js with max: 1 in serverless

## Research Methodology

No targeted codebase or external research was required; this document records local design reasoning based on request.md, spec.md, decisions.md, constitution, and loaded context.
