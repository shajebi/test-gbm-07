import { NextRequest, NextResponse } from "next/server";
import { db } from "@/lib/db/client";
import { reactions } from "@/lib/db/schema";
import { and, eq, sql } from "drizzle-orm";

const ALLOWED_EMOJIS = ["👍", "❤️", "🔥", "🤯", "👏"];

export async function GET(request: NextRequest) {
  const { searchParams } = new URL(request.url);
  const pid = Number(searchParams.get("postId"));
  const vid = searchParams.get("visitorId") ?? "";

  if (!pid || isNaN(pid)) return NextResponse.json({ error: "Invalid post ID" }, { status: 400 });

  const rawCounts = await db
    .select({ emoji: reactions.emoji, count: sql<number>`count(*)::int` })
    .from(reactions)
    .where(eq(reactions.postId, pid))
    .groupBy(reactions.emoji);

  const visitorReactions = vid
    ? await db
        .select({ emoji: reactions.emoji })
        .from(reactions)
        .where(and(eq(reactions.postId, pid), eq(reactions.visitorId, vid)))
    : [];

  const activeEmojis = new Set(visitorReactions.map((r) => r.emoji));

  const counts = ALLOWED_EMOJIS.map((emoji) => ({
    emoji,
    count: rawCounts.find((c) => c.emoji === emoji)?.count ?? 0,
    active: activeEmojis.has(emoji),
  }));

  return NextResponse.json({ counts });
}

export async function POST(request: NextRequest) {
  let body: unknown;
  try {
    body = await request.json();
  } catch {
    return NextResponse.json({ error: "Invalid JSON" }, { status: 400 });
  }

  const { postId, emoji, visitorId } = body as Record<string, string | number>;
  const pid = Number(postId);
  const emojiStr = String(emoji ?? "").trim();
  const vid = String(visitorId ?? "").trim();

  if (!pid || isNaN(pid)) return NextResponse.json({ error: "Invalid post ID" }, { status: 400 });
  if (!ALLOWED_EMOJIS.includes(emojiStr)) {
    return NextResponse.json({ error: "Invalid emoji" }, { status: 400 });
  }
  if (!vid) return NextResponse.json({ error: "Visitor ID required" }, { status: 400 });

  const existing = await db.query.reactions.findFirst({
    where: and(
      eq(reactions.postId, pid),
      eq(reactions.visitorId, vid),
      eq(reactions.emoji, emojiStr)
    ),
  });

  if (existing) {
    await db
      .delete(reactions)
      .where(
        and(
          eq(reactions.postId, pid),
          eq(reactions.visitorId, vid),
          eq(reactions.emoji, emojiStr)
        )
      );
  } else {
    await db.insert(reactions).values({ postId: pid, visitorId: vid, emoji: emojiStr });
  }

  const rawCounts = await db
    .select({ emoji: reactions.emoji, count: sql<number>`count(*)::int` })
    .from(reactions)
    .where(eq(reactions.postId, pid))
    .groupBy(reactions.emoji);

  const visitorRows = await db
    .select({ emoji: reactions.emoji })
    .from(reactions)
    .where(and(eq(reactions.postId, pid), eq(reactions.visitorId, vid)));

  const activeEmojis = new Set(visitorRows.map((r) => r.emoji));

  const counts = ALLOWED_EMOJIS.map((emoji) => ({
    emoji,
    count: rawCounts.find((c) => c.emoji === emoji)?.count ?? 0,
    active: activeEmojis.has(emoji),
  }));

  return NextResponse.json({ success: true, toggled: !existing, counts });
}
