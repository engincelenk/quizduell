import { importPKCS8, SignJWT } from "jose";
import { isAppleConfigured } from "./apple.ts";
import { other, playerOn, type DuelRow, type Side } from "./duel.ts";
import type { Env } from "./env.ts";
import { loadProfile } from "./profile.ts";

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

/** Schickt eine Mitteilung an alle Geräte. Eine neuere mit demselben `topic` ersetzt die alte. */
async function push(env: Env, userId: string, text: string, duelId: string, topic: string): Promise<void> {
  if (!isAppleConfigured(env)) return;
  const { results } = await env.DB.prepare("SELECT token FROM device WHERE user_id = ?").bind(userId).all<{ token: string }>();
  for (const { token } of results) {
    const response = await fetch(`https://api.push.apple.com/3/device/${token}`, {
      method: "POST",
      headers: {
        authorization: `bearer ${await accessKey(env)}`,
        "apns-topic": env.APPLE_BUNDLE_ID,
        "apns-push-type": "alert",
        "apns-collapse-id": `${topic}-${duelId}`,
        "apns-expiration": String(Math.floor(Date.now() / 1000) + 24 * 60 * 60),
      },
      body: JSON.stringify({ aps: { alert: { title: "Quizkrake", body: text }, sound: "default", "thread-id": duelId }, duelId }),
    });
    if (response.ok) continue;
    const { reason } = await response.json<{ reason?: string }>().catch(() => ({ reason: undefined }));
    if (response.status === 410 || reason === "BadDeviceToken") {
      await env.DB.prepare("DELETE FROM device WHERE token = ?").bind(token).run();
    } else {
      console.error(`Mitteilung: ${response.status} ${reason}`);
    }
  }
}

const nameOf = async (env: Env, duel: DuelRow, side: Side) => {
  const id = playerOn(duel, side);
  return (id && (await loadProfile(env.DB, id))?.nickname) ?? "Dein Gegner";
};

/** Sagt dem Gegner von `side` Bescheid, wenn er jetzt dran ist oder das Duell zu Ende ging. */
export async function pushProgress(env: Env, before: DuelRow, after: DuelRow, side: Side): Promise<void> {
  const receiver = playerOn(after, other(side));
  if (!receiver || after.kind === "test") return;
  const name = await nameOf(env, after, side);
  if (before.state === "laeuft" && after.state === "beendet") {
    const result = after.winner === "remis" ? "Unentschieden" : after.winner === side ? `${name} hat gewonnen` : "Du hast gewonnen";
    await push(env, receiver, `${result}! Schau dir das Ergebnis an.`, after.id, "zug");
  } else if (after.state === "laeuft" && before.turn === side && after.turn !== side) {
    await push(env, receiver, `Du bist dran gegen ${name}.`, after.id, "zug");
  }
}

/** Den Text nennen wir nicht, damit er nicht auf dem Sperrbildschirm steht. */
export async function pushMessage(env: Env, duel: DuelRow, side: Side): Promise<void> {
  const receiver = playerOn(duel, other(side));
  if (receiver && duel.kind !== "test") await push(env, receiver, `${await nameOf(env, duel, side)} hat dir geschrieben.`, duel.id, "chat");
}

/** Erinnert einmal je Zug, zwölf Stunden vor Ablauf der Frist. */
export async function remindPlayers(env: Env, now: number): Promise<void> {
  const { results } = await env.DB
    .prepare(
      `UPDATE duel SET reminded = deadline
       WHERE id IN (SELECT id FROM duel WHERE state = 'laeuft' AND kind != 'test' AND deadline BETWEEN ?1 AND ?2
         AND (reminded IS NULL OR reminded != deadline) LIMIT 200)
       RETURNING *`,
    )
    .bind(now, now + 12 * 60 * 60 * 1000)
    .all<DuelRow>();
  for (const duel of results) {
    const receiver = playerOn(duel, duel.turn);
    if (receiver) await push(env, receiver, `Deine Zeit gegen ${await nameOf(env, duel, other(duel.turn))} läuft bald ab.`, duel.id, "zug");
  }
}
