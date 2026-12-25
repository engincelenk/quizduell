import type { Env } from "./env.ts";
import { sign } from "./signing.ts";

export type BanScope = "chat" | "alles";
const keepFor = 365 * 24 * 60 * 60 * 1000;

/** Prüfwerte von E-Mail und Apple-Kennung. Daran erkennen wir eine Neuanmeldung, ohne die Daten zu behalten. */
async function keysOf(env: Env, userId: string): Promise<string[]> {
  const { results } = await env.DB
    .prepare(
      `SELECT 'mail:' || lower(email) id FROM "user" WHERE id = ?1
       UNION ALL SELECT 'apple:' || accountId FROM account WHERE userId = ?1 AND providerId = 'apple'`,
    )
    .bind(userId)
    .all<{ id: string }>();
  return Promise.all(results.map(({ id }) => sign(env, `sperre:${id}`)));
}

/** Eine spätere mildere Entscheidung hebt eine volle Sperre nicht nebenbei auf. */
export const banStatement = (db: D1Database, userId: string, scope: BanScope) =>
  db
    .prepare(
      `INSERT INTO ban (user_id, scope, created_at) VALUES (?1, ?2, ?3)
       ON CONFLICT (user_id) DO UPDATE SET scope = CASE scope WHEN 'alles' THEN 'alles' ELSE ?2 END`,
    )
    .bind(userId, scope, Date.now());

/** Vor dem Löschen eines gesperrten Kontos. */
export async function rememberBan(env: Env, userId: string): Promise<void> {
  const scope = await env.DB.prepare("SELECT scope FROM ban WHERE user_id = ?").bind(userId).first<BanScope>("scope");
  if (!scope) return;
  const expires = Date.now() + keepFor;
  await env.DB.batch(
    (await keysOf(env, userId)).map((key) =>
      env.DB.prepare("INSERT OR REPLACE INTO ban_key (key, scope, expires_at) VALUES (?, ?, ?)").bind(key, scope, expires),
    ),
  );
}

/** Beim ersten Speichern eines Profils: War dieser Mensch schon gesperrt? */
export async function restoreBan(env: Env, userId: string): Promise<void> {
  const keys = await keysOf(env, userId);
  const scope = await env.DB
    .prepare("SELECT scope FROM ban_key WHERE key IN (SELECT value FROM json_each(?)) AND expires_at > ? ORDER BY scope LIMIT 1")
    .bind(JSON.stringify(keys), Date.now())
    .first<BanScope>("scope");
  if (scope) await banStatement(env.DB, userId, scope).run();
}

export async function liftBan(env: Env, userId: string): Promise<void> {
  const keys = await keysOf(env, userId);
  await env.DB.batch([
    env.DB.prepare("DELETE FROM ban WHERE user_id = ?").bind(userId),
    env.DB.prepare("DELETE FROM ban_key WHERE key IN (SELECT value FROM json_each(?))").bind(JSON.stringify(keys)),
  ]);
}
