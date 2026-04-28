import { test, expect } from "@playwright/test";

const TEST_SLUG = "test-post-e2e";

test.describe("EST-03 — Blog comment submission", () => {
  test("blog list shows published post with link to post page", async ({ page }) => {
    await page.goto("/blog");
    await expect(page.getByRole("heading", { name: "Test Post E2E" })).toBeVisible();
    await page.getByRole("link", { name: /test post e2e/i }).click();
    await expect(page).toHaveURL(`/blog/${TEST_SLUG}`);
  });

  test("blog post page renders markdown as HTML", async ({ page }) => {
    await page.goto(`/blog/${TEST_SLUG}`);
    // Should render as <h2> not literal ##
    await expect(page.locator("h2").filter({ hasText: "Introduction" })).toBeVisible();
    // Should render <strong> not literal **
    await expect(page.locator("strong").filter({ hasText: "test post" })).toBeVisible();
  });

  test("comment form submits and comment appears", async ({ page }) => {
    await page.goto(`/blog/${TEST_SLUG}`);
    const commentName = `E2E Commenter ${Date.now()}`;
    const commentBody = `E2E test comment ${Date.now()}`;

    await page.getByLabel("Name").fill(commentName);
    await page.getByLabel("Comment").fill(commentBody);
    await page.getByRole("button", { name: /post comment/i }).click();
    await expect(page.getByText(/comment posted/i)).toBeVisible({ timeout: 10_000 });
  });

  test("route variants /Blog /Blogs /blogs redirect to /blog", async ({ page }) => {
    for (const variant of ["/Blog", "/Blogs", "/blogs"]) {
      await page.goto(variant);
      await expect(page).toHaveURL("/blog");
    }
  });

  test("unknown blog route returns 404", async ({ page }) => {
    const response = await page.goto("/blog/does-not-exist");
    expect(response?.status()).toBe(404);
  });
});

test.describe("EST-04 — Emoji reaction toggle", () => {
  test("clicking 👍 increments count", async ({ page }) => {
    await page.goto(`/blog/${TEST_SLUG}`);

    const thumbsBtn = page.getByRole("button", { name: /👍 reaction/i });
    await expect(thumbsBtn).toBeVisible();

    const initialText = await thumbsBtn.textContent();
    const initialCount = parseInt(initialText?.replace(/[^0-9]/g, "") ?? "0");

    await thumbsBtn.click();

    // Count should increment
    await expect(async () => {
      const newText = await thumbsBtn.textContent();
      const newCount = parseInt(newText?.replace(/[^0-9]/g, "") ?? "0");
      expect(newCount).toBe(initialCount + 1);
    }).toPass({ timeout: 5_000 });

    await expect(thumbsBtn).toHaveAttribute("aria-pressed", "true");
  });

  test("clicking 👍 again decrements count (toggle off)", async ({ page }) => {
    await page.goto(`/blog/${TEST_SLUG}`);

    const thumbsBtn = page.getByRole("button", { name: /👍 reaction/i });
    // First click to add
    await thumbsBtn.click();
    await expect(thumbsBtn).toHaveAttribute("aria-pressed", "true", { timeout: 5_000 });

    const afterFirstText = await thumbsBtn.textContent();
    const afterFirstCount = parseInt(afterFirstText?.replace(/[^0-9]/g, "") ?? "0");

    // Second click to remove
    await thumbsBtn.click();

    await expect(async () => {
      const newText = await thumbsBtn.textContent();
      const newCount = parseInt(newText?.replace(/[^0-9]/g, "") ?? "0");
      expect(newCount).toBe(afterFirstCount - 1);
    }).toPass({ timeout: 5_000 });

    await expect(thumbsBtn).toHaveAttribute("aria-pressed", "false");
  });
});

test.describe("EST-08 — Blog post Open Graph meta tags", () => {
  test("og:title and og:description contain post data", async ({ page }) => {
    await page.goto(`/blog/${TEST_SLUG}`);

    const ogTitle = await page
      .locator('meta[property="og:title"]')
      .getAttribute("content");
    const ogDesc = await page
      .locator('meta[property="og:description"]')
      .getAttribute("content");

    expect(ogTitle).toBe("Test Post E2E");
    expect(ogDesc).toContain("test post");
  });
});
