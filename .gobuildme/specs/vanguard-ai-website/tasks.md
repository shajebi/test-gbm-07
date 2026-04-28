---
artifact_type: tasks
feature: vanguard-ai-website
created_timestamp: "2026-04-27T18:28:00Z"
phase: tasks
---

# Tasks — vanguard-ai-website

## Phase 0 — Infrastructure

- [x] T-01 — Initialize Next.js 14 app with TypeScript strict and Tailwind CSS
- [x] T-02 — Configure Tailwind with design tokens from docs/DESIGN.md (colors, typography, spacing)
- [x] T-03 — Add Drizzle ORM, drizzle-kit, and postgres-js driver dependencies
- [x] T-04 — Write Drizzle schema (posts, leads, waitlist, comments, reactions tables)
- [x] T-05 — Write Docker Compose for Postgres 16 on port 6732
- [x] T-06 — Write .env.example with all required variables (DATABASE_URL, OPENAI_API_KEY, OPENAI_MODEL, NEXT_PUBLIC_BASE_URL)
- [x] T-07 — Write Makefile with targets: dev, build, db:up, db:migrate, db:studio, test, test:e2e, lint, format
- [x] T-08 — Write drizzle.config.ts pointing to lib/db/schema.ts and lib/db/migrations/
- [x] T-09 — Generate and apply initial Drizzle migrations
- [x] T-10 — Configure Next.js for port 6700 in next.config.ts

## Phase 1 — Core Application

### Layout and Navigation

- [x] T-11 — Root layout.tsx: Geist fonts, dark canvas (#0A0A0A), Navbar, Footer, metadata
- [x] T-12 — globals.css with Tailwind base directives and CSS design token variables
- [x] T-13 — Navbar component: logo, nav links (home, blog), no /studio link
- [x] T-14 — Footer component: brand, copyright, social links

### Landing Page

- [x] T-15 — Landing page (/) assembling Hero, Services, About, LeadForm, Waitlist sections
- [x] T-16 — Hero component: headline, subheadline, CTA button
- [x] T-17 — Services component: 3+ service cards with icon, title, description
- [x] T-18 — About component: agency story/mission prose section
- [x] T-19 — LeadForm component: name + email fields, form validation, success/error feedback
- [x] T-20 — submitLead server action: validate, insert into leads table, return result
- [x] T-21 — Waitlist component: email field, idempotent upsert, success/already-joined feedback
- [x] T-22 — joinWaitlist server action: validate email, upsert into waitlist table
- [x] T-23 — POST /api/leads route handler: validate body, call submitLead, return JSON
- [x] T-24 — POST /api/waitlist route handler: validate body, call joinWaitlist, return JSON

### Blog

- [x] T-25 — Blog list page (/blog): query published posts ordered by published_at DESC, render PostCard list
- [x] T-26 — PostCard component: title, excerpt, date, slug link
- [x] T-27 — Blog post page (/blog/[slug]): fetch by slug, generateMetadata() for OG tags, 404 on missing
- [x] T-28 — PostBody component: render markdown body with react-markdown + rehype-sanitize
- [x] T-29 — SocialShare component: Twitter/X and LinkedIn share links using post title + URL
- [x] T-30 — CommentForm component: name + body fields, client-side validation, submit via server action
- [x] T-31 — postComment server action: validate, insert into comments table, revalidatePath
- [x] T-32 — CommentList component: fetch approved comments for post, render list
- [x] T-33 — POST /api/comments route handler: validate body, insert comment, return JSON
- [x] T-34 — ReactionBar component: fetch current counts, toggle via API, use visitor ID from localStorage
- [x] T-35 — POST /api/reactions route handler: read visitor ID header, toggle reaction (insert or delete), return updated counts
- [x] T-36 — visitor.ts: localStorage helper — get or generate persistent anonymous visitor UUID

### Studio

- [x] T-37 — Studio page (/studio): server component with X-Robots-Tag: noindex header, render StudioForm
- [x] T-38 — StudioForm component: URL/YouTube input, generate button, status display, link to created post
- [x] T-39 — lib/ssrf.ts: validateUrl() — DNS resolve + RFC-1918 CIDR block (10/8, 172.16/12, 192.168/16, 127/8)
- [x] T-40 — lib/openai.ts: OpenAI client singleton + generateBlogPost(content) returning {title, body, excerpt}
- [x] T-41 — lib/slugify.ts: slugify(title) utility — lowercase, alphanumeric + hyphens
- [x] T-42 — generatePost server action: SSRF guard → fetch URL or youtube-transcript → OpenAI → Drizzle insert → return slug

## Phase 2 — Testing and Documentation

- [x] T-43 — playwright.config.ts: webServer port 6700, globalSetup path, baseURL, test dir
- [x] T-44 — tests/global-setup.ts: DB connection via postgres-js, run seed, teardown hook
- [x] T-45 — tests/fixtures/seed.ts: insert test published post, test draft post into Postgres
- [x] T-46 — tests/e2e/landing.spec.ts: EST-01 lead form submission, EST-02 waitlist idempotency
- [x] T-47 — tests/e2e/blog.spec.ts: EST-03 comment submission, EST-04 reaction toggle, EST-08 OG meta tags
- [x] T-48 — tests/e2e/studio.spec.ts: EST-05 YouTube post generation, EST-06 SSRF RFC-1918 guard, EST-07 noindex header
- [x] T-49 — README.md: project overview, prerequisites, setup instructions, env vars, run/test commands
- [x] T-50 — Technical documentation: architecture overview, data model, API contracts, E2E test matrix
