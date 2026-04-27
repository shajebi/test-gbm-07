import type { Comment } from "@/types";

interface CommentListProps {
  comments: Comment[];
}

export default function CommentList({ comments }: CommentListProps) {
  if (comments.length === 0) {
    return (
      <p className="font-mono text-xs text-text-muted">NO COMMENTS YET. BE THE FIRST.</p>
    );
  }

  return (
    <ul className="space-y-6" aria-label="Comments">
      {comments.map((comment) => (
        <li key={comment.id} className="border-l-2 border-border-default pl-6">
          <div className="mb-1 flex items-center gap-3">
            <span className="font-mono text-sm font-semibold text-text-primary">
              {comment.authorName}
            </span>
            <time
              dateTime={comment.createdAt.toISOString()}
              className="font-mono text-xs text-text-muted"
            >
              {new Intl.DateTimeFormat("en-US", {
                year: "numeric",
                month: "short",
                day: "numeric",
              }).format(new Date(comment.createdAt))}
            </time>
          </div>
          <p className="font-sans text-sm text-text-secondary">{comment.body}</p>
        </li>
      ))}
    </ul>
  );
}
