"use client";

import { useState } from "react";
import Link from "next/link";
import { generatePost } from "@/lib/actions/studio";

type Phase = "idle" | "fetching" | "generating" | "persisting" | "done" | "error";

export default function StudioForm() {
  const [phase, setPhase] = useState<Phase>("idle");
  const [slug, setSlug] = useState<string | null>(null);
  const [errorMsg, setErrorMsg] = useState("");

  async function handleSubmit(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault();
    setErrorMsg("");
    setSlug(null);

    const url = String(new FormData(e.currentTarget).get("url") ?? "").trim();
    if (!url) {
      setErrorMsg("URL is required");
      return;
    }

    setPhase("fetching");

    try {
      setPhase("generating");
      const result = await generatePost(url);

      if (!result.success) {
        setPhase("error");
        setErrorMsg(result.error ?? "Generation failed");
        return;
      }

      setPhase("persisting");
      setSlug(result.slug!);
      setPhase("done");
    } catch (err) {
      setPhase("error");
      setErrorMsg(err instanceof Error ? err.message : "Unexpected error");
    }
  }

  const phaseLabel: Record<Phase, string> = {
    idle: "",
    fetching: "FETCHING CONTENT_",
    generating: "GENERATING DRAFT_",
    persisting: "PERSISTING POST_",
    done: "",
    error: "",
  };

  return (
    <div className="mx-auto max-w-2xl">
      <form onSubmit={handleSubmit} className="grid gap-6" noValidate>
        <div>
          <label
            htmlFor="url"
            className="mb-2 block font-mono text-xs uppercase tracking-widest text-text-secondary"
          >
            URL or YouTube Link
          </label>
          <input
            id="url"
            name="url"
            type="url"
            required
            disabled={phase !== "idle" && phase !== "error" && phase !== "done"}
            className="w-full border border-border-default bg-bg-subtle px-4 py-3 font-sans text-sm text-text-primary placeholder:text-text-muted focus:outline-2 focus:outline-accent-signal disabled:opacity-50"
            placeholder="https://youtube.com/watch?v=... or https://example.com/article"
          />
          {errorMsg && (
            <p className="mt-2 font-mono text-xs text-state-error" aria-live="polite">
              {errorMsg}
            </p>
          )}
        </div>

        <button
          type="submit"
          disabled={phase !== "idle" && phase !== "error" && phase !== "done"}
          className="w-fit bg-accent-signal px-6 py-3 font-mono text-xs font-semibold uppercase tracking-widest text-white transition-colors duration-150 hover:bg-accent-signal-hover disabled:opacity-50"
        >
          {phase === "idle" || phase === "error" || phase === "done"
            ? "Generate Post"
            : "PROCESSING_"}
        </button>
      </form>

      {phase !== "idle" && phase !== "error" && phase !== "done" && (
        <p className="mt-6 font-mono text-sm text-text-secondary" aria-live="polite">
          <span className="text-accent-signal">›</span> {phaseLabel[phase]}
        </p>
      )}

      {phase === "done" && slug && (
        <div className="mt-6 border border-state-success bg-state-success/10 p-6">
          <p className="mb-3 font-mono text-sm text-state-success">POST GENERATED.</p>
          <p className="font-mono text-xs text-text-secondary">
            Slug:{" "}
            <span className="text-text-primary">{slug}</span>
          </p>
          <Link
            href={`/blog/${slug}`}
            className="mt-3 inline-block font-mono text-xs uppercase tracking-widest text-accent-signal hover:underline"
          >
            Preview post →
          </Link>
        </div>
      )}
    </div>
  );
}
