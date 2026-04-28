import Link from "next/link";
import type { Post } from "@/types";

interface PostCardProps {
  post: Pick<Post, "slug" | "title" | "excerpt" | "publishedAt">;
}

export default function PostCard({ post }: PostCardProps) {
  const date = post.publishedAt
    ? new Intl.DateTimeFormat("en-US", {
        year: "numeric",
        month: "short",
        day: "numeric",
      }).format(new Date(post.publishedAt))
    : null;

  return (
    <article className="border border-border-default bg-bg-elevated p-8 transition-colors duration-150 hover:border-text-primary">
      <Link href={`/blog/${post.slug}`} className="group block">
        {date && (
          <time
            dateTime={post.publishedAt?.toISOString()}
            className="mb-3 block font-mono text-xs text-text-muted"
          >
            {date}
          </time>
        )}
        <h2 className="mb-3 font-mono text-lg font-semibold text-text-primary group-hover:text-accent-signal transition-colors duration-150">
          {post.title}
        </h2>
        {post.excerpt && (
          <p className="font-sans text-sm text-text-secondary line-clamp-3">{post.excerpt}</p>
        )}
        <span className="mt-4 block font-mono text-xs uppercase tracking-widest text-accent-signal">
          Read →
        </span>
      </Link>
    </article>
  );
}
