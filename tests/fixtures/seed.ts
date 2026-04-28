import postgres from "postgres";
import { drizzle } from "drizzle-orm/postgres-js";
import { posts, leads, waitlist, comments, reactions } from "../../lib/db/schema";

export async function seedTestData(connectionString: string) {
  const client = postgres(connectionString, { max: 1 });
  const db = drizzle(client);

  // Clean existing test data
  await db.delete(reactions);
  await db.delete(comments);
  await db.delete(posts);
  await db.delete(leads);
  await db.delete(waitlist);

  // Seed a published test post
  const [post] = await db
    .insert(posts)
    .values({
      slug: "test-post-e2e",
      title: "Test Post E2E",
      body: "## Introduction\n\nThis is a **test post** used for E2E testing.\n\nIt contains enough content to verify markdown rendering works correctly.",
      excerpt: "A test post for E2E validation.",
      publishedAt: new Date("2024-01-15T12:00:00Z"),
    })
    .returning();

  // Seed a draft post (not published)
  await db.insert(posts).values({
    slug: "draft-post-e2e",
    title: "Draft Post E2E",
    body: "This draft should not appear on the blog list.",
    excerpt: "Draft post excerpt.",
    publishedAt: null,
  });

  await client.end();
  return { post };
}
