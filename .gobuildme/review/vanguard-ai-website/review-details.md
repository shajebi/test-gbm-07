# Review Details: vanguard-ai-website

**Date**: 2026-04-28
**Command**: /gbm.review
**Feature**: vanguard-ai-website

## Quality Review

**Verdict**: CONCERNS (not BLOCK)

### HIGH Findings — Resolved

**H-1: Slug insert race condition** (`lib/actions/studio.ts:85-112`)
- Original: concurrent posts with same title would cause DB unique constraint crash
- Fix: wrapped `db.insert` in try/catch; retry with `${slug}-${Date.now()}` suffix
- Status: RESOLVED

**H-2: Unguarded YouTube transcript fetch** (`lib/actions/studio.ts:42-47`)
- Original: `YoutubeTranscript.fetchTranscript` throws on invalid video ID, crashing server action
- Fix: wrapped in try/catch returning `{ success: false, error: "Could not fetch YouTube transcript" }`
- Status: RESOLVED

### MEDIUM Findings — Deferred

**M-1: Studio page accessible at hardcoded path without auth**
- Risk: Any user who discovers the `/studio` URL can generate and publish blog posts
- Decision: `Accept Studio Auth Risk — Security-Through-Obscurity for MVP` in `decisions.md`
- Status: ACCEPTED RISK / DEFERRED

**M-2: No rate limiting on contact/waitlist endpoints**
- Risk: Spam submissions; email flooding; DB growth
- Decision: `Accept Rate Limiting Gap for MVP` in `decisions.md`
- Status: ACCEPTED RISK / DEFERRED

**M-3: visitorId reaction tracking via localStorage is spoofable**
- Risk: Single user can vote multiple times by clearing localStorage or using incognito
- Decision: `Accept visitorId Spoofability for MVP` in `decisions.md`
- Status: ACCEPTED RISK / DEFERRED

---

## Security Review

**Verdict**: CONCERNS (not BLOCK)

### CRITICAL — Resolved

**C-1: Next.js auth bypass GHSA-f82v-jwr5-mffw**
- Original: Next.js ≤ 14.2.24 allows host header manipulation to bypass middleware auth
- Fix: Upgraded `next` to `14.2.35` in `package.json`
- Status: RESOLVED (confirmed via `npm audit`)

### HIGH — Resolved

**H-1: drizzle-orm SQL injection GHSA-gpj5-g38j-94v9**
- Original: drizzle-orm < 0.45.0 vulnerable to SQL injection via unsanitized input
- Fix: Upgraded `drizzle-orm` to `^0.45.2` in `package.json`
- Status: RESOLVED (confirmed via `npm audit`)

**H-2: SSRF — incomplete IPv6 private range checks** (`lib/ssrf.ts`)
- Original: `isPrivateIpv6` only checked loopback/ULA; missing link-local, deprecated site-local, multicast, 6to4, NAT64, Teredo, discard prefix
- Fix: Added checks for fc00::/7 (ULA), fe80::/10 (link-local), fec0::/10 (deprecated), ff00::/8 (multicast), 2002::/16 (6to4 with embedded IPv4), 64:ff9b::/96 (NAT64 with embedded IPv4), 2001::/32 (Teredo), 100::/64 (Discard)
- Status: RESOLVED

**H-3: Hardcoded dev-only `serverActions.allowedOrigins`** (`next.config.mjs`)
- Original: `allowedOrigins: ["localhost:6700"]` — no prod origin support
- Fix: Reads `NEXT_PUBLIC_BASE_URL` env var; strips protocol; unions with dev origins
- Status: RESOLVED

**H-4: Unbounded response body read** (`lib/actions/studio.ts:49-80`)
- Original: `response.text()` would buffer arbitrarily large responses in memory
- Fix: ReadableStream reader with 10 MB cap; `reader.cancel()` on overflow; returns error to caller
- Status: RESOLVED

### HIGH — Deferred

**H-5: Next.js DoS GHSA-5j59-xgg2-r9c4**
- Description: Requires Next.js 15 to resolve; not feasible in MVP timeframe
- Decision: `Accept Remaining Next.js 14.x HIGH Vulnerabilities Pending Next 15 Migration`
- Status: ACCEPTED RISK / DEFERRED

**H-6: eslint/glob HIGH vulnerability**
- Description: Dev-only dependency; no production surface
- Decision: `Dev-Only eslint/glob HIGH Vulnerability Accepted`
- Status: ACCEPTED RISK / DEFERRED

---

## Test Evidence

- 20/20 E2E tests pass via Playwright (`npx playwright test`)
- TypeScript: 0 errors (`npx tsc --noEmit`)
- All ACs in `verification-matrix.json` carry `status: "passed"` evidence

## OSS Licensing Note

`oss_licensing_status: warn` — `package.json` changed (drizzle-orm and next upgraded). Explicit OSS licensing review required before production deployment. No copyleft violations detected; all new versions retain MIT/Apache-2.0 licenses.
