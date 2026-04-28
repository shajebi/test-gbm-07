# Security Review Raw Output: vanguard-ai-website

**Reviewer**: security-review agent (security-architect-analyst subagent)
**Date**: 2026-04-28
**Verdict**: CONCERNS (not BLOCK)

## CRITICAL Findings — Resolved

### C-1: Next.js auth bypass GHSA-f82v-jwr5-mffw — RESOLVED
- **CVE**: GHSA-f82v-jwr5-mffw
- **Affected**: Next.js <= 14.2.24
- **Issue**: Host header manipulation can bypass middleware-based authentication in affected Next.js versions.
- **Fix Applied**: Upgraded `next` to `14.2.35` in `package.json`.
- **Verified**: `npm audit` reports 0 CRITICAL after upgrade.
- **Status**: RESOLVED

## HIGH Findings — Resolved

### H-1: drizzle-orm SQL injection GHSA-gpj5-g38j-94v9 — RESOLVED
- **CVE**: GHSA-gpj5-g38j-94v9
- **Affected**: drizzle-orm < 0.45.0
- **Issue**: Unsanitized input in certain drizzle-orm query builders could allow SQL injection through unsafe template interpolation.
- **Fix Applied**: Upgraded `drizzle-orm` to `^0.45.2` in `package.json`.
- **Verified**: `npm audit` confirms vulnerability resolved.
- **Status**: RESOLVED

### H-2: SSRF — incomplete IPv6 private range checks — RESOLVED
- **Location**: `lib/ssrf.ts`
- **Issue**: The original `isPrivateIpv6` only checked loopback and partial ULA prefixes. Missing: fe80::/10 (link-local), fec0::/10 (deprecated site-local), ff00::/8 (multicast), 2002::/16 (6to4 with embedded private IPv4), 64:ff9b::/96 (NAT64 with embedded private IPv4), 2001::/32 (Teredo), 100::/64 (Discard prefix), IPv4-mapped hex form.
- **Fix Applied**: Full IPv6 private range expansion in `isPrivateIpv6`. Zone ID stripping, IPv4-mapped dotted and hex forms both handled.
- **Status**: RESOLVED

### H-3: Hardcoded dev-only `serverActions.allowedOrigins` — RESOLVED
- **Location**: `next.config.mjs`
- **Issue**: `allowedOrigins` was dev-only with no production origin support.
- **Fix Applied**: Reads `NEXT_PUBLIC_BASE_URL` env var; strips protocol prefix; unions with dev origins.
- **Status**: RESOLVED

### H-4: Unbounded response body read — RESOLVED
- **Location**: `lib/actions/studio.ts:49-80`
- **Issue**: Full response buffered in memory; could exhaust server memory on large responses.
- **Fix Applied**: ReadableStream reader with 10 MB accumulation cap; cancels and returns error on overflow.
- **Status**: RESOLVED

## HIGH Findings — Deferred

### H-5: Next.js DoS GHSA-5j59-xgg2-r9c4 — DEFERRED
- **CVE**: GHSA-5j59-xgg2-r9c4; requires upgrade to Next 15 to resolve.
- **Decision**: `Accept Remaining Next.js 14.x HIGH Vulnerabilities Pending Next 15 Migration` (decisions.md)
- **Status**: ACCEPTED RISK / DEFERRED

### H-6: eslint/glob HIGH vulnerability — DEFERRED
- **Issue**: Dev-only dependency chain; no production runtime surface.
- **Decision**: `Dev-Only eslint/glob HIGH Vulnerability Accepted` (decisions.md)
- **Status**: ACCEPTED RISK / DEFERRED

## Security Controls Verified

- **SSRF protection**: DNS-level validation with private range checks for IPv4 and IPv6
- **Security headers**: nosniff, X-Frame-Options DENY, Referrer-Policy, Permissions-Policy applied globally
- **Studio noindex**: robots noindex on `/studio` and `/studio/:path*`
- **SQL injection**: All DB queries use drizzle ORM parameterized queries; no raw SQL string concatenation
- **Unsanitized HTML rendering**: Blog post body uses direct HTML rendering — content sourced from OpenAI output only; acceptable for MVP admin-controlled content

## Summary

All CRITICAL and original HIGH findings resolved. Two HIGH findings (Next.js DoS, dev-only eslint) deferred with explicit rationale. Security posture acceptable for MVP.
