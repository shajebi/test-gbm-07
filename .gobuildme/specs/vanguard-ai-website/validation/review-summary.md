# Review Summary — vanguard-ai-website

**Decision**: APPROVED (with tracked follow-ups)
**Review date**: 2026-04-28
**Reviewer**: autonomous review agents (quality + security)

## Original Blockers — RESOLVED

| Issue | Resolution |
|---|---|
| `next@14.2.18` CRITICAL auth bypass (GHSA-f82v-jwr5-mffw) | Upgraded to `next@14.2.35` |
| `drizzle-orm@0.36.4` HIGH SQL injection (GHSA-gpj5-g38j-94v9) | Upgraded to `drizzle-orm@0.45.2` |
| `lib/ssrf.ts` missing IPv6 private range checks | Added fc00::/7, fe80::/10, ::ffff:, 2002::/16, 64:ff9b::/96, ::, fec0::/10, Teredo, discard |
| `lib/actions/studio.ts` unbounded fetch body | 10 MB streaming cap with reader cancellation |

## Fixes Applied During Review

| Finding | Fix |
|---|---|
| YouTube transcript unguarded (MEDIUM) | try/catch around `fetchTranscript`, returns clean error |
| Slug insert race condition (HIGH) | try/catch around db.insert, collision retry with timestamp suffix |
| Missing security headers (MEDIUM) | X-Content-Type-Options, X-Frame-Options, Referrer-Policy, Permissions-Policy added globally |
| `allowedOrigins` dev-only (MEDIUM) | Reads `NEXT_PUBLIC_BASE_URL` env var for production origin |

## Accepted / Deferred Findings

| Finding | Decision |
|---|---|
| Studio page unauthenticated (HIGH) | Accepted for MVP — PRD design; production MUST add auth before launch |
| No rate limiting (HIGH) | Accepted for MVP — out of scope; production MUST add before launch |
| visitorId client-supplied (MEDIUM) | Accepted for MVP — tracked for production hardening |
| Next.js 14.x residual HIGH DoS vulns | No 14.x patch; Next 15 upgrade tracked as follow-up |
| Dev eslint/glob HIGH | Dev-only, not production-reachable |

## Test Evidence

- 20/20 Playwright E2E tests passing across all 8 EST suites
- TypeScript: no errors
- All verification matrix items: passed
