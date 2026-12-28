import { defineConfig } from "@playwright/test";

export default defineConfig({
  testDir: import.meta.dirname,
  outputDir: "../test-results",
  use: {
    baseURL: "http://localhost:8093",
    // Set CHROME_PATH to use a Chrome you have instead of Playwright's download.
    launchOptions: { executablePath: process.env.CHROME_PATH },
  },
  webServer: {
    command: "npx --no-install vite --config vite.config.js",
    cwd: import.meta.dirname,
    url: "http://localhost:8093",
  },
});
