import OpenAI from "openai";

const openai = new OpenAI({ apiKey: process.env.OPENAI_API_KEY });

const model = process.env.OPENAI_MODEL ?? "gpt-4o-mini";

export interface GeneratedPost {
  title: string;
  body: string;
  excerpt: string;
}

export async function generateBlogPost(content: string): Promise<GeneratedPost> {
  const completion = await openai.chat.completions.create({
    model,
    messages: [
      {
        role: "system",
        content:
          "You are an expert technical writer for Vanguard AI, an AI consulting agency. " +
          "Given source content, write a professional blog post. " +
          "Return valid JSON with fields: title (string), body (markdown string), excerpt (1-2 sentence string). " +
          "The body should be 300-600 words in markdown format.",
      },
      {
        role: "user",
        content: `Write a blog post based on this content:\n\n${content.slice(0, 8000)}`,
      },
    ],
    response_format: { type: "json_object" },
  });

  const raw = completion.choices[0]?.message?.content ?? "{}";
  const parsed = JSON.parse(raw) as Partial<GeneratedPost>;

  if (!parsed.title || !parsed.body || !parsed.excerpt) {
    throw new Error("OpenAI returned incomplete post data");
  }

  return {
    title: String(parsed.title),
    body: String(parsed.body),
    excerpt: String(parsed.excerpt),
  };
}
