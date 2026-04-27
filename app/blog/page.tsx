import { db } from "@/lib/db/client";
import { posts } from "@/lib/db/schema";
import { desc, isNotNull } from "drizzle-orm";
import PostCard from "@/components/blog/PostCard";
import type { Metadata } from "next";

export const metadata: Metadata = {
  title: "Blog",
  description: "Insights, case studies, and technical writing from the Vanguard AI team.",
};

export default async function BlogPage() {
  const allPosts = await db
    .select()
    .from(posts)
    .where(isNotNull(posts.publishedAt))
    .orderBy(desc(posts.publishedAt));

  return (
    <div className="min-h-screen px-6 py-24 md:px-12">
      <div className="mx-auto max-w-screen-xl">
        <p className="mb-2 font-mono text-xs uppercase tracking-widest text-accent-signal">
          Blog
        </p>
        <h1 className="mb-16 font-mono text-4xl font-semibold tracking-tight text-text-primary md:text-5xl">
          Writing.
        </h1>

        {allPosts.length === 0 ? (
          <p className="font-mono text-sm text-text-muted">NO POSTS YET.</p>
        ) : (
          <div className="grid gap-px border border-border-default bg-border-default md:grid-cols-2 lg:grid-cols-3">
            {allPosts.map((post) => (
              <PostCard key={post.id} post={post} />
            ))}
          </div>
        )}
      </div>
    </div>
  );
}
