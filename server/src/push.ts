import { importPKCS8, SignJWT } from "jose";
import { isAppleConfigured } from "./apple.ts";
import { other, playerOn, type DuelRow, type Side } from "./duel.ts";
import type { Env } from "./env.ts";
import { appLanguage, loadLanguage } from "./language.ts";
import { loadProfile } from "./profile.ts";
import { texts, type Texts } from "./texts.ts";

/** Apple lehnt Schlüssel ab, die öfter als alle 20 Minuten wechseln. */
const keyLifetime = 40 * 60 * 1000;
let cachedKey: { text: string; madeAt: number } | undefined;

async function accessKey(env: Env): Promise<string> {
  if (!cachedKey || Date.now() - cachedKey.madeAt > keyLifetime) {
    const text = await new SignJWT()
      .setProtectedHeader({ alg: "ES256", kid: env.APPLE_KEY_ID! })
      .setIssuer(env.APPLE_TEAM_ID!)
      .setIssuedAt()
      .sign(await importPKCS8(env.APPLE_PRIVATE_KEY!, "ES256"));
    cachedKey = { text, madeAt: Date.now() };
  }
  return cachedKey.text;
}

async function deliver(env: Env, token: string, text: string, duelId: string, topic: string): Promise<void> {
  try {
    const response = await fetch(`https://api.push.apple.com/3/device/${token}`, {
      method: "POST",
      headers: {
        authorization: `bearer ${await accessKey(env)}`,
        "apns-topic": env.APPLE_BUNDLE_ID,
        "apns-push-type": "alert",
        // Eine neuere Mitteilung mit derselben Kennung ersetzt die alte.
        "apns-collapse-id": `${topic}-${duelId}`,
        "apns-expiration": String(Math.floor(Date.now() / 1000) + 24 * 60 * 60),
      },
      body: JSON.stringify({ aps: { alert: { title: "Quizkrake", body: text }, sound: "default", "thread-id": duelId }, duelId }),
    });
    if (response.ok) return;
    const { reason } = await response.json<{ reason?: string }>().catch(() => ({ reason: undefined }));
    if (response.status === 410 || reason === "BadDeviceToken") {
      await env.DB.prepare("DELETE FROM device WHERE token = ?").bind(token).run();
    } else {
      console.error(`Mitteilung: ${response.status} ${reason}`);
    }
  } catch (error) {
    // Ein Gerät darf die anderen nicht aufhalten.
    console.error("Mitteilung:", error);
  }
}

/** Schickt eine Mitteilung an alle Geräte eines Spielers. */
async function push(env: Env, userId: string, text: (texts: Texts["push"]) => string, duelId: string, topic: string): Promise<void> {
  if (!isAppleConfigured(env)) return;
  const body = text(texts[await loadLanguage(env.DB, userId)].push);
  const { results } = await env.DB.prepare("SELECT token FROM device WHERE user_id = ?").bind(userId).all<{ token: string }>();
  await Promise.all(results.map(({ token }) => deliver(env, token, body, duelId, topic)));
}

const nameOf = async (env: Env, duel: DuelRow, side: Side) => {
  const id = playerOn(duel, side);
  return (id && (await loadProfile(env.DB, id))?.nickname) || null;
};

/** Sagt dem Gegner von `side` Bescheid, wenn er jetzt dran ist oder das Duell zu Ende ging. */
export async function pushProgress(env: Env, before: DuelRow, after: DuelRow, side: Side): Promise<void> {
  const receiver = playerOn(after, other(side));
  if (!receiver || after.kind === "test") return;
  const name = await nameOf(env, after, side);
  if (before.state === "laeuft" && after.state === "beendet") {
    const result = after.winner === "remis" ? "draw" : after.winner === side ? "lost" : "won";
    await push(env, receiver, (text) => text[result](name), after.id, "zug");
  } else if (after.state === "laeuft" && before.turn === side && after.turn !== side) {
    await push(env, receiver, (text) => text.yourTurn(name), after.id, "zug");
  }
}

/** Den Text nennen wir nicht, damit er nicht auf dem Sperrbildschirm steht. */
export async function pushMessage(env: Env, duel: DuelRow, side: Side): Promise<void> {
  const receiver = playerOn(duel, other(side));
  if (!receiver || duel.kind === "test") return;
  const name = await nameOf(env, duel, side);
  await push(env, receiver, (text) => text.message(name), duel.id, "chat");
}

/** Jemand hat die Einladung angenommen oder sich zur offenen Suche gesellt. */
export async function pushJoined(env: Env, duel: DuelRow): Promise<void> {
  const name = await nameOf(env, duel, "b");
  if (duel.player_a) await push(env, duel.player_a, (text) => text.joined(name), duel.id, "zug");
}

/** Sagt dem Sieger Bescheid, dass die Frist des Gegners abgelaufen ist. */
export async function pushExpired(env: Env, duels: DuelRow[]): Promise<void> {
  // Cloudflare begrenzt die Aufrufe je Durchlauf. Ohne Mitteilung steht das Ergebnis trotzdem in der App.
  for (const duel of duels.filter((ended) => ended.state === "beendet" && ended.kind !== "test").slice(0, 5)) {
    const side: Side = duel.winner === "a" ? "a" : "b";
    const receiver = playerOn(duel, side);
    const name = await nameOf(env, duel, other(side));
    if (receiver) await push(env, receiver, (text) => text.expired(name), duel.id, "zug");
  }
}

/** Erinnert einmal je Zug, zwölf Stunden vor Ablauf der Frist. */
export async function remindPlayers(env: Env, now: number): Promise<void> {
  if (!isAppleConfigured(env)) return;
  // Alles in einer Abfrage, denn Abfragen und Aufrufe sind je Durchlauf begrenzt. Der Rest folgt eine Stunde später.
  const { results } = await env.DB
    .prepare(
      `SELECT d.id, v.token, p.nickname, s.language FROM duel d
       JOIN device v ON v.user_id = CASE d.turn WHEN 'a' THEN d.player_a ELSE d.player_b END
       LEFT JOIN settings s ON s.user_id = v.user_id
       LEFT JOIN profile p ON p.user_id = CASE d.turn WHEN 'a' THEN d.player_b ELSE d.player_a END
       WHERE d.state = 'laeuft' AND d.kind != 'test' AND d.deadline BETWEEN ?1 AND ?2 AND (d.reminded IS NULL OR d.reminded != d.deadline)
       ORDER BY d.deadline LIMIT 30`,
    )
    .bind(now, now + 12 * 60 * 60 * 1000)
    .all<{ id: string; token: string; nickname: string | null; language: string | null }>();
  if (results.length === 0) return;
  await env.DB
    .prepare("UPDATE duel SET reminded = deadline WHERE id IN (SELECT value FROM json_each(?))")
    .bind(JSON.stringify(results.map((row) => row.id)))
    .run();
  await Promise.all(
    results.map((row) => deliver(env, row.token, texts[appLanguage(row.language ?? undefined)].push.reminder(row.nickname), row.id, "zug")),
  );
}
