import { importPKCS8, SignJWT } from "jose";
import type { Env } from "./env.ts";

export const isAppleConfigured = (env: Env) => Boolean(env.APPLE_TEAM_ID && env.APPLE_KEY_ID && env.APPLE_PRIVATE_KEY);

async function post(env: Env, path: string, fields: Record<string, string>): Promise<Response> {
  const secret = await new SignJWT()
    .setProtectedHeader({ alg: "ES256", kid: env.APPLE_KEY_ID! })
    .setIssuer(env.APPLE_TEAM_ID!)
    .setSubject(env.APPLE_BUNDLE_ID)
    .setAudience("https://appleid.apple.com")
    .setIssuedAt()
    .setExpirationTime("5m")
    .sign(await importPKCS8(env.APPLE_PRIVATE_KEY!, "ES256"));
  return fetch(`https://appleid.apple.com/auth/${path}`, {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ client_id: env.APPLE_BUNDLE_ID, client_secret: secret, ...fields }).toString(),
  });
}

/** Tauscht den Anmeldecode der App gegen ein Token, das nur zum späteren Widerrufen dient. */
export async function keepAppleToken(env: Env, userId: string, code: string): Promise<void> {
  if (!isAppleConfigured(env)) return;
  const response = await post(env, "token", { grant_type: "authorization_code", code });
  if (!response.ok) throw new Error(`Apple-Token: ${response.status}`);
  const { refresh_token } = await response.json<{ refresh_token?: string }>();
  if (!refresh_token) return;
  await env.DB
    .prepare("INSERT INTO apple_token (user_id, refresh_token) VALUES (?1, ?2) ON CONFLICT (user_id) DO UPDATE SET refresh_token = ?2")
    .bind(userId, refresh_token)
    .run();
}

/** Trennt beim Kontolöschen die Verbindung zu Apple. Ein Fehler dort darf das Löschen nicht verhindern. */
export async function revokeAppleToken(env: Env, userId: string): Promise<void> {
  if (!isAppleConfigured(env)) return;
  const token = await env.DB
    .prepare("SELECT refresh_token FROM apple_token WHERE user_id = ?")
    .bind(userId)
    .first<string>("refresh_token");
  if (!token) return;
  try {
    const response = await post(env, "revoke", { token, token_type_hint: "refresh_token" });
    if (!response.ok) console.error(`Apple-Widerruf: ${response.status}`);
  } catch (error) {
    console.error("Apple-Widerruf:", error);
  }
}
