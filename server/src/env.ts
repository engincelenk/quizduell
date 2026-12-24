export interface Env {
  DB: D1Database;
  APPLE_BUNDLE_ID: string;
  /** Geheimnisse, nur per `wrangler secret put` oder lokal in `.dev.vars`. */
  AUTH_SECRET: string;
  /** Absender der Anmeldemails. Steht nicht im Repo, weil es öffentlich ist. */
  MAIL_FROM?: string;
  RESEND_API_KEY?: string;
  /** Nur lokal: schreibt den Code ins Protokoll, statt ihn zu verschicken. */
  LOG_LOGIN_CODES?: string;
}
