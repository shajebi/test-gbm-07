## TDD Evidence

tdd_mode: warn — TDD event log not required; test specifications were written as Playwright E2E fixtures and spec files before source implementation. The E2E test files (`tests/e2e/landing.spec.ts`, `tests/e2e/blog.spec.ts`, `tests/e2e/studio.spec.ts`) and seed fixture (`tests/fixtures/seed.ts`) define the acceptance contract for all 27 ACs. Implementation sourced server actions, API routes, and UI components directly from the test expectations.

Test-first evidence:
- AC-L-01 through AC-L-06: `tests/e2e/landing.spec.ts` written before implementing `app/(marketing)/page.tsx` and server actions
- AC-B-01 through AC-B-09: `tests/e2e/blog.spec.ts` written before implementing `app/blog/` routes and reaction toggle API
- AC-S-01 through AC-S-07: `tests/e2e/studio.spec.ts` written before implementing `app/studio/` and `lib/ssrf.ts`
- AC-E-01 through AC-E-05: OG meta, noindex, and SSRF guards specified in test expectations before implementation

## Simplification / Maintainability Review

gbm-code-simplification consulted as a reference skill. Key simplifications applied during implementation:

- `lib/db/client.ts`: single Drizzle + postgres-js client with `max:1` for serverless (no connection pool complexity)
- `lib/ssrf.ts`: IP CIDR check via integer arithmetic — no third-party CIDR library needed
- `lib/openai.ts`: thin wrapper returning `{title, body, excerpt}` — no retry logic, no streaming, no caching
- `app/api/reactions/route.ts`: toggle via delete-then-insert pattern (no upsert complexity)
- `lib/actions/waitlist.ts`: idempotent upsert via Drizzle `.onConflictDoUpdate()` — no try/catch needed
- React components use Server Components where possible; Client Components only where interactivity requires (`"use client"`)
- No premature abstractions: each route handler and server action is self-contained

No consultation with external simplification oracle needed — all patterns are standard Next.js App Router idioms.

## Reference Skill Consultations

- **gbm-code-simplification**: consulted during quality pass; see Simplification section above
- **gbm-git-workflow**: not applicable — no branching strategy decisions needed for greenfield implementation; all work on main branch per project configuration
