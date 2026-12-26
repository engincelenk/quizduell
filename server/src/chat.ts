import type { Env } from "./env.ts";
import { areBlocked, other, playerOn, testOpponent, type DuelRow, type Side } from "./duel.ts";
import { ApiError } from "./errors.ts";
import { hasContactData, isOffensive } from "./filter.ts";
import type { Language } from "./language.ts";
import { sendModerationMail } from "./moderation.ts";
import { loadProfile } from "./profile.ts";
import { loadTexts } from "./questions.ts";
import { loadSwitches } from "./switches.ts";
import { texts } from "./texts.ts";

export const quickMessages = ["viel-glueck", "gut-gespielt", "knapp", "schwere-frage", "wusstest-du", "revanche"] as const;
export const reportReasons = ["beleidigung", "belaestigung", "sexuell", "gewalt", "werbung", "frage-falsch", "sonstiges"] as const;

const keepFor = 30 * 24 * 60 * 60 * 1000;
const perMinute = 15;

interface MessageRow { id: number; sender: string; quick: number; body: string; question_id: string | null; created_at: number }

async function chatSettings(db: D1Database, userId: string) {
  const row = await db
    .prepare("SELECT chat_enabled, quick_chat_only FROM settings WHERE user_id = ?")
    .bind(userId)
    .first<{ chat_enabled: number; quick_chat_only: number }>();
  return { enabled: row?.chat_enabled !== 0, quickOnly: row?.quick_chat_only === 1 };
}

/** Was in diesem Duell geschrieben werden darf. Freier Text mit Zufallsgegnern braucht zwei Zustimmungen und ab 16. */
export async function chatState(db: D1Database, duel: DuelRow, side: Side) {
  const me = playerOn(duel, side)!;
  const opponent = playerOn(duel, other(side));
  const closed = { quick: false, free: false, canAllow: false, iAllowed: false, blocked: false, enabled: true };
  if (!opponent) return closed;
  const [mine, theirs, blocked, banned, myProfile, theirProfile, { off }] = await Promise.all([
    chatSettings(db, me),
    chatSettings(db, opponent),
    areBlocked(db, me, opponent),
    db.prepare("SELECT 1 FROM ban WHERE user_id = ?").bind(me).first(),
    loadProfile(db, me),
    loadProfile(db, opponent),
    loadSwitches(db),
  ]);
  const isOpen = duel.state === "laeuft" || (duel.ended_at ?? 0) > Date.now() - keepFor;
  const quick = isOpen && !off.has("chat") && mine.enabled && theirs.enabled && !blocked && !banned;
  const mayWrite = quick && !mine.quickOnly && !theirs.quickOnly;
  const oldEnough = myProfile?.ageGroup === "16+" && theirProfile?.ageGroup === "16+";
  const iAllowed = (side === "a" ? duel.chat_a : duel.chat_b) === 1;
  const theyAllowed = (side === "a" ? duel.chat_b : duel.chat_a) === 1;
  const isFriend = duel.kind === "freund";
  return {
    quick,
    free: mayWrite && (isFriend || (oldEnough && !off.has("freitext-zufall") && iAllowed && theyAllowed)),
    canAllow: mayWrite && !isFriend && oldEnough && !off.has("freitext-zufall"),
    iAllowed,
    blocked,
    enabled: mine.enabled,
  };
}

export async function allowChat(db: D1Database, duel: DuelRow, side: Side, allow: boolean): Promise<void> {
  if (allow && !(await chatState(db, duel, side)).canAllow) throw new ApiError(403, "chat-gesperrt");
  await db.prepare(`UPDATE duel SET chat_${side} = ? WHERE id = ?`).bind(Number(allow), duel.id).run();
}

export async function listMessages(db: D1Database, duel: DuelRow, side: Side, after: number, language: Language) {
  const me = playerOn(duel, side)!;
  const { results } = await db
    .prepare("SELECT * FROM (SELECT * FROM message WHERE duel_id = ? AND id > ? ORDER BY id DESC LIMIT 200) ORDER BY id")
    .bind(duel.id, after)
    .all<MessageRow>();
  const last = results.at(-1)?.id;
  if (last) await db.prepare(`UPDATE duel SET read_${side} = max(read_${side}, ?) WHERE id = ?`).bind(last, duel.id).run();
  const played = await loadTexts(results.flatMap((row) => row.question_id ?? []), language);
  return results.map((row) => ({
    id: row.id,
    mine: row.sender === me,
    quick: row.quick === 1,
    text: row.sender === testOpponent ? texts[language].testMessage : row.body,
    question: row.question_id && played.has(row.question_id) ? played.localized(row.question_id).text : null,
    sentAt: row.created_at,
  }));
}

export async function sendMessage(
  db: D1Database, duel: DuelRow, side: Side, message: { text?: string; quick?: string; questionId?: string }, language: Language,
): Promise<void> {
  const state = await chatState(db, duel, side);
  const me = playerOn(duel, side)!;
  if (message.quick ? !state.quick : !state.free) throw new ApiError(403, "chat-gesperrt");
  const body = message.quick ?? message.text!.trim();
  if (!message.quick) {
    if (isOffensive(body)) throw new ApiError(422, "beleidigend");
    if (hasContactData(body)) throw new ApiError(422, "kontaktdaten");
  }
  if (message.questionId) {
    // Nur über Fragen sprechen, die beide schon gespielt haben. Sonst verrät der Chat die Lösung.
    const played = await db
      .prepare(
        `SELECT count(DISTINCT a.side) n FROM duel_answer a JOIN duel_round r ON r.duel_id = a.duel_id AND r.no = a.round
         WHERE a.duel_id = ?1 AND a.answered_at IS NOT NULL AND json_extract(r.questions, '$[' || a.position || ']') = ?2`,
      )
      .bind(duel.id, message.questionId)
      .first<number>("n");
    if (played !== 2) throw new ApiError(409, "frage-offen");
  }
  const now = Date.now();
  const recent = await db
    .prepare("SELECT count(*) n FROM message WHERE sender = ? AND created_at > ?")
    .bind(me, now - 60_000)
    .first<number>("n");
  if ((recent ?? 0) >= perMinute) throw new ApiError(429, "zu-schnell");
  const insert = (sender: string, quick: boolean, text: string) =>
    db
      .prepare("INSERT INTO message (duel_id, sender, quick, body, question_id, created_at) VALUES (?, ?, ?, ?, ?, ?)")
      .bind(duel.id, sender, Number(quick), text, sender === me ? (message.questionId ?? null) : null, now);
  const writes = [insert(me, message.quick !== undefined, body)];
  if (playerOn(duel, other(side)) === testOpponent) {
    writes.push(insert(testOpponent, false, texts[language].testMessage));
  }
  await db.batch(writes);
}

export async function block(db: D1Database, duel: DuelRow, side: Side): Promise<void> {
  const opponent = playerOn(duel, other(side));
  if (!opponent) throw new ApiError(409, "gegner-weg");
  await db
    .prepare("INSERT OR IGNORE INTO block (user_id, blocked, created_at) VALUES (?, ?, ?)")
    .bind(playerOn(duel, side), opponent, Date.now())
    .run();
}

export async function unblockAll(db: D1Database, userId: string): Promise<void> {
  await db.prepare("DELETE FROM block WHERE user_id = ?").bind(userId).run();
}

export async function report(
  env: Env, origin: string, duel: DuelRow, side: Side,
  input: { messageId?: number; questionId?: string; reason: string; note?: string },
): Promise<{ mail: Promise<void> }> {
  const db = env.DB;
  const opponent = playerOn(duel, other(side));
  const me = playerOn(duel, side)!;
  const isAboutQuestion = input.questionId !== undefined;
  let excerpt: string;
  if (isAboutQuestion) {
    const questions = await loadTexts([input.questionId!], "de");
    if (!questions.has(input.questionId!)) throw new ApiError(404, "nicht-gefunden");
    excerpt = questions.original(input.questionId!).text;
  } else if (input.messageId !== undefined) {
    const row = await db
      .prepare("SELECT body FROM message WHERE id = ? AND duel_id = ? AND sender = ?")
      .bind(input.messageId, duel.id, opponent)
      .first<string>("body");
    if (row === null) throw new ApiError(404, "nicht-gefunden");
    excerpt = row;
  } else {
    excerpt = `Spielername: ${(opponent && (await loadProfile(db, opponent))?.nickname) ?? "unbekannt"}`;
  }
  const today = await db
    .prepare("SELECT count(*) n FROM report WHERE reporter = ? AND created_at > ?")
    .bind(me, Date.now() - 24 * 60 * 60 * 1000)
    .first<number>("n");
  if ((today ?? 0) >= 30) throw new ApiError(429, "zu-schnell");
  const id = crypto.randomUUID();
  await db
    .prepare("INSERT INTO report (id, reporter, reported, message_id, question_id, excerpt, reason, note, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)")
    .bind(id, me, isAboutQuestion ? null : opponent, input.messageId ?? null, input.questionId ?? null, excerpt, input.reason, input.note || null, Date.now())
    .run();
  return { mail: sendModerationMail(env, origin, id, input.reason, excerpt, input.note) };
}

/**
 * Eine Frage melden, ohne Konto. Je Frage gibt es höchstens eine offene Meldung, weitere hängen sich an.
 * Die Nummer der Meldung merkt sich die App und fragt damit später nach dem Ergebnis.
 */
export async function reportQuestion(
  env: Env, origin: string, questionId: string, language: Language,
): Promise<{ id: string; mail: Promise<void> | null }> {
  const { DB: db } = env;
  const open = await db
    .prepare("SELECT id FROM report WHERE question_id = ? AND reporter IS NULL AND state = 'offen'").bind(questionId).first<string>("id");
  if (open) return { id: open, mail: null };
  const question = await loadTexts([questionId], language);
  if (!question.has(questionId)) throw new ApiError(404, "nicht-gefunden");
  const { text, correctAnswer } = question.localized(questionId);
  const now = Date.now();
  const recent = await db
    .prepare("SELECT 1 FROM report WHERE reporter IS NULL AND question_id IS NOT NULL AND created_at > ?").bind(now - 24 * 60 * 60 * 1000).first();
  const id = crypto.randomUUID();
  const excerpt = `${text} (Lösung: ${correctAnswer}, Frage ${questionId}, Sprache ${language})`;
  await db
    .prepare("INSERT INTO report (id, question_id, excerpt, reason, created_at) VALUES (?, ?, ?, 'frage-falsch', ?)")
    .bind(id, questionId, excerpt, now)
    .run();
  // Höchstens eine Mail am Tag. Die übrigen Fragen stehen in der Verwaltung.
  return { id, mail: recent ? null : sendModerationMail(env, origin, id, "frage-falsch", excerpt) };
}

export async function questionReports(db: D1Database, ids: string[]): Promise<{ id: string; state: string }[]> {
  const { results } = await db
    .prepare("SELECT id, state FROM report WHERE reporter IS NULL AND question_id IS NOT NULL AND id IN (SELECT value FROM json_each(?))")
    .bind(JSON.stringify(ids))
    .all<{ id: string; state: string }>();
  return results;
}

export async function deleteOldData(db: D1Database, now: number): Promise<void> {
  const day = 24 * 60 * 60 * 1000;
  const old = now - keepFor;
  await db.batch([
    db.prepare("DELETE FROM message WHERE duel_id IN (SELECT id FROM duel WHERE ended_at < ?)").bind(old),
    db.prepare("DELETE FROM duel WHERE state = 'abgebrochen' AND ended_at < ?").bind(old),
    db.prepare("DELETE FROM duel WHERE player_a IS NULL AND player_b IS NULL"),
    db.prepare("DELETE FROM report WHERE created_at < ?").bind(now - 6 * keepFor),
    db.prepare("DELETE FROM verification WHERE expiresAt < ?").bind(new Date(now - day).toISOString()),
    db.prepare("DELETE FROM session WHERE expiresAt < ?").bind(new Date(now).toISOString()),
    db.prepare("DELETE FROM rateLimit WHERE lastRequest < ?").bind(now - day),
    db.prepare("DELETE FROM mail_log WHERE sent_at < ?").bind(now - day),
    db.prepare("DELETE FROM ban_key WHERE expires_at < ?").bind(now),
  ]);
}
