import type { Env } from "./env.ts";
import { ApiError } from "./errors.ts";
import { languages, type Language } from "./language.ts";
import { loadProfile, profileOf, type Profile, type ProfileRow } from "./profile.ts";
import {
  categoriesOf, homeCategories, loadTexts, originalAnswer, pickQuestions, shuffled, type Category, type Land, type Texts,
} from "./questions.ts";
import { loadSwitches } from "./switches.ts";
import { texts } from "./texts.ts";

export type Side = "a" | "b";
export type Kind = "zufall" | "freund" | "test";

export const roundCount = 5;
/** Testphase: so viele Duelle, so lange. Was zuerst endet, zählt. */
export const freeDuels = 5;
export const trialTime = 3 * 24 * 60 * 60 * 1000;
export const openLimit = 10;
export const answerSeconds = 20;
/** Zuschlag für langsames Netz. */
const graceSeconds = 4;
export const turnTime = 48 * 60 * 60 * 1000;
export const testOpponent = "testgegner";

export interface DuelRow {
  id: string;
  kind: Kind;
  state: "sucht" | "laeuft" | "beendet" | "abgebrochen";
  code: string | null;
  player_a: string | null;
  player_b: string | null;
  turn: Side;
  winner: Side | "remis" | null;
  end_reason: "gespielt" | "frist" | "aufgabe" | "konto" | null;
  chat_a: number;
  chat_b: number;
  read_a: number;
  read_b: number;
  deadline: number;
  created_at: number;
  ended_at: number | null;
  ink_a: string | null;
  ink_b: string | null;
  rematch_of: string | null;
  /** Fragen nur zu diesem Land. Ohne Land sind es allgemeine. */
  land: Land | null;
}

interface RoundRow { duel_id: string; no: number; category: Category; home: number; questions: string }
interface AnswerRow {
  duel_id: string;
  round: number; position: number; side: Side; shown_at: number; answered_at: number | null; answer: string | null; correct: number;
}

export const other = (side: Side): Side => (side === "a" ? "b" : "a");
/** A eröffnet und wählt Runde 1, 3 und 5, B die Runden 2 und 4. */
const chooser = (no: number): Side => (no % 2 === 1 ? "a" : "b");
export const playerOn = (duel: DuelRow, side: Side) => (side === "a" ? duel.player_a : duel.player_b);

export function sideOf(duel: DuelRow, userId: string): Side {
  if (duel.player_a === userId) return "a";
  if (duel.player_b === userId) return "b";
  throw new ApiError(404, "nicht-gefunden");
}

export async function findDuel(db: D1Database, id: string, userId: string): Promise<{ duel: DuelRow; side: Side }> {
  const duel = await db.prepare("SELECT * FROM duel WHERE id = ?").bind(id).first<DuelRow>();
  if (!duel) throw new ApiError(404, "nicht-gefunden");
  return { duel, side: sideOf(duel, userId) };
}

/** Eine Revanche, in der der Herausgeforderte noch keine Frage gesehen hat. Sie zählt für ihn nicht. */
const isUnaccepted = "rematch_of IS NOT NULL AND NOT EXISTS (SELECT 1 FROM duel_answer x WHERE x.duel_id = duel.id AND x.side = 'b')";

/**
 * Beendet alles, dessen Frist abgelaufen ist, und liefert die beendeten laufenden Duelle.
 * Mit `userId` nur die Duelle dieses Spielers.
 */
export async function expireDuels(db: D1Database, now: number, userId?: string): Promise<DuelRow[]> {
  const mine = userId ? "AND (player_a = ?2 OR player_b = ?2)" : "AND ?2 IS NULL";
  const [, ended] = await db.batch<DuelRow>([
    db.prepare(`UPDATE duel SET state = 'abgebrochen', ended_at = ?1 WHERE state = 'sucht' AND deadline < ?1 ${mine}`).bind(now, userId ?? null),
    db
      .prepare(
        `UPDATE duel SET end_reason = 'frist', ended_at = ?1,
           state = CASE WHEN ${isUnaccepted} THEN 'abgebrochen' ELSE 'beendet' END,
           winner = CASE WHEN ${isUnaccepted} THEN NULL WHEN turn = 'a' THEN 'b' ELSE 'a' END
         WHERE state = 'laeuft' AND deadline < ?1 ${mine} RETURNING *`,
      )
      .bind(now, userId ?? null),
  ]);
  return ended!.results;
}

/** Vor dem Löschen eines Kontos: Der Gegner gewinnt laufende Duelle, offene Suchen enden. */
export async function leaveAllDuels(db: D1Database, userId: string): Promise<void> {
  const now = Date.now();
  await db.batch([
    db.prepare("UPDATE duel SET state = 'abgebrochen', ended_at = ?1 WHERE state = 'sucht' AND player_a = ?2").bind(now, userId),
    db
      .prepare(
        `UPDATE duel SET state = 'beendet', end_reason = 'konto', ended_at = ?1, winner = CASE player_a WHEN ?2 THEN 'b' ELSE 'a' END
         WHERE state = 'laeuft' AND (player_a = ?2 OR player_b = ?2)`,
      )
      .bind(now, userId),
  ]);
}

// MARK: Beginnen

/**
 * Duelle, die für einen Spieler zählen: alle selbst begonnenen oder angenommenen. Eine Revanche des Gegners erst,
 * wenn er darin gespielt hat. So kann niemand die Gratis-Duelle eines anderen verbrauchen.
 */
const isMine = `(player_a = ?1 OR (player_b = ?1 AND NOT (${isUnaccepted})))`;
const used = `(SELECT count(*) FROM duel WHERE ${isMine} AND state != 'abgebrochen' AND kind != 'test')`;
const open = `(SELECT count(*) FROM duel WHERE ${isMine} AND state IN ('sucht', 'laeuft'))`;
const hasPaid = "EXISTS (SELECT 1 FROM purchase WHERE user_id = ?1 AND revoked_at IS NULL)";
const trialStart = "(SELECT min(started_at) FROM trial WHERE user_id = ?1)";
/** Ohne begonnene Testphase ist der Vergleich NULL, also nicht wahr. */
const inTrial = `coalesce(${trialStart} + ${trialTime} > unixepoch() * 1000, 0)`;
/** Steht in jeder schreibenden Anweisung, damit gleichzeitige Anfragen die Grenzen nicht unterlaufen. ?1 ist der Spieler. */
const hasRoom = `${open} < ${openLimit} AND ((${used} < ${freeDuels} AND ${inTrial}) OR ${hasPaid})`;

export const duelsUsed = async (db: D1Database, userId: string): Promise<number> =>
  (await db.prepare(`SELECT ${used} n`).bind(userId).first<number>("n")) ?? 0;

export async function trialEnd(db: D1Database, userId: string): Promise<number | null> {
  const start = await db.prepare(`SELECT ${trialStart} start`).bind(userId).first<number>("start");
  return start === null ? null : start + trialTime;
}

async function assertRoom(db: D1Database, userId: string, kind: Kind): Promise<void> {
  const row = await db
    .prepare(`SELECT ${open} open, ${used} used, ${hasPaid} paid, ${trialStart} start, ${inTrial} trial`)
    .bind(userId)
    .first<{ open: number; used: number; paid: number; start: number | null; trial: number }>();
  if (row!.open >= openLimit) throw new ApiError(409, "zu-viele-duelle");
  if (kind === "test" || row!.paid) return;
  if (row!.start === null) throw new ApiError(402, "testphase-noetig");
  if (!row!.trial || row!.used >= freeDuels) throw new ApiError(402, "kauf-noetig");
}

async function assertMayStart(env: Env, userId: string, kind: Kind): Promise<Profile> {
  const profile = await loadProfile(env.DB, userId);
  if (!profile) throw new ApiError(409, "profil-fehlt");
  if ((await loadSwitches(env.DB)).off.has("duelle")) throw new ApiError(503, "pause");
  const banned = await env.DB.prepare("SELECT 1 FROM ban WHERE user_id = ? AND scope = 'alles'").bind(userId).first();
  if (banned) throw new ApiError(403, "gesperrt");
  await assertRoom(env.DB, userId, kind);
  return profile;
}

const isBlocked = "SELECT 1 FROM block WHERE (user_id = ?1 AND blocked = ?2) OR (user_id = ?2 AND blocked = ?1)";
export const areBlocked = async (db: D1Database, one: string, two: string) =>
  (await db.prepare(isBlocked).bind(one, two).first()) !== null;

async function insertDuel(db: D1Database, duel: Pick<DuelRow, "kind" | "state"> & Partial<DuelRow> & { player_a: string }): Promise<string> {
  const id = crypto.randomUUID();
  const now = Date.now();
  const { meta } = await db
    .prepare(
      `INSERT INTO duel (player_a, id, kind, state, code, player_b, chat_b, rematch_of, deadline, created_at, land)
       SELECT ?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11
       WHERE ${duel.kind === "test" ? `${open} < ${openLimit}` : hasRoom}
         AND NOT EXISTS (SELECT 1 FROM duel WHERE rematch_of = ?8 AND state = 'laeuft')`,
    )
    .bind(
      duel.player_a, id, duel.kind, duel.state, duel.code ?? null, duel.player_b ?? null, duel.chat_b ?? 0,
      duel.rematch_of ?? null, now + turnTime, now, duel.land ?? null,
    )
    .run();
  if (meta.changes === 1) return id;
  await assertRoom(db, duel.player_a, duel.kind);
  throw new ApiError(409, "nicht-dran");
}

/** Sechs Zeichen ohne leicht verwechselbare. */
function inviteCode(): string {
  const alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
  return [...crypto.getRandomValues(new Uint8Array(6))].map((byte) => alphabet[byte % alphabet.length]).join("");
}

export async function startRandom(env: Env, userId: string, land: Land | null): Promise<string> {
  const me = await assertMayStart(env, userId, "zufall");
  const now = Date.now();
  const mine = await env.DB
    .prepare("SELECT language, any_language FROM settings WHERE user_id = ?")
    .bind(userId)
    .first<{ language: string; any_language: number }>();
  // Wünsche müssen für beide passen. Gezielt suchen lassen sich nur Spieler, die ihr Geschlecht zeigen,
  // sonst würde der Treffer es verraten. Unter 16 geht es nur mit Gegnern ohne Geschlechterwunsch.
  const candidate = await env.DB
    .prepare(
      `SELECT d.id FROM duel d JOIN profile p ON p.user_id = d.player_a LEFT JOIN settings s ON s.user_id = d.player_a
       WHERE d.kind = 'zufall' AND d.state = 'sucht' AND d.turn = 'b' AND d.deadline > ?1 AND d.player_a != ?2 AND d.land IS ?9
         AND (p.opponent_gender = 'egal' OR (p.opponent_gender = ?3 AND ?5 = '16+' AND ?6 = 1))
         AND (?4 = 'egal' OR (p.gender = ?4 AND p.age_group = '16+' AND p.share_gender = 1))
         AND (coalesce(s.language, 'de') = ?7 OR (s.any_language = 1 AND ?8 = 1))
         AND NOT EXISTS (SELECT 1 FROM block WHERE (user_id = ?2 AND blocked = d.player_a) OR (user_id = d.player_a AND blocked = ?2))
         AND NOT EXISTS (SELECT 1 FROM ban WHERE user_id = d.player_a AND scope = 'alles')
       ORDER BY coalesce(s.language, 'de') != ?7, d.created_at LIMIT 5`,
    )
    .bind(now, userId, me.gender, me.opponentGender, me.ageGroup, Number(me.shareGender), mine?.language ?? "de", mine?.any_language ?? 0, land)
    .all<{ id: string }>();
  for (const { id } of candidate.results) if (await join(env.DB, id, userId)) return id;
  return insertDuel(env.DB, { kind: "zufall", state: "sucht", player_a: userId, land });
}

async function join(db: D1Database, id: string, userId: string): Promise<boolean> {
  const { meta } = await db
    .prepare(
      `UPDATE duel SET player_b = ?1, state = 'laeuft', code = NULL, deadline = ?2
       WHERE id = ?3 AND state = 'sucht' AND player_b IS NULL AND ${hasRoom}`,
    )
    .bind(userId, Date.now() + turnTime, id)
    .run();
  return meta.changes === 1;
}

export async function startWithFriend(env: Env, userId: string, land: Land | null): Promise<string> {
  await assertMayStart(env, userId, "freund");
  return insertDuel(env.DB, { kind: "freund", state: "sucht", player_a: userId, code: inviteCode(), land });
}

export async function joinFriend(env: Env, userId: string, code: string): Promise<string> {
  await assertMayStart(env, userId, "freund");
  const duel = await env.DB
    .prepare("SELECT * FROM duel WHERE code = ? AND state = 'sucht' AND deadline > ?")
    .bind(code.trim().toUpperCase(), Date.now())
    .first<DuelRow>();
  if (!duel?.player_a || (await areBlocked(env.DB, duel.player_a, userId))) throw new ApiError(404, "code-falsch");
  if (duel.player_a === userId) throw new ApiError(409, "eigener-code");
  if (!(await join(env.DB, duel.id, userId))) {
    await assertRoom(env.DB, userId, "freund");
    throw new ApiError(404, "code-falsch");
  }
  return duel.id;
}

/** Je Duell läuft nur eine Revanche. Wer als Zweiter auf den Knopf tippt, landet in derselben. */
export async function rematch(env: Env, userId: string, duelId: string): Promise<string> {
  const { duel, side } = await findDuel(env.DB, duelId, userId);
  if (duel.kind === "test") return startTest(env, userId, duel.land);
  const running = () =>
    env.DB.prepare("SELECT id FROM duel WHERE rematch_of = ? AND state = 'laeuft'").bind(duelId).first<string>("id");
  const existing = await running();
  if (existing) return existing;
  await assertMayStart(env, userId, duel.kind);
  const opponent = playerOn(duel, other(side));
  if (duel.state !== "beendet" || !opponent || (await areBlocked(env.DB, userId, opponent))) throw new ApiError(409, "gegner-weg");
  // Den freien Chat erlaubt jeder in jedem Duell neu.
  try {
    return await insertDuel(env.DB, { kind: duel.kind, state: "laeuft", player_a: userId, player_b: opponent, rematch_of: duelId, land: duel.land });
  } catch (error) {
    const theirs = await running();
    if (theirs) return theirs;
    throw error;
  }
}

/** Duell gegen einen offen als Computer benannten Testgegner, für Tests und die App-Store-Prüfung. */
export async function startTest(env: Env, userId: string, land: Land | null): Promise<string> {
  await assertMayStart(env, userId, "test");
  const now = Date.now();
  await env.DB.batch([
    env.DB
      .prepare(`INSERT OR IGNORE INTO "user" (id, name, email, emailVerified, createdAt, updatedAt) VALUES (?1, '', ?2, 0, ?3, ?3)`)
      .bind(testOpponent, "testgegner@quizkrake.invalid", new Date(now).toISOString()),
    env.DB
      .prepare(
        `INSERT OR IGNORE INTO profile
           (user_id, nickname, age_group, gender, job, interests, opponent_gender, share_gender, share_job, updated_at) VALUES (?, 'Testgegner Computer', '16+', 'keine-angabe', 'gastronomie', '["kochen"]', 'egal', 0, 1, ?)`,
      )
      .bind(testOpponent, now),
  ]);
  return insertDuel(env.DB, { kind: "test", state: "laeuft", player_a: userId, player_b: testOpponent, chat_b: 1, land });
}

// MARK: Spielen

async function loadBoards(db: D1Database, duelIds: string[]): Promise<Map<string, Board>> {
  const ids = JSON.stringify(duelIds);
  const [rounds, answers] = await db.batch<RoundRow | AnswerRow>([
    db.prepare("SELECT * FROM duel_round WHERE duel_id IN (SELECT value FROM json_each(?)) ORDER BY no").bind(ids),
    db.prepare("SELECT * FROM duel_answer WHERE duel_id IN (SELECT value FROM json_each(?)) ORDER BY round, position").bind(ids),
  ]);
  return new Map(duelIds.map((id) => [
    id,
    new Board(
      (rounds!.results as RoundRow[]).filter((row) => row.duel_id === id).map((row) => ({ ...row, questions: JSON.parse(row.questions) as string[] })),
      (answers!.results as AnswerRow[]).filter((row) => row.duel_id === id),
    ),
  ]));
}

const loadBoard = async (db: D1Database, duelId: string) => (await loadBoards(db, [duelId])).get(duelId)!;

class Board {
  readonly rounds: (Omit<RoundRow, "questions"> & { questions: string[] })[];
  readonly answers: AnswerRow[];

  constructor(rounds: Board["rounds"], answers: AnswerRow[]) {
    this.rounds = rounds;
    this.answers = answers;
  }

  answered = (side: Side, no: number) => this.answers.filter((a) => a.side === side && a.round === no && a.answered_at !== null);
  isDone = (side: Side, no: number) => this.answered(side, no).length === 3;
  score = (side: Side, rounds = this.rounds.map((r) => r.no)) =>
    rounds.reduce((sum, no) => sum + this.answered(side, no).reduce((n, a) => n + a.correct, 0), 0);

  step(duel: DuelRow, side: Side): { step: "kategorie" | "frage" | "warten" | "ende"; round: number } {
    const last = Math.max(this.rounds.length, 1);
    if (duel.state !== "sucht" && duel.state !== "laeuft") return { step: "ende", round: last };
    if (duel.turn !== side) return { step: "warten", round: last };
    const open = this.rounds.find((round) => !this.isDone(side, round.no));
    return open ? { step: "frage", round: open.no } : { step: "kategorie", round: this.rounds.length + 1 };
  }

  /** Drei noch nicht gespielte Kategorien, für dieselbe Runde immer dieselben. Lieblingsgebiete kommen zuerst. */
  options(duel: DuelRow, favorites: Category[]): Category[] {
    const used = new Set(this.rounds.map((round) => round.category));
    const seed = [...`${duel.id}${this.rounds.length}`].reduce((hash, char) => (Math.imul(hash, 31) + char.charCodeAt(0)) >>> 0, 7);
    const free = categoriesOf(duel.land).filter((category) => !used.has(category));
    const mixed: Category[] = [];
    for (let n = seed; free.length > 0; n = Math.floor(n / 7) + 11) mixed.push(...free.splice(n % free.length, 1));
    const isFavorite = (category: Category) => favorites.includes(category);
    return [...mixed.filter(isFavorite), ...mixed.filter((category) => !isFavorite(category))].slice(0, 3);
  }
}

async function loadFavorites(db: D1Database, userId: string | null): Promise<Category[]> {
  const text = await db.prepare("SELECT favorites FROM settings WHERE user_id = ?").bind(userId).first<string>("favorites");
  return text ? (JSON.parse(text) as Category[]) : [];
}

/** In welchen Sprachen die Fragen verständlich sein müssen. Kennen wir den Gegner noch nicht, dann in allen möglichen. */
async function spokenIn(db: D1Database, duel: DuelRow): Promise<readonly Language[]> {
  const { results } = await db
    .prepare(
      `SELECT coalesce(s.language, 'de') language, coalesce(s.any_language, 0) any_language
       FROM "user" u LEFT JOIN settings s ON s.user_id = u.id WHERE u.id IN (?1, ?2) AND u.id != ?3`,
    )
    .bind(duel.player_a, duel.player_b ?? "", testOpponent)
    .all<{ language: Language; any_language: number }>();
  if (!duel.player_b && (duel.kind === "freund" || results[0]?.any_language === 1)) return languages;
  return results.map((row) => row.language);
}

async function addRound(db: D1Database, duel: DuelRow, no: number, category: Category, home: boolean): Promise<void> {
  const { results } = await db
    .prepare(
      `SELECT r.questions FROM duel_round r JOIN duel d ON d.id = r.duel_id
       WHERE d.player_a IN (?1, ?2) OR d.player_b IN (?1, ?2) ORDER BY d.created_at DESC LIMIT 1000`,
    )
    .bind(duel.player_a, duel.player_b ?? duel.player_a)
    .all<{ questions: string }>();
  const seen = results.flatMap((row) => JSON.parse(row.questions) as string[]);
  const questions = await pickQuestions(duel.land, category, seen, await spokenIn(db, duel));
  await db
    .prepare("INSERT OR IGNORE INTO duel_round (duel_id, no, category, home, questions) VALUES (?, ?, ?, ?, ?)")
    .bind(duel.id, no, category, Number(home), JSON.stringify(questions))
    .run();
}

export async function choose(db: D1Database, duel: DuelRow, side: Side, category: string): Promise<void> {
  const board = await loadBoard(db, duel.id);
  const { step, round } = board.step(duel, side);
  const picked = board.options(duel, await loadFavorites(db, playerOn(duel, side))).find((option) => option === category);
  if (step !== "kategorie" || !picked || round > roundCount) throw new ApiError(409, "nicht-dran");
  await addRound(db, duel, round, picked, false);
}

/** Wer eine Revanche annimmt, braucht dafür selbst ein freies Duell oder die Vollversion. */
async function assertAccepts(db: D1Database, duel: DuelRow, side: Side, board: Board): Promise<void> {
  if (duel.rematch_of && side === "b" && !board.answers.some((a) => a.side === "b")) await assertRoom(db, duel.player_b!, duel.kind);
}

/** Zeigt die nächste Frage. Ab dem ersten Zeigen läuft die Zeit, auch wenn die App geschlossen wird. */
export async function showQuestion(db: D1Database, duel: DuelRow, side: Side, language: Language) {
  for (;;) {
    const board = await loadBoard(db, duel.id);
    const { step, round } = board.step(duel, side);
    if (step !== "frage") return null;
    await assertAccepts(db, duel, side, board);
    const current = board.rounds.find((r) => r.no === round)!;
    const position = board.answered(side, round).length;
    const shown = board.answers.find((a) => a.side === side && a.round === round && a.position === position);
    const now = Date.now();
    if (shown && now - shown.shown_at > (answerSeconds + graceSeconds) * 1000) {
      const { duel: fresh } = await recordAnswer(db, duel, side, null, language);
      duel = fresh;
      continue;
    }
    if (!shown) {
      await db
        .prepare("INSERT OR IGNORE INTO duel_answer (duel_id, round, position, side, shown_at) VALUES (?, ?, ?, ?, ?)")
        .bind(duel.id, round, position, side, now)
        .run();
    }
    const { id, text, category, correctAnswer, wrongAnswers } = (await loadTexts(current.questions, language)).localized(current.questions[position]!);
    return {
      id, text, category, round, position, home: current.home === 1,
      answers: shuffled([correctAnswer, ...wrongAnswers]),
      inked: inkBy(duel, other(side)) === id,
      remaining: Math.max(1, answerSeconds - (shown ? (now - shown.shown_at) / 1000 : 0)),
    };
  }
}

const inkBy = (duel: DuelRow, side: Side) => (side === "a" ? duel.ink_a : duel.ink_b);

/** Nur wer die Runde eröffnet, kann Tinte spritzen. Der andere hat die Frage dann noch vor sich. */
const mayInk = (duel: DuelRow, side: Side, round: number) =>
  chooser(round) === side && inkBy(duel, side) === null && duel.state !== "beendet";

/** Tintenattacke: verdeckt dem Gegner bei einer Frage kurz die Antworten. Einmal je Duell. */
export async function spillInk(db: D1Database, duel: DuelRow, side: Side, questionId: string): Promise<void> {
  const board = await loadBoard(db, duel.id);
  const round = board.rounds.find((r) => r.questions.includes(questionId));
  const position = round?.questions.indexOf(questionId);
  const isKnown = (who: Side) => board.answers.some((a) => a.side === who && a.round === round?.no && a.position === position);
  if (!round || !mayInk(duel, side, round.no) || !isKnown(side) || isKnown(other(side))) throw new ApiError(409, "keine-tinte");
  await db.prepare(`UPDATE duel SET ink_${side} = ? WHERE id = ? AND ink_${side} IS NULL`).bind(questionId, duel.id).run();
}

/** Zählt die Antwort mit und liefert, wie viel Prozent richtig lagen, sobald genug geantwortet haben. */
async function countAnswer(db: D1Database, questionId: string, correct: boolean): Promise<number | null> {
  const stat = await db
    .prepare(
      `INSERT INTO question_stat VALUES (?1, 1, ?2)
       ON CONFLICT (question_id) DO UPDATE SET answered = answered + 1, correct = correct + ?2 RETURNING answered, correct`,
    )
    .bind(questionId, Number(correct))
    .first<{ answered: number; correct: number }>();
  return stat && stat.answered >= 20 ? Math.round((stat.correct / stat.answered) * 100) : null;
}

export async function recordAnswer(db: D1Database, duel: DuelRow, side: Side, answer: string | null, language: Language, questionId?: string) {
  const board = await loadBoard(db, duel.id);
  const { step, round } = board.step(duel, side);
  const position = board.answered(side, round).length;
  const shown = board.answers.find((a) => a.side === side && a.round === round && a.position === position);
  const id = board.rounds.find((r) => r.no === round)?.questions[position];
  if (step !== "frage" || !shown || !id || (questionId && questionId !== id)) throw new ApiError(409, "nicht-dran");

  const now = Date.now();
  const texts = await loadTexts([id], language);
  const solution = texts.localized(id);
  const inTime = now - shown.shown_at <= (answerSeconds + graceSeconds) * 1000;
  const counted = inTime && answer !== null ? await originalAnswer(id, answer, language) : null;
  const correct = counted === texts.original(id).correctAnswer;
  const [written] = await db.batch([
    db
      .prepare(
        `UPDATE duel_answer SET answered_at = ?, answer = ?, correct = ?
         WHERE duel_id = ? AND round = ? AND position = ? AND side = ? AND answered_at IS NULL`,
      )
      .bind(now, counted, Number(correct), duel.id, round, position, side),
    ...(position === 2 ? [endRound(db, duel.id, side, round, now)] : []),
  ]);
  const isNew = written!.meta.changes === 1;
  const share = isNew && duel.kind !== "test" ? await countAnswer(db, id, correct) : null;
  if (isNew && position === 2) await addHomeRound(db, duel, side, round);
  const fresh = (await db.prepare("SELECT * FROM duel WHERE id = ?").bind(duel.id).first<DuelRow>())!;
  return {
    correct, correctAnswer: solution.correctAnswer, explanation: solution.explanation, share,
    late: answer !== null && !inTime, canInk: mayInk(fresh, side, round), duel: fresh,
  };
}

/** Gibt nach der dritten Antwort den Zug ab oder beendet das Duell. Läuft im selben Schritt wie die Antwort. */
function endRound(db: D1Database, duelId: string, side: Side, no: number, now: number): D1PreparedStatement {
  const isComplete = `(SELECT count(*) FROM duel_answer WHERE duel_id = ?1 AND round = ?2 AND side = ?3 AND answered_at IS NOT NULL) = 3`;
  if (chooser(no) === side) {
    return db
      .prepare(`UPDATE duel SET turn = ?4, deadline = ?5 WHERE id = ?1 AND turn = ?3 AND state IN ('sucht', 'laeuft') AND ${isComplete}`)
      .bind(duelId, no, side, other(side), now + turnTime);
  }
  const lead = `(SELECT sum(CASE side WHEN 'a' THEN correct ELSE -correct END) FROM duel_answer WHERE duel_id = ?1)`;
  return db
    .prepare(
      `UPDATE duel SET state = 'beendet', end_reason = 'gespielt', ended_at = ?4,
         winner = CASE sign(${lead}) WHEN 1 THEN 'a' WHEN -1 THEN 'b' ELSE 'remis' END
       WHERE id = ?1 AND state = 'laeuft' AND ?2 = ${roundCount} AND ${isComplete}`,
    )
    .bind(duelId, no, side, now);
}

/** Heimspiel: Runde 3 kommt aus dem Gebiet von B, Runde 4 aus dem von A. Schon gespielte Kategorien fallen weg. */
async function addHomeRound(db: D1Database, duel: DuelRow, side: Side, no: number): Promise<void> {
  if (chooser(no) === side) return;
  const host = no + 1 === 3 ? duel.player_b : no + 1 === 4 ? duel.player_a : null;
  const profile = host ? await loadProfile(db, host) : null;
  if (!profile) return;
  const board = await loadBoard(db, duel.id);
  const category = homeCategories(profile).find((wish) => categoriesOf(duel.land).includes(wish) && !board.rounds.some((round) => round.category === wish));
  if (category) await addRound(db, duel, no + 1, category, true);
}

export async function resign(db: D1Database, duel: DuelRow, side: Side): Promise<void> {
  await db
    .prepare(
      `UPDATE duel SET ended_at = ?1, code = NULL,
         winner = CASE WHEN state = 'laeuft' AND NOT (${isUnaccepted}) THEN ?2 END,
         end_reason = CASE state WHEN 'laeuft' THEN 'aufgabe' END,
         state = CASE WHEN state = 'laeuft' AND NOT (${isUnaccepted}) THEN 'beendet' ELSE 'abgebrochen' END
       WHERE id = ?3 AND state IN ('sucht', 'laeuft')`,
    )
    .bind(Date.now(), other(side), duel.id)
    .run();
}

/** Der Testgegner spielt sofort, sobald er dran ist. Eine ganze Runde kostet ihn nur wenige Abfragen. */
export async function playTestOpponent(db: D1Database, duelId: string): Promise<void> {
  for (;;) {
    const duel = await db.prepare("SELECT * FROM duel WHERE id = ?").bind(duelId).first<DuelRow>();
    if (duel?.kind !== "test") return;
    const board = await loadBoard(db, duelId);
    const { step, round } = board.step(duel, "b");
    if (step === "kategorie") {
      await choose(db, duel, "b", board.options(duel, [])[0]!);
    } else if (step === "frage") {
      const now = Date.now();
      const ids = board.rounds.find((r) => r.no === round)!.questions;
      const { original } = await loadTexts(ids, "de");
      await db.batch([
        ...ids.map((id, position) => {
          const { correctAnswer, wrongAnswers } = original(id);
          const correct = crypto.getRandomValues(new Uint8Array(1))[0]! < 150;
          return db
            .prepare(
              `INSERT OR IGNORE INTO duel_answer (duel_id, round, position, side, shown_at, answered_at, answer, correct)
               VALUES (?1, ?2, ?3, 'b', ?4, ?4, ?5, ?6)`,
            )
            .bind(duelId, round, position, now, correct ? correctAnswer : wrongAnswers[0]!, Number(correct));
        }),
        endRound(db, duelId, "b", round, now),
      ]);
      if (mayInk(duel, "b", round)) await spillInk(db, duel, "b", ids[0]!);
      await addHomeRound(db, duel, "b", round);
    } else {
      return;
    }
  }
}

// MARK: Ausgabe

export const describeDuel = async (db: D1Database, duel: DuelRow, side: Side, language: Language) =>
  (await describe(db, [{ duel, side }], language))[0]!;

/** Beschreibt beliebig viele Duelle mit gleich vielen Abfragen. Cloudflare begrenzt sie je Anfrage. */
async function describe(db: D1Database, duels: { duel: DuelRow; side: Side }[], language: Language) {
  if (duels.length === 0) return [];
  const list = <T>(values: T[]) => JSON.stringify(values);
  const me = playerOn(duels[0]!.duel, duels[0]!.side);
  const [boards, [profiles, unread, settings]] = await Promise.all([
    loadBoards(db, duels.map(({ duel }) => duel.id)),
    db.batch<any>([
      db
        .prepare("SELECT * FROM profile WHERE user_id IN (SELECT value FROM json_each(?))")
        .bind(list(duels.map(({ duel, side }) => playerOn(duel, other(side))).filter((id) => id !== null))),
      db
        .prepare(
          `SELECT m.duel_id, count(*) n FROM message m JOIN duel d ON d.id = m.duel_id
           WHERE m.duel_id IN (SELECT value FROM json_each(?1)) AND m.sender != ?2
             AND m.id > CASE d.player_a WHEN ?2 THEN d.read_a ELSE d.read_b END GROUP BY m.duel_id`,
        )
        .bind(list(duels.map(({ duel }) => duel.id)), me),
      db.prepare("SELECT favorites FROM settings WHERE user_id = ?").bind(me),
    ]),
  ]);
  const profileById = new Map((profiles!.results as ProfileRow[]).map((row) => [row.user_id, profileOf(row)]));
  const unreadById = new Map((unread!.results as { duel_id: string; n: number }[]).map((row) => [row.duel_id, row.n]));
  const favorites = JSON.parse(settings!.results[0]?.favorites ?? "[]") as Category[];
  const played = await loadTexts([...boards.values()].flatMap((board) => board.rounds.flatMap((round) => round.questions)), language);
  return duels.map(({ duel, side }) =>
    describeOne(duel, side, boards.get(duel.id)!, profileById.get(playerOn(duel, other(side)) ?? ""), unreadById.get(duel.id) ?? 0, favorites, language, played),
  );
}

function describeOne(
  duel: DuelRow, side: Side, board: Board, opponent: Profile | undefined, unread: number, favorites: Category[], language: Language,
  { localized, translateAnswer }: Texts,
) {
  const { step, round } = board.step(duel, side);
  const isOver = step === "ende";
  // Gegnerantworten gibt es erst nach der eigenen Runde.
  const visible = board.rounds.filter((r) => isOver || board.isDone(side, r.no)).map((r) => r.no);

  return {
    id: duel.id,
    kind: duel.kind,
    state: duel.state,
    code: duel.code,
    land: duel.land,
    opponent: opponent
      ? {
          nickname: duel.kind === "test" ? texts[language].testOpponent : opponent.nickname,
          job: opponent.shareJob ? opponent.job : null,
          gender: opponent.shareGender ? opponent.gender : null,
        }
      : null,
    // Der Herausgeforderte kann eine Revanche ablehnen, ohne zu verlieren.
    isInvitation: duel.rematch_of !== null && side === "b" && duel.state === "laeuft" && !board.answers.some((a) => a.side === "b"),
    step,
    round,
    options: step === "kategorie" ? board.options(duel, favorites) : [],
    myScore: board.score(side),
    theirScore: board.score(other(side), visible),
    deadline: duel.deadline,
    result: duel.winner === null ? null : duel.winner === "remis" ? "remis" : duel.winner === side ? "sieg" : "niederlage",
    endReason: duel.end_reason,
    unread,
    rounds: board.rounds.map((r) => ({
      no: r.no,
      category: r.category,
      home: r.home === 1,
      turns: board.answers
        .filter((a) => a.side === side && a.round === r.no && a.answered_at !== null)
        .map((mine) => {
          const { id, text, correctAnswer } = localized(r.questions[mine.position]!);
          const theirs = visible.includes(r.no)
            ? board.answers.find((a) => a.side !== side && a.round === r.no && a.position === mine.position && a.answered_at !== null)
            : undefined;
          return {
            questionId: id, text, correctAnswer,
            myAnswer: translateAnswer(id, mine.answer), myCorrect: mine.correct === 1,
            theirAnswered: theirs !== undefined, theirAnswer: translateAnswer(id, theirs?.answer ?? null), theirCorrect: theirs?.correct === 1,
          };
        }),
    })),
  };
}

export async function listDuels(db: D1Database, userId: string, language: Language) {
  const { results } = await db
    .prepare(
      `SELECT * FROM duel WHERE (player_a = ?1 OR player_b = ?1) AND (state IN ('sucht', 'laeuft') OR ended_at > ?2)
       ORDER BY coalesce(ended_at, 9e15) DESC, deadline LIMIT 25`,
    )
    .bind(userId, Date.now() - 30 * 24 * 60 * 60 * 1000)
    .all<DuelRow>();
  return describe(db, results.map((duel) => ({ duel, side: sideOf(duel, userId) })), language);
}
