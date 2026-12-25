import { expect } from "vitest";
import { loadTexts } from "../src/questions.ts";
import { call, changeAddress, db, language, profile, signIn } from "./helpers.ts";

let count = 0;
export interface Player { token: string; email: string; name: string }

/** Wie nach dem Gratis-Kauf in der App */
export const startTrial = (email: string, startedAt = Date.now()) =>
  db
    .prepare(`INSERT INTO trial (transaction_id, user_id, started_at) SELECT ?1, id, ?2 FROM "user" WHERE email = ?1`)
    .bind(email, startedAt)
    .run();

export async function player(changes: Partial<Record<keyof typeof profile, unknown>> = {}): Promise<Player> {
  const name = `Spieler ${++count}`;
  const email = `spieler${count}@example.com`;
  changeAddress();
  const token = await signIn(email);
  expect((await call("PUT", "/api/profile", { ...profile, nickname: name, ...changes }, token)).status).toBe(200);
  await startTrial(email);
  return { token, email, name };
}

export const post = (who: Player, path: string, body: unknown = {}) => call("POST", path, body, who.token);
export const get = (who: Player, path: string) => call("GET", path, undefined, who.token);
export const start = async (who: Player, body: unknown) => (await post(who, "/api/duels", body)).json;

/** Spielt, bis der andere dran oder das Duell vorbei ist. */
export async function playTurn(who: Player, id: string, right = true) {
  let duel = (await get(who, `/api/duels/${id}`)).json;
  while (duel.step === "kategorie" || duel.step === "frage") {
    if (duel.step === "kategorie") {
      expect(duel.options).toHaveLength(3);
      duel = (await post(who, `/api/duels/${id}/category`, { category: duel.options[0] })).json;
    } else {
      const shown = (await post(who, `/api/duels/${id}/question`)).json.question;
      const { correctAnswer, wrongAnswers } = (await loadTexts([shown.id], language ?? "de")).localized(shown.id);
      expect(shown.answers.toSorted()).toEqual([correctAnswer, ...wrongAnswers].toSorted());
      const answer = right ? correctAnswer : wrongAnswers[0];
      const result = (await post(who, `/api/duels/${id}/answer`, { questionId: shown.id, answer })).json;
      expect(result.correct).toBe(right);
      duel = result.duel;
    }
  }
  return duel;
}

export async function friends(a: Player, b: Player): Promise<string> {
  const { id, code } = await start(a, { kind: "freund" });
  expect((await post(b, "/api/duels/join", { code: code.toLowerCase() })).json.id).toBe(id);
  return id;
}
