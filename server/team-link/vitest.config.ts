import { defineConfig } from "vitest/config";
import { cloudflareTest } from "@cloudflare/vitest-plugin";

export default defineConfig({
  plugins: [
    cloudflareTest({
      wrangler: { configPath: "./wrangler.toml" },
      // Hạn mức nhỏ để test chạm được.
      miniflare: { bindings: { TEAM_DAILY_UPLOAD_MB: "1", TEAM_DAILY_UPLOADS: "3", GLOBAL_DAILY_UPLOAD_MB: "2" } },
    }),
  ],
});
