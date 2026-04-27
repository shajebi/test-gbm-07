"use client";

import { useState } from "react";
import { postComment } from "@/lib/actions/comments";

interface CommentFormProps {
  postId: number;
}

export default function CommentForm({ postId }: CommentFormProps) {
  const [status, setStatus] = useState<"idle" | "loading" | "success" | "error">("idle");
  const [errorMsg, setErrorMsg] = useState("");
  const [fieldErrors, setFieldErrors] = useState<Record<string, string>>({});

  async function handleSubmit(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault();
    setFieldErrors({});
    setErrorMsg("");

    const form = e.currentTarget;
    const data = new FormData(form);
    const authorName = String(data.get("authorName") ?? "").trim();
    const body = String(data.get("body") ?? "").trim();

    const errors: Record<string, string> = {};
    if (!authorName) errors.authorName = "Name is required";
    if (!body) errors.body = "Comment is required";
    if (body.length > 2000) errors.body = "Comment must be 2000 characters or fewer";
    if (Object.keys(errors).length > 0) {
      setFieldErrors(errors);
      return;
    }

    setStatus("loading");
    const result = await postComment({ postId, authorName, body });

    if (result.success) {
      setStatus("success");
      form.reset();
    } else {
      setStatus("error");
      setErrorMsg(result.error ?? "Something went wrong");
    }
  }

  return (
    <div className="border border-border-default bg-bg-elevated p-8">
      <h3 className="mb-6 font-mono text-sm font-semibold uppercase tracking-widest text-text-primary">
        Leave a Comment
      </h3>

      {status === "success" ? (
        <p className="font-mono text-sm text-state-success" aria-live="polite">
          COMMENT POSTED.
        </p>
      ) : (
        <form onSubmit={handleSubmit} className="grid gap-4" noValidate>
          <div>
            <label
              htmlFor="authorName"
              className="mb-2 block font-mono text-xs uppercase tracking-widest text-text-secondary"
            >
              Name
            </label>
            <input
              id="authorName"
              name="authorName"
              type="text"
              required
              className={`w-full border bg-bg-subtle px-4 py-3 font-sans text-sm text-text-primary placeholder:text-text-muted focus:outline-2 focus:outline-accent-signal ${
                fieldErrors.authorName ? "border-state-error" : "border-border-default"
              }`}
              placeholder="Your name"
            />
            {fieldErrors.authorName && (
              <p className="mt-1 font-mono text-xs text-state-error" aria-live="polite">
                {fieldErrors.authorName}
              </p>
            )}
          </div>

          <div>
            <label
              htmlFor="body"
              className="mb-2 block font-mono text-xs uppercase tracking-widest text-text-secondary"
            >
              Comment
            </label>
            <textarea
              id="body"
              name="body"
              rows={4}
              required
              maxLength={2000}
              className={`w-full border bg-bg-subtle px-4 py-3 font-sans text-sm text-text-primary placeholder:text-text-muted focus:outline-2 focus:outline-accent-signal ${
                fieldErrors.body ? "border-state-error" : "border-border-default"
              }`}
              placeholder="Share your thoughts..."
            />
            {fieldErrors.body && (
              <p className="mt-1 font-mono text-xs text-state-error" aria-live="polite">
                {fieldErrors.body}
              </p>
            )}
          </div>

          {status === "error" && (
            <p className="font-mono text-xs text-state-error" aria-live="polite">
              {errorMsg}
            </p>
          )}

          <button
            type="submit"
            disabled={status === "loading"}
            className="w-fit bg-accent-signal px-6 py-3 font-mono text-xs font-semibold uppercase tracking-widest text-white transition-colors duration-150 hover:bg-accent-signal-hover disabled:opacity-50"
          >
            {status === "loading" ? "POSTING_" : "Post Comment"}
          </button>
        </form>
      )}
    </div>
  );
}
