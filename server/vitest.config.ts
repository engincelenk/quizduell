import { cloudflareTest, readD1Migrations } from "@cloudflare/vitest-plugin";
import { defineConfig } from "vitest/config";

export default defineConfig(async () => ({
  plugins: [
    cloudflareTest({
      wrangler: { configPath: "./wrangler.jsonc" },
      miniflare: {
        bindings: {
          TEST_MIGRATIONS: await readD1Migrations("./migrations"),
          AUTH_SECRET: "nur-fuer-tests-0123456789abcdef-0123456789",
          RESEND_API_KEY: "test",
          MAIL_FROM: "Quizkrake <login@example.com>",
          CONTACT_EMAIL: "hilfe@example.com",
          OPERATOR: "Erika Beispiel\nMusterweg 1",
          REVIEW_CODE: "428193",
        },
      },
    }),
  ],
  test: {
    // Ein ganzes Duell braucht auf langsamen Rechnern mehr als die üblichen 5 Sekunden.
    testTimeout: 30_000, setupFiles: ["./test/setup.ts"] },
}));
