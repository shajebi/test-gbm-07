import { notFound } from "next/navigation";
import type { Metadata } from "next";
import { db } from "@/lib/db/client";
import { posts, comments, reactions } from "@/lib/db/schema";
import { eq, sql } from "drizzle-orm";
import PostBody from "@/components/blog/PostBody";
import SocialShare from "@/components/blog/SocialShare";
import CommentForm from "@/components/blog/CommentForm";
import CommentList from "@/components/blog/CommentList";
import ReactionBar from "@/components/blog/ReactionBar";

interface Props {
  params: Promise<{ slug: string }>;
}

export async function generateMetadata({ params }: Props): Promise<Metadata> {
  const { slug } = await params;
  const post = await db.query.posts.findFirst({ where: eq(posts.slug, slug) });
  if (!post) return {};

  const base = process.env.NEXT_PUBLIC_BASE_URL ?? "";

  return {
    title: post.title,
    description: post.excerpt ?? undefined,
    openGraph: {
      title: post.title,
      description: post.excerpt ?? undefined,
      url: `${base}/blog/${slug}`,
      type: "article",
    },
    twitter: {
      card: "summary",
      title: post.title,
      description: post.excerpt ?? undefined,
    },
  };
}

export default async function BlogPostPage({ params }: Props) {
  const { slug } = await params;

  const post = await db.query.posts.findFirst({ where: eq(posts.slug, slug) });
  if (!post) notFound();

  const postComments = await db
    .select()
    .from(comments)
    .where(eq(comments.postId, post.id))
    .orderBy(comments.createdAt);

  const rawCounts = await db
    .select({ emoji: reactions.emoji, count: sql<number>`count(*)::int` })
    .from(reactions)
    .where(eq(reactions.postId, post.id))
    .groupBy(reactions.emoji);

  const EMOJIS = ["👍", "❤️", "🔥", "🤯", "👏"];
  const reactionCounts = EMOJIS.map((emoji) => ({
    emoji,
    count: rawCounts.find((c) => c.emoji === emoji)?.count ?? 0,
    active: false, // hydrated client-side via useEffect in ReactionBar
  }));

  const date = post.publishedAt
    ? new Intl.DateTimeFormat("en-US", {
        year: "numeric",
        month: "long",
        day: "numeric",
      }).format(new Date(post.publishedAt))
    : null;

  return (
    <article>
      {/* Header */}
      <header className="border-b border-border-default px-6 py-16 md:px-12">
        <div className="mx-auto max-w-screen-xl">
          {date && (
            <time
              dateTime={post.publishedAt?.toISOString()}
              className="mb-4 block font-mono text-xs text-text-muted"
            >
              {date}
            </time>
          )}
          <h1 className="font-mono text-4xl font-semibold tracking-tight text-text-primary md:text-5xl">
            {post.title}
          </h1>
          {post.excerpt && (
            <p className="mt-4 max-w-2xl font-sans text-lg text-text-secondary">{post.excerpt}</p>
          )}
          <div className="mt-8">
            <SocialShare title={post.title} slug={post.slug} />
          </div>
        </div>
      </header>

      {/* Body */}
      <PostBody body={post.body} />

      {/* Reactions */}
      <section className="border-t border-border-default px-6 py-12 md:px-12">
        <div className="mx-auto max-w-screen-xl">
          <p className="mb-4 font-mono text-xs uppercase tracking-widest text-text-muted">
            Reactions
          </p>
          <ReactionBar postId={post.id} initialCounts={reactionCounts} />
        </div>
      </section>

      {/* Comments */}
      <section className="border-t border-border-default px-6 py-12 md:px-12">
        <div className="mx-auto max-w-screen-xl">
          <p className="mb-8 font-mono text-xs uppercase tracking-widest text-text-muted">
            Comments ({postComments.length})
          </p>
          <div className="grid gap-12 lg:grid-cols-2">
            <CommentList comments={postComments} />
            <CommentForm postId={post.id} />
          </div>
        </div>
      </section>
    </article>
  );
}
