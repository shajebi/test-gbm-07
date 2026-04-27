"use server";

import { YoutubeTranscript } from "youtube-transcript";
import { db } from "@/lib/db/client";
import { posts } from "@/lib/db/schema";
import { validateUrl } from "@/lib/ssrf";
import { generateBlogPost } from "@/lib/openai";
import { slugify } from "@/lib/slugify";

function extractYouTubeId(url: string): string | null {
  try {
    const parsed = new URL(url);
    if (parsed.hostname.includes("youtube.com")) {
      return parsed.searchParams.get("v");
    }
    if (parsed.hostname === "youtu.be") {
      return parsed.pathname.slice(1) || null;
    }
  } catch {
    return null;
  }
  return null;
}

export async function generatePost(
  url: string
): Promise<{ success: boolean; slug?: string; error?: string }> {
  const trimmed = url?.trim();
  if (!trimmed) return { success: false, error: "URL is required" };

  try {
    await validateUrl(trimmed);
  } catch (err) {
    return { success: false, error: err instanceof Error ? err.message : "URL not allowed" };
  }

  let content: string;
  const videoId = extractYouTubeId(trimmed);

  if (videoId) {
    const transcript = await YoutubeTranscript.fetchTranscript(videoId);
    content = transcript.map((t) => t.text).join(" ");
  } else {
    const response = await fetch(trimmed, {
      headers: { "User-Agent": "VanguardAI-Bot/1.0" },
      signal: AbortSignal.timeout(10_000),
    });
    if (!response.ok) {
      return { success: false, error: `Failed to fetch URL: ${response.status}` };
    }
    content = await response.text();
    // Strip HTML tags for cleaner content
    content = content.replace(/<[^>]+>/g, " ").replace(/\s+/g, " ").trim();
  }

  const generated = await generateBlogPost(content);

  let slug = slugify(generated.title);
  // Ensure uniqueness by appending timestamp if needed
  const existing = await db.query.posts.findFirst({
    where: (p, { eq }) => eq(p.slug, slug),
  });
  if (existing) {
    slug = `${slug}-${Date.now()}`;
  }

  await db.insert(posts).values({
    slug,
    title: generated.title,
    body: generated.body,
    excerpt: generated.excerpt,
    publishedAt: null,
  });

  return { success: true, slug };
}
