export interface Env {
  DB: D1Database;
  APPLE_BUNDLE_ID: string;
  BASE_URL: string;
  MAIL_FROM: string;
  /** Geheimnisse, nur per `wrangler secret put` oder lokal in `.dev.vars`. */
  AUTH_SECRET: string;
  RESEND_API_KEY?: string;
  /** Nur lokal: schreibt den Code ins Protokoll, statt ihn zu verschicken. */
  LOG_LOGIN_CODES?: string;
}
