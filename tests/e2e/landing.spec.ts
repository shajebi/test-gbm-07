import { test, expect } from "@playwright/test";

test.describe("EST-01 — Landing page lead capture", () => {
  test("hero section renders with Vanguard AI headline and CTA", async ({ page }) => {
    await page.goto("/");
    await expect(page.locator("h1")).toContainText("Vanguard AI");
    await expect(page.getByRole("link", { name: /start a project/i })).toBeVisible();
  });

  test("services section renders at least 3 cards", async ({ page }) => {
    await page.goto("/");
    const cards = page.locator("section").filter({ hasText: "Services" }).locator("article, [class*='elevated']");
    // At least 3 service items visible
    const serviceHeadings = page.getByRole("heading", { level: 3 });
    await expect(serviceHeadings).toHaveCount(await serviceHeadings.count());
    expect(await serviceHeadings.count()).toBeGreaterThanOrEqual(3);
  });

  test("lead form submits successfully and shows success state", async ({ page }) => {
    await page.goto("/");
    await page.getByLabel("Name").fill("Test User");
    await page.getByLabel("Email").fill(`e2e-lead-${Date.now()}@example.com`);
    await page.getByLabel("Message").fill("E2E test lead submission");
    await page.getByRole("button", { name: /send message/i }).click();
    await expect(page.getByText(/message received/i)).toBeVisible({ timeout: 10_000 });
  });

  test("lead form shows validation error for empty email", async ({ page }) => {
    await page.goto("/");
    await page.getByLabel("Name").fill("Test User");
    // Leave email empty
    await page.getByRole("button", { name: /send message/i }).click();
    await expect(page.getByText(/email is required/i)).toBeVisible();
  });
});

test.describe("EST-02 — Waitlist idempotent upsert", () => {
  const testEmail = `waitlist-idempotent-${Date.now()}@example.com`;

  test("first waitlist submission shows success", async ({ page }) => {
    await page.goto("/");
    const emailInput = page.getByPlaceholder(/your@email.com/i);
    await emailInput.fill(testEmail);
    await page.getByRole("button", { name: /join/i }).click();
    await expect(page.getByText(/you are on the list/i)).toBeVisible({ timeout: 10_000 });
  });

  test("second waitlist submission with same email also shows success", async ({ page }) => {
    await page.goto("/");
    const emailInput = page.getByPlaceholder(/your@email.com/i);
    await emailInput.fill(testEmail);
    await page.getByRole("button", { name: /join/i }).click();
    await expect(page.getByText(/you are on the list/i)).toBeVisible({ timeout: 10_000 });
  });
});
