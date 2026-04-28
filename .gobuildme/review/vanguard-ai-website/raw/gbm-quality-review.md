# Quality Review Raw Output: vanguard-ai-website

**Reviewer**: quality-review agent (adversarial-ai-engineer subagent)
**Date**: 2026-04-28
**Verdict**: CONCERNS (not BLOCK)

## HIGH Findings

### H-1: Slug insert race condition — RESOLVED
- **Location**: `lib/actions/studio.ts:85-112`
- **Issue**: Two concurrent `generatePost` calls for the same URL could produce identical slugs. The pre-insert existence check (`db.query.posts.findFirst`) has a TOCTOU gap — both callers could pass the check, then both attempt to insert the same slug, causing one to crash with a DB unique constraint violation and the server action to throw.
- **Fix Applied**: Wrapped the `db.insert` in a try/catch; on constraint violation, retries with `${slug}-${Date.now()}` suffix.
- **Status**: RESOLVED

### H-2: Unguarded YouTube transcript fetch — RESOLVED
- **Location**: `lib/actions/studio.ts:42-47`
- **Issue**: `YoutubeTranscript.fetchTranscript(videoId)` throws on network errors, invalid IDs, or disabled transcripts. Before the fix the error propagated uncaught, crashing the server action with an unhandled exception.
- **Fix Applied**: Wrapped in try/catch; returns `{ success: false, error: "Could not fetch YouTube transcript" }`.
- **Status**: RESOLVED

## MEDIUM Findings — Deferred

### M-1: Studio page has no authentication
- **Location**: `app/studio/page.tsx`
- **Issue**: The studio page at `/studio` has no auth gate. Anyone who discovers or guesses the URL can generate and publish blog posts to the public blog.
- **Risk**: Content injection; unwanted published posts; OpenAI API cost abuse
- **Decision**: `Accept Studio Auth Risk — Security-Through-Obscurity for MVP` (decisions.md)
- **Status**: ACCEPTED RISK / DEFERRED

### M-2: No rate limiting on contact/waitlist endpoints
- **Location**: `lib/actions/landing.ts`
- **Issue**: `submitContact` and `joinWaitlist` server actions have no rate limiting. An automated script can submit thousands of emails without friction.
- **Risk**: DB growth, spam, email notification flooding
- **Decision**: `Accept Rate Limiting Gap for MVP` (decisions.md)
- **Status**: ACCEPTED RISK / DEFERRED

### M-3: visitorId reaction tracking is spoofable
- **Location**: `app/blog/[slug]/page.tsx`, `lib/actions/blog.ts`
- **Issue**: `visitorId` is derived from `localStorage`; clearing storage or using incognito mode allows repeated reactions. The current implementation treats this as "one reaction per browser identity" but that identity is trivially reset.
- **Risk**: Reaction counts are gameable; misleading engagement metrics
- **Decision**: `Accept visitorId Spoofability for MVP` (decisions.md)
- **Status**: ACCEPTED RISK / DEFERRED

## LOW Findings

### L-1: HTML entity stripping via regex (false positive)
- **Location**: `lib/actions/studio.ts:80`
- **Issue**: `content.replace(/<[^>]+>/g, " ")` does not handle nested quotes in attributes or CDATA. For the use case (feeding scraped content to GPT), this is acceptable — correctness of the HTML parse is irrelevant; only rough text extraction is needed.
- **Status**: INFORMATIONAL — no action required

## Summary

All blocking findings resolved. Three MEDIUM findings deferred with explicit rationale in `decisions.md`. Approved for push.
