import type { Env } from "./env.ts";
import { ApiError } from "./errors.ts";
import { isUnlocked } from "./purchase.ts";
import { loadProfile, type Profile } from "./profile.ts";
import { categories, homeCategory, pickQuestions, question, shuffled, type Category } from "./questions.ts";

export type Side = "a" | "b";
export type Kind = "zufall" | "freund" | "test";

export const roundCount = 5;
export const freeDuels = 3;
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
}

interface RoundRow { no: number; category: Category; home: number; questions: string }
interface AnswerRow {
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

/** Beendet alles, dessen Frist abgelaufen ist. Mit `userId` nur die Duelle dieses Spielers. */
export async function expireDuels(db: D1Database, now: number, userId?: string): Promise<void> {
  const mine = userId ? "AND (player_a = ?2 OR player_b = ?2)" : "AND ?2 IS NULL";
  await db.batch([
    db.prepare(`UPDATE duel SET state = 'abgebrochen', ended_at = ?1 WHERE state = 'sucht' AND deadline < ?1 ${mine}`).bind(now, userId ?? null),
    db
      .prepare(
        `UPDATE duel SET state = 'beendet', end_reason = 'frist', ended_at = ?1, winner = CASE turn WHEN 'a' THEN 'b' ELSE 'a' END
         WHERE state = 'laeuft' AND deadline < ?1 ${mine}`,
      )
      .bind(now, userId ?? null),
  ]);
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

export async function duelsUsed(db: D1Database, userId: string): Promise<number> {
  const used = await db
    .prepare("SELECT count(*) n FROM duel WHERE (player_a = ?1 OR player_b = ?1) AND state != 'abgebrochen' AND kind != 'test'")
    .bind(userId)
    .first<number>("n");
  return used ?? 0;
}

async function assertMayStart(env: Env, userId: string, kind: Kind): Promise<Profile> {
  const profile = await loadProfile(env.DB, userId);
  if (!profile) throw new ApiError(409, "profil-fehlt");
  const banned = await env.DB.prepare("SELECT 1 FROM ban WHERE user_id = ? AND scope = 'alles'").bind(userId).first();
  if (banned) throw new ApiError(403, "gesperrt");
  const open = await env.DB
    .prepare("SELECT count(*) n FROM duel WHERE (player_a = ?1 OR player_b = ?1) AND state IN ('sucht', 'laeuft')")
    .bind(userId)
    .first<number>("n");
  if ((open ?? 0) >= openLimit) throw new ApiError(409, "zu-viele-duelle");
  if (kind !== "test" && (await duelsUsed(env.DB, userId)) >= freeDuels && !(await isUnlocked(env.DB, userId))) {
    throw new ApiError(402, "kauf-noetig");
  }
  return profile;
}

const isBlocked = "SELECT 1 FROM block WHERE (user_id = ?1 AND blocked = ?2) OR (user_id = ?2 AND blocked = ?1)";
export const areBlocked = async (db: D1Database, one: string, two: string) =>
  (await db.prepare(isBlocked).bind(one, two).first()) !== null;

async function insertDuel(db: D1Database, duel: Pick<DuelRow, "kind" | "state" | "player_a"> & Partial<DuelRow>): Promise<string> {
  const id = crypto.randomUUID();
  const now = Date.now();
  await db
    .prepare(
      `INSERT INTO duel (id, kind, state, code, player_a, player_b, chat_a, chat_b, deadline, created_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
    )
    .bind(
      id, duel.kind, duel.state, duel.code ?? null, duel.player_a, duel.player_b ?? null,
      duel.chat_a ?? 0, duel.chat_b ?? 0, now + turnTime, now,
    )
    .run();
  return id;
}

/** Sechs Zeichen ohne leicht verwechselbare. */
function inviteCode(): string {
  const alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
  return [...crypto.getRandomValues(new Uint8Array(6))].map((byte) => alphabet[byte % alphabet.length]).join("");
}

export async function startRandom(env: Env, userId: string): Promise<string> {
  const me = await assertMayStart(env, userId, "zufall");
  const now = Date.now();
  // Wünsche müssen für beide passen. Unter 16 geht es nur mit Gegnern ohne Geschlechterwunsch.
  const candidate = await env.DB
    .prepare(
      `SELECT d.id FROM duel d JOIN profile p ON p.user_id = d.player_a
       WHERE d.kind = 'zufall' AND d.state = 'sucht' AND d.turn = 'b' AND d.deadline > ?1 AND d.player_a != ?2
         AND (p.opponent_gender = 'egal' OR (p.opponent_gender = ?3 AND ?5 = '16+'))
         AND (?4 = 'egal' OR (p.gender = ?4 AND p.age_group = '16+'))
         AND NOT EXISTS (SELECT 1 FROM block WHERE (user_id = ?2 AND blocked = d.player_a) OR (user_id = d.player_a AND blocked = ?2))
         AND NOT EXISTS (SELECT 1 FROM ban WHERE user_id = d.player_a AND scope = 'alles')
       ORDER BY d.created_at LIMIT 5`,
    )
    .bind(now, userId, me.gender, me.opponentGender, me.ageGroup)
    .all<{ id: string }>();
  for (const { id } of candidate.results) if (await join(env.DB, id, userId)) return id;
  return insertDuel(env.DB, { kind: "zufall", state: "sucht", player_a: userId });
}

async function join(db: D1Database, id: string, userId: string): Promise<boolean> {
  const { meta } = await db
    .prepare("UPDATE duel SET player_b = ?1, state = 'laeuft', code = NULL, deadline = ?2 WHERE id = ?3 AND state = 'sucht' AND player_b IS NULL")
    .bind(userId, Date.now() + turnTime, id)
    .run();
  return meta.changes === 1;
}

export async function startWithFriend(env: Env, userId: string): Promise<string> {
  await assertMayStart(env, userId, "freund");
  return insertDuel(env.DB, { kind: "freund", state: "sucht", player_a: userId, code: inviteCode() });
}

export async function joinFriend(env: Env, userId: string, code: string): Promise<string> {
  await assertMayStart(env, userId, "freund");
  const duel = await env.DB
    .prepare("SELECT * FROM duel WHERE code = ? AND state = 'sucht' AND deadline > ?")
    .bind(code.trim().toUpperCase(), Date.now())
    .first<DuelRow>();
  if (!duel?.player_a || (await areBlocked(env.DB, duel.player_a, userId))) throw new ApiError(404, "code-falsch");
  if (duel.player_a === userId) throw new ApiError(409, "eigener-code");
  if (!(await join(env.DB, duel.id, userId))) throw new ApiError(404, "code-falsch");
  return duel.id;
}

export async function rematch(env: Env, userId: string, duelId: string): Promise<string> {
  const { duel, side } = await findDuel(env.DB, duelId, userId);
  if (duel.kind === "test") return startTest(env, userId);
  await assertMayStart(env, userId, duel.kind);
  const opponent = playerOn(duel, other(side));
  if (duel.state !== "beendet" || !opponent || (await areBlocked(env.DB, userId, opponent))) throw new ApiError(409, "gegner-weg");
  return insertDuel(env.DB, {
    kind: duel.kind, state: "laeuft", player_a: userId, player_b: opponent,
    chat_a: side === "a" ? duel.chat_a : duel.chat_b, chat_b: side === "a" ? duel.chat_b : duel.chat_a,
  });
}

/** Duell gegen einen offen als Computer benannten Testgegner, für Tests und die App-Store-Prüfung. */
export async function startTest(env: Env, userId: string): Promise<string> {
  await assertMayStart(env, userId, "test");
  const now = Date.now();
  await env.DB.batch([
    env.DB
      .prepare(`INSERT OR IGNORE INTO "user" (id, name, email, emailVerified, createdAt, updatedAt) VALUES (?1, '', ?2, 0, ?3, ?3)`)
      .bind(testOpponent, "testgegner@quizkrake.invalid", new Date(now).toISOString()),
    env.DB
      .prepare(
        `INSERT OR IGNORE INTO profile VALUES (?, 'Testgegner Computer', '16+', 'keine-angabe', 'gastronomie', '["kochen"]', 'egal', 0, 1, ?)`,
      )
      .bind(testOpponent, now),
  ]);
  return insertDuel(env.DB, { kind: "test", state: "laeuft", player_a: userId, player_b: testOpponent, chat_b: 1 });
}

// MARK: Spielen

async function loadBoard(db: D1Database, duelId: string) {
  const [rounds, answers] = await db.batch<RoundRow | AnswerRow>([
    db.prepare("SELECT no, category, home, questions FROM duel_round WHERE duel_id = ? ORDER BY no").bind(duelId),
    db.prepare("SELECT * FROM duel_answer WHERE duel_id = ? ORDER BY round, position").bind(duelId),
  ]);
  return new Board(
    (rounds!.results as RoundRow[]).map((row) => ({ ...row, questions: JSON.parse(row.questions) as string[] })),
    answers!.results as AnswerRow[],
  );
}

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
  options(duelId: string, favorites: Category[]): Category[] {
    const used = new Set(this.rounds.map((round) => round.category));
    const seed = [...`${duelId}${this.rounds.length}`].reduce((hash, char) => (Math.imul(hash, 31) + char.charCodeAt(0)) >>> 0, 7);
    const free = categories.filter((category) => !used.has(category));
    const mixed: Category[] = [];
    for (let n = seed; free.length > 0; n = Math.floor(n / 7) + 11) mixed.push(...free.splice(n % free.length, 1));
    const isFavorite = (category: Category) => favorites.includes(category);
    return [...mixed.filter(isFavorite), ...mixed.filter((category) => !isFavorite(category))].slice(0, 3);
  }
}

export async function loadFavorites(db: D1Database, userId: string | null): Promise<Category[]> {
  const text = await db.prepare("SELECT favorites FROM settings WHERE user_id = ?").bind(userId).first<string>("favorites");
  return text ? (JSON.parse(text) as Category[]) : [];
}

async function addRound(db: D1Database, duel: DuelRow, no: number, category: Category, home: boolean): Promise<void> {
  const { results } = await db
    .prepare(
      `SELECT r.questions FROM duel_round r JOIN duel d ON d.id = r.duel_id
       WHERE d.player_a IN (?1, ?2) OR d.player_b IN (?1, ?2) ORDER BY d.created_at DESC LIMIT 200`,
    )
    .bind(duel.player_a, duel.player_b ?? duel.player_a)
    .all<{ questions: string }>();
  const seen = new Set(results.flatMap((row) => JSON.parse(row.questions) as string[]));
  await db
    .prepare("INSERT OR IGNORE INTO duel_round (duel_id, no, category, home, questions) VALUES (?, ?, ?, ?, ?)")
    .bind(duel.id, no, category, Number(home), JSON.stringify(pickQuestions(category, seen)))
    .run();
}

export async function choose(db: D1Database, duel: DuelRow, side: Side, category: string): Promise<void> {
  const board = await loadBoard(db, duel.id);
  const { step, round } = board.step(duel, side);
  const picked = board.options(duel.id, await loadFavorites(db, playerOn(duel, side))).find((option) => option === category);
  if (step !== "kategorie" || !picked) throw new ApiError(409, "nicht-dran");
  await addRound(db, duel, round, picked, false);
}

/** Zeigt die nächste Frage. Ab dem ersten Zeigen läuft die Zeit, auch wenn die App geschlossen wird. */
export async function showQuestion(db: D1Database, duel: DuelRow, side: Side) {
  for (;;) {
    const board = await loadBoard(db, duel.id);
    const { step, round } = board.step(duel, side);
    if (step !== "frage") return null;
    const current = board.rounds.find((r) => r.no === round)!;
    const position = board.answered(side, round).length;
    const shown = board.answers.find((a) => a.side === side && a.round === round && a.position === position);
    const now = Date.now();
    if (shown && now - shown.shown_at > (answerSeconds + graceSeconds) * 1000) {
      const { duel: fresh } = await recordAnswer(db, duel, side, null);
      duel = fresh;
      continue;
    }
    if (!shown) {
      await db
        .prepare("INSERT OR IGNORE INTO duel_answer (duel_id, round, position, side, shown_at) VALUES (?, ?, ?, ?, ?)")
        .bind(duel.id, round, position, side, now)
        .run();
    }
    const { id, text, category, correctAnswer, wrongAnswers } = question(current.questions[position]!);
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

export async function recordAnswer(db: D1Database, duel: DuelRow, side: Side, answer: string | null, questionId?: string) {
  const board = await loadBoard(db, duel.id);
  const { step, round } = board.step(duel, side);
  const position = board.answered(side, round).length;
  const shown = board.answers.find((a) => a.side === side && a.round === round && a.position === position);
  const id = board.rounds.find((r) => r.no === round)?.questions[position];
  if (step !== "frage" || !shown || !id || (questionId && questionId !== id)) throw new ApiError(409, "nicht-dran");

  const now = Date.now();
  const { correctAnswer, explanation } = question(id);
  const inTime = now - shown.shown_at <= (answerSeconds + graceSeconds) * 1000;
  const counted = inTime ? answer : null;
  const correct = counted === correctAnswer;
  const { meta } = await db
    .prepare(
      `UPDATE duel_answer SET answered_at = ?, answer = ?, correct = ?
       WHERE duel_id = ? AND round = ? AND position = ? AND side = ? AND answered_at IS NULL`,
    )
    .bind(now, counted, Number(correct), duel.id, round, position, side)
    .run();
  const share = meta.changes === 1 && duel.kind !== "test" ? await countAnswer(db, id, correct) : null;
  if (meta.changes === 1 && position === 2) await endRound(db, duel, side, round);
  const fresh = (await db.prepare("SELECT * FROM duel WHERE id = ?").bind(duel.id).first<DuelRow>())!;
  return { correct, correctAnswer, explanation, share, canInk: mayInk(fresh, side, round), duel: fresh };
}

async function endRound(db: D1Database, duel: DuelRow, side: Side, no: number): Promise<void> {
  const now = Date.now();
  if (chooser(no) === side) {
    await db
      .prepare("UPDATE duel SET turn = ?, deadline = ? WHERE id = ? AND turn = ?")
      .bind(other(side), now + turnTime, duel.id, side)
      .run();
    return;
  }
  if (no === roundCount) {
    const board = await loadBoard(db, duel.id);
    const [a, b] = [board.score("a"), board.score("b")];
    await db
      .prepare("UPDATE duel SET state = 'beendet', end_reason = 'gespielt', ended_at = ?, winner = ? WHERE id = ? AND state = 'laeuft'")
      .bind(now, a === b ? "remis" : a > b ? "a" : "b", duel.id)
      .run();
    return;
  }
  // Heimspiel: Runde 3 kommt aus dem Berufsfeld von B, Runde 4 aus dem von A.
  const host = no + 1 === 3 ? duel.player_b : no + 1 === 4 ? duel.player_a : null;
  const profile = host ? await loadProfile(db, host) : null;
  const category = profile ? homeCategory(profile) : undefined;
  if (!category) return;
  const board = await loadBoard(db, duel.id);
  if (!board.rounds.some((round) => round.category === category)) await addRound(db, duel, no + 1, category, true);
}

export async function resign(db: D1Database, duel: DuelRow, side: Side): Promise<void> {
  await db
    .prepare(
      `UPDATE duel SET ended_at = ?1, code = NULL,
         winner = CASE state WHEN 'laeuft' THEN ?2 END, end_reason = CASE state WHEN 'laeuft' THEN 'aufgabe' END,
         state = CASE state WHEN 'laeuft' THEN 'beendet' ELSE 'abgebrochen' END
       WHERE id = ?3 AND state IN ('sucht', 'laeuft')`,
    )
    .bind(Date.now(), other(side), duel.id)
    .run();
}

/** Der Testgegner spielt sofort, sobald er dran ist. */
export async function playTestOpponent(db: D1Database, duelId: string): Promise<void> {
  for (;;) {
    const duel = await db.prepare("SELECT * FROM duel WHERE id = ?").bind(duelId).first<DuelRow>();
    if (duel?.kind !== "test") return;
    const board = await loadBoard(db, duelId);
    const { step } = board.step(duel, "b");
    if (step === "kategorie") {
      await choose(db, duel, "b", board.options(duelId, [])[0]!);
    } else if (step === "frage") {
      const shown = (await showQuestion(db, duel, "b"))!;
      const { correctAnswer, wrongAnswers } = question(shown.id);
      await recordAnswer(db, duel, "b", crypto.getRandomValues(new Uint8Array(1))[0]! < 150 ? correctAnswer : wrongAnswers[0]!);
      if (mayInk(duel, "b", shown.round)) await spillInk(db, duel, "b", shown.id);
    } else {
      return;
    }
  }
}

// MARK: Ausgabe

export async function describeDuel(db: D1Database, duel: DuelRow, side: Side) {
  const board = await loadBoard(db, duel.id);
  const opponentId = playerOn(duel, other(side));
  const opponent = opponentId ? await loadProfile(db, opponentId) : null;
  const { step, round } = board.step(duel, side);
  const isOver = step === "ende";
  // Gegnerantworten gibt es erst nach der eigenen Runde.
  const visible = board.rounds.filter((r) => isOver || board.isDone(side, r.no)).map((r) => r.no);
  const unread = await db
    .prepare("SELECT count(*) n FROM message WHERE duel_id = ? AND id > ? AND sender = ?")
    .bind(duel.id, side === "a" ? duel.read_a : duel.read_b, opponentId ?? "")
    .first<number>("n");

  return {
    id: duel.id,
    kind: duel.kind,
    state: duel.state,
    code: duel.code,
    opponent: opponent && {
      nickname: opponent.nickname,
      job: opponent.shareJob ? opponent.job : null,
      gender: opponent.shareGender ? opponent.gender : null,
    },
    step,
    round,
    options: step === "kategorie" ? board.options(duel.id, await loadFavorites(db, playerOn(duel, side))) : [],
    myScore: board.score(side),
    theirScore: board.score(other(side), visible),
    deadline: duel.deadline,
    result: duel.winner === null ? null : duel.winner === "remis" ? "remis" : duel.winner === side ? "sieg" : "niederlage",
    endReason: duel.end_reason,
    unread: unread ?? 0,
    rounds: board.rounds.map((r) => ({
      no: r.no,
      category: r.category,
      home: r.home === 1,
      turns: board.answers
        .filter((a) => a.side === side && a.round === r.no && a.answered_at !== null)
        .map((mine) => {
          const { id, text, correctAnswer } = question(r.questions[mine.position]!);
          const theirs = visible.includes(r.no)
            ? board.answers.find((a) => a.side !== side && a.round === r.no && a.position === mine.position && a.answered_at !== null)
            : undefined;
          return {
            questionId: id, text, correctAnswer,
            myAnswer: mine.answer, myCorrect: mine.correct === 1,
            theirAnswered: theirs !== undefined, theirAnswer: theirs?.answer ?? null, theirCorrect: theirs?.correct === 1,
          };
        }),
    })),
  };
}

export async function listDuels(db: D1Database, userId: string) {
  const { results } = await db
    .prepare(
      `SELECT * FROM duel WHERE (player_a = ?1 OR player_b = ?1) AND (state IN ('sucht', 'laeuft') OR ended_at > ?2)
       ORDER BY coalesce(ended_at, 9e15) DESC, deadline LIMIT 25`,
    )
    .bind(userId, Date.now() - 30 * 24 * 60 * 60 * 1000)
    .all<DuelRow>();
  return Promise.all(results.map((duel) => describeDuel(db, duel, sideOf(duel, userId))));
}
