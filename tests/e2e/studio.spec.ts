import { test, expect } from "@playwright/test";

test.describe("EST-05 — Studio YouTube post generation", () => {
  test.skip(
    !process.env.OPENAI_API_KEY,
    "Skipped: OPENAI_API_KEY not set — live OpenAI contract test requires credentials"
  );

  test("generates a blog post from YouTube URL and provides preview link", async ({ page }) => {
    await page.goto("/studio");

    await expect(page.getByLabel(/url or youtube link/i)).toBeVisible();

    await page.getByLabel(/url or youtube link/i).fill(
      "https://www.youtube.com/watch?v=dQw4w9WgXcQ"
    );
    await page.getByRole("button", { name: /generate post/i }).click();

    // Wait for generation to complete (up to 60s for OpenAI call)
    await expect(page.getByText(/post generated/i)).toBeVisible({ timeout: 60_000 });

    const previewLink = page.getByRole("link", { name: /preview post/i });
    await expect(previewLink).toBeVisible();

    const href = await previewLink.getAttribute("href");
    expect(href).toMatch(/^\/blog\/.+/);

    // Navigate to the generated post
    await previewLink.click();
    await expect(page).toHaveURL(/\/blog\/.+/);
    await expect(page.locator("h1")).toBeVisible();
  });
});

test.describe("EST-06 — Studio SSRF RFC-1918 guard", () => {
  test("rejects URL resolving to RFC-1918 address with error message", async ({ page }) => {
    await page.goto("/studio");

    await page.getByLabel(/url or youtube link/i).fill("http://192.168.1.1/secret");
    await page.getByRole("button", { name: /generate post/i }).click();

    await expect(page.getByText(/url not allowed/i)).toBeVisible({ timeout: 10_000 });
    // Form remains in error state — button re-enables
    await expect(page.getByRole("button", { name: /generate post/i })).toBeVisible();
  });

  test("rejects localhost URL", async ({ page }) => {
    await page.goto("/studio");

    await page.getByLabel(/url or youtube link/i).fill("http://localhost:8080/internal");
    await page.getByRole("button", { name: /generate post/i }).click();

    await expect(page.getByText(/url not allowed/i)).toBeVisible({ timeout: 10_000 });
  });

  test("rejects 10.x.x.x range URL", async ({ page }) => {
    await page.goto("/studio");

    await page.getByLabel(/url or youtube link/i).fill("http://10.0.0.1/admin");
    await page.getByRole("button", { name: /generate post/i }).click();

    await expect(page.getByText(/url not allowed/i)).toBeVisible({ timeout: 10_000 });
  });
});

test.describe("EST-07 — Studio noindex header", () => {
  test("GET /studio response has X-Robots-Tag: noindex header", async ({ request }) => {
    const response = await request.get("/studio");
    const robotsTag = response.headers()["x-robots-tag"];
    expect(robotsTag).toBe("noindex");
  });

  test("studio page is not linked from main navigation", async ({ page }) => {
    await page.goto("/");
    const navLinks = page.locator("nav a");
    const hrefs = await navLinks.evaluateAll((links) =>
      links.map((l) => (l as HTMLAnchorElement).href)
    );
    expect(hrefs.every((href) => !href.includes("/studio"))).toBe(true);
  });
});
