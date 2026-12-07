import { defineConfig } from "vitest/config";
import { cloudflareTest } from "@cloudflare/vitest-plugin";

export default defineConfig({
  plugins: [
    cloudflareTest({
      wrangler: { configPath: "./wrangler.toml" },
      // Hạn mức nhỏ để test chạm được.
      // Bật dùng thử (14 ngày, 3 máy) với hạn mức file giống hệt để các test cũ không đổi.
      miniflare: { bindings: { TEAM_DAILY_UPLOAD_MB: "1", TEAM_DAILY_UPLOADS: "3", GLOBAL_DAILY_UPLOAD_MB: "2",
                               TRIAL_DAYS: "14", TRIAL_MAX_MEMBERS: "3", TRIAL_DAILY_UPLOAD_MB: "1", TRIAL_DAILY_UPLOADS: "3" } },
    }),
  ],
});
