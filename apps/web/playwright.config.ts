import { defineConfig } from "@playwright/test";

export default defineConfig({
  testDir: "./e2e",
  workers: 2,
  use: { baseURL: "http://127.0.0.1:3100", channel: "chrome" },
  webServer: [
    { command: "node e2e/stub-core.ts", port: 3101, reuseExistingServer: false },
    {
      command: "pnpm start -p 3100 -H 127.0.0.1",
      url: "http://127.0.0.1:3100",
      reuseExistingServer: false,
      env: { MFW_CORE_URL: "http://127.0.0.1:3101/v1", MFW_FINANCIAL_URL: "http://127.0.0.1:3101/v1", MFW_GOOGLE_CLIENT_ID: "", MFW_ADSENSE_CLIENT: "ca-pub-test", MFW_ADSENSE_SLOT: "1", MFW_SUPPORT_EMAIL: "recurso@example.com" },
    },
  ],
});
