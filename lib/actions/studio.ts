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
    let transcript;
    try {
      transcript = await YoutubeTranscript.fetchTranscript(videoId);
    } catch {
      return { success: false, error: "Could not fetch YouTube transcript" };
    }
    content = transcript.map((t) => t.text).join(" ");
  } else {
    const response = await fetch(trimmed, {
      headers: { "User-Agent": "VanguardAI-Bot/1.0" },
      signal: AbortSignal.timeout(10_000),
    });
    if (!response.ok) {
      return { success: false, error: `Failed to fetch URL: ${response.status}` };
    }
    const MAX_BODY_BYTES = 10 * 1024 * 1024; // 10 MB
    const reader = response.body?.getReader();
    if (!reader) return { success: false, error: "Empty response body" };
    const chunks: Uint8Array[] = [];
    let totalBytes = 0;
    for (;;) {
      const { done, value } = await reader.read();
      if (done) break;
      totalBytes += value.byteLength;
      if (totalBytes > MAX_BODY_BYTES) {
        await reader.cancel();
        return { success: false, error: "Response body too large" };
      }
      chunks.push(value);
    }
    content = new TextDecoder().decode(
      chunks.reduce((acc, c) => {
        const merged = new Uint8Array(acc.length + c.length);
        merged.set(acc);
        merged.set(c, acc.length);
        return merged;
      }, new Uint8Array(0))
    );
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

  try {
    await db.insert(posts).values({
      slug,
      title: generated.title,
      body: generated.body,
      excerpt: generated.excerpt,
      publishedAt: null,
    });
  } catch {
    // Unique constraint violation from a concurrent insert with the same slug
    slug = `${slug}-${Date.now()}`;
    await db.insert(posts).values({
      slug,
      title: generated.title,
      body: generated.body,
      excerpt: generated.excerpt,
      publishedAt: null,
    });
  }

  return { success: true, slug };
}
