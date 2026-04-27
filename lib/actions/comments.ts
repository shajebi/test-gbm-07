"use server";

import { revalidatePath } from "next/cache";
import { db } from "@/lib/db/client";
import { comments, posts } from "@/lib/db/schema";
import { eq } from "drizzle-orm";

interface CommentInput {
  postId: number;
  authorName: string;
  body: string;
}

export async function postComment(
  input: CommentInput
): Promise<{ success: boolean; error?: string }> {
  const authorName = input.authorName?.trim();
  const body = input.body?.trim();

  if (!authorName || authorName.length < 1) return { success: false, error: "Name is required" };
  if (!body || body.length < 1) return { success: false, error: "Comment is required" };
  if (body.length > 2000) return { success: false, error: "Comment must be 2000 characters or fewer" };

  const post = await db.query.posts.findFirst({ where: eq(posts.id, input.postId) });
  if (!post) return { success: false, error: "Post not found" };

  await db.insert(comments).values({ postId: input.postId, authorName, body });
  revalidatePath(`/blog/${post.slug}`);

  return { success: true };
}
