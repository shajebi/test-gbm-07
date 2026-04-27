import { NextRequest, NextResponse } from "next/server";
import { db } from "@/lib/db/client";
import { comments } from "@/lib/db/schema";

export async function POST(request: NextRequest) {
  let body: unknown;
  try {
    body = await request.json();
  } catch {
    return NextResponse.json({ error: "Invalid JSON" }, { status: 400 });
  }

  const { postId, authorName, body: commentBody } = body as Record<string, string | number>;
  const name = String(authorName ?? "").trim();
  const text = String(commentBody ?? "").trim();
  const pid = Number(postId);

  if (!name) return NextResponse.json({ error: "Name is required" }, { status: 400 });
  if (!text) return NextResponse.json({ error: "Comment is required" }, { status: 400 });
  if (text.length > 2000) {
    return NextResponse.json({ error: "Comment must be 2000 characters or fewer" }, { status: 400 });
  }
  if (!pid || isNaN(pid)) return NextResponse.json({ error: "Invalid post ID" }, { status: 400 });

  const comment = await db
    .insert(comments)
    .values({ postId: pid, authorName: name, body: text })
    .returning();

  return NextResponse.json({ success: true, comment: comment[0] }, { status: 201 });
}
