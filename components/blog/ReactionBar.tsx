"use client";

import { useState, useEffect } from "react";
import { getVisitorId } from "@/lib/visitor";

interface ReactionCount {
  emoji: string;
  count: number;
  active: boolean;
}

interface ReactionBarProps {
  postId: number;
  initialCounts: ReactionCount[];
}

const EMOJIS = ["👍", "❤️", "🔥", "🤯", "👏"];

export default function ReactionBar({ postId, initialCounts }: ReactionBarProps) {
  const [counts, setCounts] = useState<ReactionCount[]>(initialCounts);
  const [loading, setLoading] = useState<string | null>(null);

  // Merge server counts with visitor's active state once client hydrates
  useEffect(() => {
    const visitorId = getVisitorId();
    if (!visitorId) return;

    // Re-fetch to get visitor-specific active states
    fetch(`/api/reactions?postId=${postId}&visitorId=${encodeURIComponent(visitorId)}`)
      .then((r) => r.json())
      .then((data) => {
        if (data.counts) setCounts(data.counts);
      })
      .catch(() => {});
  }, [postId]);

  async function handleToggle(emoji: string) {
    const visitorId = getVisitorId();
    if (!visitorId || loading) return;

    setLoading(emoji);

    try {
      const res = await fetch("/api/reactions", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ postId, emoji, visitorId }),
      });
      const data = await res.json();
      if (data.counts) {
        setCounts(data.counts);
      }
    } finally {
      setLoading(null);
    }
  }

  return (
    <div className="flex flex-wrap items-center gap-3" aria-label="Reactions">
      {EMOJIS.map((emoji) => {
        const item = counts.find((c) => c.emoji === emoji);
        const count = item?.count ?? 0;
        const active = item?.active ?? false;

        return (
          <button
            key={emoji}
            onClick={() => handleToggle(emoji)}
            disabled={loading === emoji}
            aria-pressed={active}
            aria-label={`${emoji} reaction, ${count} ${count === 1 ? "reaction" : "reactions"}`}
            className={`flex items-center gap-2 border px-3 py-2 font-mono text-xs transition-colors duration-150 focus:outline-2 focus:outline-accent-signal disabled:opacity-50 ${
              active
                ? "border-accent-signal bg-accent-signal/10 text-text-primary"
                : "border-border-default bg-bg-elevated text-text-secondary hover:border-text-primary"
            }`}
          >
            <span>{emoji}</span>
            <span>{count}</span>
          </button>
        );
      })}
    </div>
  );
}
