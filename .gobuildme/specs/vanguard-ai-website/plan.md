---
artifact_type: plan
feature: vanguard-ai-website
created_timestamp: "2026-04-27T18:28:00Z"
---

# Implementation Plan — vanguard-ai-website

## Technical Context

| Dimension | Choice |
|-----------|--------|
| Framework | Next.js 14 App Router, TypeScript 5 strict |
| Styling | Tailwind CSS v3 + design tokens from docs/DESIGN.md |
| ORM | Drizzle ORM + drizzle-kit, postgres-js driver |
| Database | Postgres 16, Docker port 6732 |
| AI | OpenAI SDK, gpt-4o-mini (OPENAI_MODEL env var) |
| YouTube | youtube-transcript npm |
| Markdown | react-markdown + rehype-sanitize |
| E2E | Playwright, port 6700 |

## Estimated Scope

~52 files, ~2600 LoC across all surfaces.

## Project Structure

```
vanguard-ai-website/
├── app/
│   ├── layout.tsx                    # Root layout, Geist fonts, dark bg
│   ├── page.tsx                      # Landing page
│   ├── globals.css                   # Tailwind base + design tokens
│   ├── blog/
│   │   ├── page.tsx                  # Blog list
│   │   └── [slug]/
│   │       └── page.tsx              # Blog post detail + OG metadata
│   ├── studio/
│   │   └── page.tsx                  # Hidden studio UI
│   └── api/
│       ├── reactions/
│       │   └── route.ts              # POST /api/reactions
│       ├── comments/
│       │   └── route.ts              # POST /api/comments
│       ├── leads/
│       │   └── route.ts              # POST /api/leads
│       └── waitlist/
│           └── route.ts              # POST /api/waitlist
├── components/
│   ├── layout/
│   │   ├── Navbar.tsx
│   │   └── Footer.tsx
│   ├── landing/
│   │   ├── Hero.tsx
│   │   ├── Services.tsx
│   │   ├── About.tsx
│   │   ├── LeadForm.tsx
│   │   └── Waitlist.tsx
│   ├── blog/
│   │   ├── PostCard.tsx
│   │   ├── PostBody.tsx
│   │   ├── CommentForm.tsx
│   │   ├── CommentList.tsx
│   │   ├── ReactionBar.tsx
│   │   └── SocialShare.tsx
│   └── studio/
│       └── StudioForm.tsx
├── lib/
│   ├── db/
│   │   ├── schema.ts                 # Drizzle table definitions
│   │   ├── client.ts                 # Drizzle client singleton
│   │   └── migrations/               # drizzle-kit generated migrations
│   ├── actions/
│   │   ├── leads.ts                  # Server action: submitLead
│   │   ├── waitlist.ts               # Server action: joinWaitlist
│   │   ├── comments.ts               # Server action: postComment
│   │   └── studio.ts                 # Server action: generatePost
│   ├── openai.ts                     # OpenAI client + generateBlogPost()
│   ├── ssrf.ts                       # SSRF guard: validateUrl()
│   ├── slugify.ts                    # Slug generation utility
│   └── visitor.ts                    # Visitor ID localStorage helper
├── types/
│   └── index.ts                      # Shared TypeScript types
├── tests/
│   ├── e2e/
│   │   ├── landing.spec.ts           # EST-01, EST-02
│   │   ├── blog.spec.ts              # EST-03, EST-04, EST-08
│   │   └── studio.spec.ts            # EST-05, EST-06, EST-07
│   ├── global-setup.ts               # DB seed for E2E
│   └── fixtures/
│       └── seed.ts                   # Test data seeder
├── drizzle.config.ts
├── playwright.config.ts
├── tailwind.config.ts
├── next.config.ts
├── tsconfig.json
├── package.json
├── Makefile
├── docker-compose.yml
├── .env.example
└── README.md
```

## Phase 0 — Infrastructure

1. Initialize Next.js 14 app with TypeScript and Tailwind
2. Configure Tailwind with design tokens from docs/DESIGN.md
3. Add Drizzle ORM, drizzle-kit, postgres-js
4. Write Drizzle schema (5 tables)
5. Write Docker Compose for Postgres on port 6732
6. Write .env.example with all required variables
7. Write Makefile with all targets
8. Write drizzle.config.ts
9. Generate and apply initial migrations
10. Configure Next.js for port 6700

## Phase 1 — Core Application

11. Root layout.tsx (Geist fonts, dark canvas, Navbar, Footer)
12. globals.css with Tailwind base and design tokens
13. Navbar component (no /studio link)
14. Footer component
15. Landing page (/) assembling Hero, Services, About, LeadForm, Waitlist
16. Hero component
17. Services component (3+ cards)
18. About component
19. LeadForm component + submitLead server action
20. Waitlist component + joinWaitlist server action (idempotent upsert)
21. POST /api/leads route handler
22. POST /api/waitlist route handler
23. Blog list page (/blog) — published posts only, ordered by published_at DESC
24. PostCard component
25. Blog post page (/blog/[slug]) with generateMetadata()
26. PostBody component with react-markdown + rehype-sanitize
27. SocialShare component (Twitter/X + LinkedIn links)
28. CommentForm + postComment server action
29. CommentList component
30. POST /api/comments route handler with validation
31. ReactionBar component with visitor ID from localStorage
32. POST /api/reactions route handler (toggle logic)
33. visitor.ts localStorage helper
34. Studio page (/studio) with X-Robots-Tag header
35. StudioForm component
36. lib/ssrf.ts SSRF guard (dns.promises.lookup + RFC-1918 check)
37. lib/openai.ts generateBlogPost() function
38. lib/slugify.ts utility
39. generatePost server action (SSRF → fetch/transcript → OpenAI → Drizzle insert)

## Phase 2 — Testing and Documentation

40. playwright.config.ts (webServer port 6700, globalSetup)
41. tests/global-setup.ts (DB connection + seed)
42. tests/fixtures/seed.ts (test posts, etc.)
43. tests/e2e/landing.spec.ts (EST-01 lead form, EST-02 waitlist idempotency)
44. tests/e2e/blog.spec.ts (EST-03 comment, EST-04 reaction toggle, EST-08 OG tags)
45. tests/e2e/studio.spec.ts (EST-05 YouTube post, EST-06 SSRF RFC-1918, EST-07 noindex header)
46. README.md
47. Technical documentation

## End-State Verification Plan

| Suite ID | User Journey | Suite Type | Framework | Command | Required | Surface Paths | Environment |
|----------|-------------|------------|-----------|---------|----------|---------------|-------------|
| EST-01 | Landing page lead capture | ui_e2e | playwright | npx playwright test tests/e2e/landing.spec.ts -g "EST-01" | Yes | / | clean |
| EST-02 | Waitlist idempotent upsert | ui_e2e | playwright | npx playwright test tests/e2e/landing.spec.ts -g "EST-02" | Yes | / | clean |
| EST-03 | Blog comment submission | ui_e2e | playwright | npx playwright test tests/e2e/blog.spec.ts -g "EST-03" | Yes | /blog, /blog/[slug] | clean |
| EST-04 | Emoji reaction toggle | ui_e2e | playwright | npx playwright test tests/e2e/blog.spec.ts -g "EST-04" | Yes | /blog/[slug] | clean |
| EST-05 | Studio YouTube post generation | ui_e2e | playwright | npx playwright test tests/e2e/studio.spec.ts -g "EST-05" | Yes | /studio, /blog/[slug] | clean |
| EST-06 | Studio SSRF RFC-1918 guard | ui_e2e | playwright | npx playwright test tests/e2e/studio.spec.ts -g "EST-06" | Yes | /studio | clean |
| EST-07 | Studio noindex header | ui_e2e | playwright | npx playwright test tests/e2e/studio.spec.ts -g "EST-07" | Yes | /studio | clean |
| EST-08 | Blog post Open Graph meta tags | ui_e2e | playwright | npx playwright test tests/e2e/blog.spec.ts -g "EST-08" | Yes | /blog/[slug] | clean |

## Constitution Alignment

- No hardcoded data or mock logic
- TypeScript strict mode throughout
- Server actions for mutations (not client-side fetch where possible)
- SSRF protection for all external URL fetches
- Input sanitization via rehype-sanitize for markdown
- No authentication needed per PRD; studio URL-only hidden access is spec'd behavior

## Key Judgment Calls

1. **gpt-4o-mini over gpt-5-nano**: gpt-5-nano doesn't exist; gpt-4o-mini is current cost-efficient choice; OPENAI_MODEL env var preserves future flexibility
2. **Drizzle over Prisma**: Drizzle has zero runtime overhead; better serverless behavior; simpler migration flow
3. **Route handlers for reactions/comments API**: These need to be called from client components (ReactionBar uses localStorage); server actions don't work from client components without form submissions
4. **Server actions for leads/waitlist/comments**: Form-submission-based mutations; server actions are idiomatic for Next.js App Router
5. **postgres-js with max:1**: Prevents connection pool exhaustion in serverless/Edge context
