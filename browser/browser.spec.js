import { expect, test } from "@playwright/test";

const canvas = "flint-chart canvas";

test("clicking a mark gives Elm the record behind it", async ({ page }) => {
  await page.goto("/");
  await expect(page.locator(canvas)).toBeVisible();
  const { width, height } = await page.locator(canvas).boundingBox();
  // Flint draws on a canvas, so aim for the middle of three bars, which is the tallest.
  // The first clicks can come before Flint listens.
  await expect(async () => {
    await page
      .locator(canvas)
      .click({ position: { x: width * 0.55, y: height * 0.5 } });
    await expect(page.locator("#selected")).toHaveText("Asia 20", {
      timeout: 500,
    });
  }).toPass({ timeout: 10_000 });
});

test("a chart replaces one that failed", async ({ page }) => {
  await page.goto("/");
  await expect(page.locator(canvas)).toBeVisible();

  await page.getByRole("button", { name: "Break" }).click();
  await expect(page.getByRole("alert")).toContainText("No Such Chart");
  await expect(page.locator("#error")).toContainText("No Such Chart");
  await expect(page.locator(canvas)).toHaveCount(0);

  await page.getByRole("button", { name: "Mend" }).click();
  await expect(page.locator(canvas)).toBeVisible();
  await expect(page.getByRole("alert")).toHaveCount(0);
});
