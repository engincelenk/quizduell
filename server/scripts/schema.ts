// Gibt das SQL aus, das Better Auth für die aktuelle Konfiguration braucht.
import { DatabaseSync } from "node:sqlite";
import { getMigrations } from "better-auth/db/migration";
import { authOptions } from "../src/auth.ts";

const env = { DB: new DatabaseSync(":memory:"), AUTH_SECRET: "x".repeat(32), BASE_URL: "http://localhost", APPLE_BUNDLE_ID: "x", MAIL_FROM: "x" };
const { compileMigrations } = await getMigrations(authOptions(env as never, () => {}) as never);
console.log(await compileMigrations());
