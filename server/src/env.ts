export interface Env {
  DB: D1Database;
  /** Die Fragen aus QuizCore, siehe wrangler.jsonc */
  ASSETS: Fetcher;
  /** Bremsen je Anmeldung, siehe wrangler.jsonc */
  API_LIMIT: RateLimit;
  CODE_LIMIT: RateLimit;
  APPLE_BUNDLE_ID: string;
  /** Geheimnisse, nur per `wrangler secret put` oder lokal in `.dev.vars`. */
  AUTH_SECRET: string;
  /** Absender der Anmeldemails. Steht nicht im Repo, weil es öffentlich ist. */
  MAIL_FROM?: string;
  RESEND_API_KEY?: string;
  /** Name und Anschrift für das Impressum und die Adresse für Hilfe und Meldungen. */
  OPERATOR?: string;
  CONTACT_EMAIL?: string;
  /** "1" erlaubt allen ein Duell gegen den Testgegner. Nur bis zur Veröffentlichung. */
  TEST_DUELS?: string;
  /** Fester Code für das Konto der App-Store-Prüfung. Ohne ihn gibt es dieses Konto nicht. */
  REVIEW_CODE?: string;
  /** Höchstzahl der Codemails am Tag, passend zum Tarif von Resend. */
  DAILY_LOGIN_MAILS?: string;
  /** Schlüssel für "Mit Apple anmelden", nötig zum Widerrufen beim Kontolöschen. */
  APPLE_TEAM_ID?: string;
  APPLE_KEY_ID?: string;
  APPLE_PRIVATE_KEY?: string;
  /** Nur lokal: schreibt den Code ins Protokoll, statt ihn zu verschicken. */
  LOG_LOGIN_CODES?: string;
  /** Nur in Tests: Fingerabdruck einer eigenen Wurzel statt der von Apple. */
  TEST_ROOT_FINGERPRINT?: string;
}
