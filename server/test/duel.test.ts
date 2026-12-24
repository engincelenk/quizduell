import { createExecutionContext, createScheduledController, env } from "cloudflare:test";
import { describe, expect, it } from "vitest";
import app from "../src/index.ts";
import { question } from "../src/questions.ts";
import { call, changeAddress, db, mails, profile, signIn } from "./helpers.ts";

let count = 0;
interface Player { token: string; email: string; name: string }

async function player(changes: Partial<Record<keyof typeof profile, unknown>> = {}): Promise<Player> {
  const name = `Spieler ${++count}`;
  const email = `spieler${count}@example.com`;
  changeAddress();
  const token = await signIn(email);
  expect((await call("PUT", "/api/profile", { ...profile, nickname: name, ...changes }, token)).status).toBe(200);
  return { token, email, name };
}

const post = (who: Player, path: string, body: unknown = {}) => call("POST", path, body, who.token);
const get = (who: Player, path: string) => call("GET", path, undefined, who.token);
const start = async (who: Player, body: unknown) => (await post(who, "/api/duels", body)).json;

/** Spielt, bis der andere dran oder das Duell vorbei ist. */
async function playTurn(who: Player, id: string, right = true) {
  let duel = (await get(who, `/api/duels/${id}`)).json;
  while (duel.step === "kategorie" || duel.step === "frage") {
    if (duel.step === "kategorie") {
      expect(duel.options).toHaveLength(3);
      duel = (await post(who, `/api/duels/${id}/category`, { category: duel.options[0] })).json;
    } else {
      const shown = (await post(who, `/api/duels/${id}/question`)).json.question;
      const { correctAnswer, wrongAnswers } = question(shown.id);
      expect(shown.answers.toSorted()).toEqual([correctAnswer, ...wrongAnswers].toSorted());
      const answer = right ? correctAnswer : wrongAnswers[0];
      const result = (await post(who, `/api/duels/${id}/answer`, { questionId: shown.id, answer })).json;
      expect(result.correct).toBe(right);
      duel = result.duel;
    }
  }
  return duel;
}

async function friends(a: Player, b: Player): Promise<string> {
  const { id, code } = await start(a, { kind: "freund" });
  expect((await post(b, "/api/duels/join", { code: code.toLowerCase() })).json.id).toBe(id);
  return id;
}

describe("Duell", () => {
  it("läuft über fünf Runden mit Heimspielen und endet mit einem Ergebnis", async () => {
    const [a, b] = [await player({ job: "landwirtschaft" }), await player({ job: "verkehr-logistik" })];
    const id = await friends(a, b);
    for (let i = 0; i < 3; i++) {
      await playTurn(a, id);
      await playTurn(b, id, false);
    }
    const forA = (await get(a, `/api/duels/${id}`)).json;
    const forB = (await get(b, `/api/duels/${id}`)).json;
    expect(forA).toMatchObject({ state: "beendet", step: "ende", result: "sieg", myScore: 15, theirScore: 0, endReason: "gespielt" });
    expect(forB).toMatchObject({ result: "niederlage", myScore: 0, theirScore: 15 });
    expect(forA.rounds).toHaveLength(5);
    expect(new Set(forA.rounds.map((round: any) => round.category)).size).toBe(5);
    expect(forA.opponent).toEqual({ nickname: b.name, job: "verkehr-logistik", gender: null });
    const ids = forA.rounds.flatMap((round: any) => round.turns.map((turn: any) => turn.questionId));
    expect(new Set(ids).size).toBe(15);
  });

  it("verrät Antworten des Gegners erst nach der eigenen Runde und nie die Lösung", async () => {
    const [a, b] = [await player(), await player()];
    const id = await friends(a, b);
    await playTurn(a, id);
    const before = (await get(b, `/api/duels/${id}`)).json;
    expect(before).toMatchObject({ step: "frage", theirScore: 0 });
    expect(before.rounds[0].turns).toEqual([]);
    const shown = (await post(b, `/api/duels/${id}/question`)).json;
    expect(JSON.stringify(shown)).not.toContain("correctAnswer");
    expect(JSON.stringify(shown)).not.toContain("explanation");
    expect((await playTurn(b, id, false)).rounds[0].turns[0]).toMatchObject({ myCorrect: false, theirCorrect: true });
  });

  it("zählt verspätete und doppelte Antworten nicht", async () => {
    const a = await player();
    const { id, options } = await start(a, { kind: "zufall" });
    await post(a, `/api/duels/${id}/category`, { category: options[1] });
    const first = (await post(a, `/api/duels/${id}/question`)).json.question;
    await db.prepare("UPDATE duel_answer SET shown_at = shown_at - 30000 WHERE duel_id = ?").bind(id).run();
    const late = await post(a, `/api/duels/${id}/answer`, { questionId: first.id, answer: question(first.id).correctAnswer });
    expect(late.json.correct).toBe(false);
    expect((await post(a, `/api/duels/${id}/answer`, { questionId: first.id, answer: "x" })).status).toBe(409);
    // Wer die App bei offener Frage schließt, bekommt danach die nächste.
    const second = (await post(a, `/api/duels/${id}/question`)).json.question;
    await db.prepare("UPDATE duel_answer SET shown_at = shown_at - 30000 WHERE duel_id = ? AND position = 1").bind(id).run();
    const third = (await post(a, `/api/duels/${id}/question`)).json.question;
    expect([second.position, third.position]).toEqual([1, 2]);
  });

  it("lässt nur Beteiligte und nur den ran, der dran ist", async () => {
    const [a, b, stranger] = [await player(), await player(), await player()];
    const id = await friends(a, b);
    expect((await get(stranger, `/api/duels/${id}`)).status).toBe(404);
    expect((await post(b, `/api/duels/${id}/category`, { category: "sport" })).status).toBe(409);
    expect((await get(b, `/api/duels/${id}`)).json.step).toBe("warten");
  });

  it("wertet eine abgelaufene Frist und eine Aufgabe als Niederlage", async () => {
    const [a, b] = [await player(), await player()];
    const late = await friends(a, b);
    await playTurn(a, late);
    await db.prepare("UPDATE duel SET deadline = 1 WHERE id = ?").bind(late).run();
    expect((await get(b, `/api/duels/${late}`)).json).toMatchObject({ result: "niederlage", endReason: "frist" });
    const given = await friends(a, b);
    expect((await post(a, `/api/duels/${given}/resign`)).json).toMatchObject({ result: "niederlage", endReason: "aufgabe" });
    expect((await get(b, "/api/duels")).json.duels).toHaveLength(2);
  });
});

describe("Gegnersuche", () => {
  const clear = () => db.prepare("DELETE FROM duel").run();

  it("führt zwei Suchende zusammen, sobald der erste gespielt hat", async () => {
    await clear();
    const [a, b] = [await player(), await player()];
    const { id } = await start(a, { kind: "zufall" });
    expect((await playTurn(a, id)).state).toBe("sucht");
    expect(await start(b, { kind: "zufall" })).toMatchObject({ id, state: "laeuft", step: "frage", opponent: { nickname: a.name } });
  });

  it("beachtet die Wünsche beider Seiten und das Alter", async () => {
    await clear();
    const picky = await player({ gender: "maennlich", opponentGender: "weiblich" });
    const { id } = await start(picky, { kind: "zufall" });
    await playTurn(picky, id);
    const man = await player({ gender: "maennlich" });
    expect((await start(man, { kind: "zufall" })).id).not.toBe(id);
    const girl = await player({ gender: "weiblich", ageGroup: "13-15" });
    expect((await start(girl, { kind: "zufall" })).id).not.toBe(id);
    const other = await player({ gender: "weiblich", opponentGender: "divers" });
    expect((await start(other, { kind: "zufall" })).id).not.toBe(id);
    const woman = await player({ gender: "weiblich" });
    expect((await start(woman, { kind: "zufall" })).id).toBe(id);
  });

  it("bringt Blockierte nicht mehr zusammen", async () => {
    await clear();
    const [a, b] = [await player(), await player()];
    const first = await friends(a, b);
    await post(b, `/api/duels/${first}/block`);
    const { id } = await start(a, { kind: "zufall" });
    await playTurn(a, id);
    expect((await start(b, { kind: "zufall" })).id).not.toBe(id);
    const { code } = await start(a, { kind: "freund" });
    expect((await post(b, "/api/duels/join", { code })).status).toBe(404);
  });

  it("verlangt nach drei Duellen den Kauf", async () => {
    const a = await player();
    for (let i = 0; i < 3; i++) await start(a, { kind: "freund" });
    const fourth = await post(a, "/api/duels", { kind: "zufall" });
    expect([fourth.status, fourth.json.error]).toEqual([402, "kauf-noetig"]);
    expect((await get(a, "/api/profile")).json.account.freeDuelsLeft).toBe(0);
  });

  it("verlangt ein Profil", async () => {
    const token = await signIn("ohneprofil@example.com");
    expect((await call("POST", "/api/duels", { kind: "zufall" }, token)).json.error).toBe("profil-fehlt");
  });
});

describe("Chat", () => {
  async function strangers(ages = ["16+", "16+"]) {
    await db.prepare("DELETE FROM duel").run();
    const [a, b] = [await player({ ageGroup: ages[0] }), await player({ ageGroup: ages[1] })];
    const { id } = await start(a, { kind: "zufall" });
    await playTurn(a, id);
    expect((await start(b, { kind: "zufall" })).id).toBe(id);
    return { a, b, id };
  }
  const say = (who: Player, id: string, body: unknown) => post(who, `/api/duels/${id}/messages`, body);

  it("ist unter Freunden sofort offen und zeigt Ungelesenes", async () => {
    const [a, b] = [await player(), await player()];
    const id = await friends(a, b);
    expect((await say(a, id, { text: "Hallo, viel Spaß!" })).status).toBe(200);
    expect((await get(b, "/api/duels")).json.duels[0].unread).toBe(1);
    expect((await get(b, `/api/duels/${id}/messages`)).json.messages).toMatchObject([{ mine: false, text: "Hallo, viel Spaß!" }]);
    expect((await get(b, "/api/duels")).json.duels[0].unread).toBe(0);
  });

  it("braucht bei Zufallsgegnern beide Zustimmungen", async () => {
    const { a, b, id } = await strangers();
    expect((await say(a, id, { quick: "viel-glueck" })).status).toBe(200);
    await post(a, `/api/duels/${id}/chat`, { allow: true });
    expect((await say(a, id, { text: "Hallo" })).status).toBe(403);
    await post(b, `/api/duels/${id}/chat`, { allow: true });
    expect((await say(a, id, { text: "Hallo" })).status).toBe(200);
    await post(b, `/api/duels/${id}/chat`, { allow: false });
    expect((await say(a, id, { text: "Hallo?" })).status).toBe(403);
  });

  it("bleibt unter 16 mit Zufallsgegnern bei Kurznachrichten", async () => {
    const { a, b, id } = await strangers(["16+", "13-15"]);
    expect((await post(a, `/api/duels/${id}/chat`, { allow: true })).status).toBe(403);
    expect((await say(b, id, { text: "Hallo" })).status).toBe(403);
    expect((await say(b, id, { quick: "knapp" })).status).toBe(200);
  });

  it("filtert Beleidigungen und Kontaktdaten", async () => {
    const [a, b] = [await player(), await player()];
    const id = await friends(a, b);
    for (const text of ["Du Arschloch", "d u  W i x x e r", "H.u.r.e.n.s.0.h.n", "arschlooooch"]) {
      expect((await say(a, id, { text })).json.error, text).toBe("beleidigend");
    }
    for (const text of ["komm auf www.x.de", "ruf an 0170 1234567", "ich@example.com"]) {
      expect((await say(a, id, { text })).json.error, text).toBe("kontaktdaten");
    }
    for (const text of ["Die Mongolei liegt in Asien.", "1989 oder 1990?", "Das war knapp. Echt gut!"]) {
      expect((await say(a, id, { text })).status, text).toBe(200);
    }
    expect((await call("PUT", "/api/profile", { ...profile, nickname: "Hurensohn 1" }, a.token)).status).toBe(422);
  });

  it("lässt nur über Fragen sprechen, die beide kennen", async () => {
    const [a, b] = [await player(), await player()];
    const id = await friends(a, b);
    const questionId = (await playTurn(a, id)).rounds[0].turns[0].questionId;
    expect((await say(a, id, { text: "Schwer!", questionId })).json.error).toBe("frage-offen");
    await playTurn(b, id);
    expect((await say(a, id, { text: "Schwer!", questionId })).status).toBe(200);
  });

  it("endet beim Blockieren und beim Abschalten", async () => {
    const [a, b] = [await player(), await player()];
    const id = await friends(a, b);
    await call("PUT", "/api/settings", { chatEnabled: false }, b.token);
    expect((await say(a, id, { text: "Hallo" })).status).toBe(403);
    await call("PUT", "/api/settings", { chatEnabled: true }, b.token);
    expect((await say(a, id, { text: "Hallo" })).status).toBe(200);
    await post(b, `/api/duels/${id}/block`);
    expect((await say(a, id, { text: "Hallo" })).status).toBe(403);
    await call("DELETE", "/api/blocks", undefined, b.token);
    expect((await say(a, id, { text: "Hallo" })).status).toBe(200);
  });

  it("schickt Meldungen an den Betreiber, der über den Link sperren kann", async () => {
    const [a, b] = [await player(), await player()];
    const id = await friends(a, b);
    await say(a, id, { text: "<b>Blöde Nachricht</b>" });
    const messageId = (await get(b, `/api/duels/${id}/messages`)).json.messages[0].id;
    expect((await post(b, `/api/duels/${id}/report`, { messageId, reason: "beleidigung" })).status).toBe(200);
    const mail = mails.findLast((m) => m.to[0] === "hilfe@example.com")!;
    const link = new URL(mail.text.match(/http\S+/)![0]);
    const open = (init?: RequestInit) => app.fetch(new Request(link, init), env as never, createExecutionContext());
    const body = await (await open()).text();
    expect(body).toContain("&lt;b&gt;Blöde Nachricht&lt;/b&gt;");
    expect((await get(b, `/api/duels/${id}/messages`)).json.messages).toHaveLength(1);
    const act = { method: "POST", body: new URLSearchParams({ aktion: "chat" }) };
    expect((await open(act)).status).toBe(200);
    expect((await get(b, `/api/duels/${id}/messages`)).json.messages).toHaveLength(0);
    expect((await say(a, id, { text: "Hallo" })).status).toBe(403);
    link.searchParams.set("s", "falsch");
    expect((await open(act)).status).toBe(403);
  });
});

describe("Konto und Betrieb", () => {
  it("lässt beim Löschen den Gegner gewinnen und nimmt alle Nachrichten mit", async () => {
    const [a, b] = [await player(), await player()];
    const id = await friends(a, b);
    await post(a, `/api/duels/${id}/messages`, { text: "Tschüss" });
    expect((await call("POST", "/api/auth/delete-user", {}, a.token)).status).toBe(200);
    expect((await get(b, `/api/duels/${id}`)).json).toMatchObject({ result: "sieg", endReason: "konto", opponent: null });
    expect((await get(b, `/api/duels/${id}/messages`)).json.messages).toEqual([]);
  });

  it("löscht Nachrichten 30 Tage nach dem Duell", async () => {
    const [a, b] = [await player(), await player()];
    const id = await friends(a, b);
    await post(a, `/api/duels/${id}/messages`, { text: "Alt" });
    await post(a, `/api/duels/${id}/resign`);
    const run = (days: number) =>
      app.scheduled(createScheduledController({ scheduledTime: Date.now() + days * 24 * 60 * 60 * 1000, cron: "17 * * * *" }), env as never);
    const left = () => db.prepare("SELECT count(*) n FROM message WHERE duel_id = ?").bind(id).first("n");
    await run(29);
    expect(await left()).toBe(1);
    await run(31);
    expect(await left()).toBe(0);
  });

  it("gibt dem Prüfkonto einen festen Code und einen offen benannten Testgegner", async () => {
    const email = "pruefung@quizkrake.invalid";
    await call("POST", "/api/auth/email-otp/send-verification-otp", { email, type: "sign-in" });
    expect(mails).toHaveLength(0);
    const { token } = await call("POST", "/api/auth/sign-in/email-otp", { email, otp: "428193" });
    const tester = { token: token!, email, name: "Prüfung" };
    await call("PUT", "/api/profile", { ...profile, nickname: "Prüfung" }, token!);
    const { id, opponent } = await start(tester, { kind: "test" });
    expect(opponent.nickname).toBe("Testgegner Computer");
    expect(await playTurn(tester, id)).toMatchObject({ state: "beendet", myScore: 15 });
    await post(tester, `/api/duels/${id}/chat`, { allow: true });
    expect((await post(tester, `/api/duels/${id}/messages`, { text: "Hallo" })).status).toBe(200);
    expect((await get(tester, `/api/duels/${id}/messages`)).json.messages).toHaveLength(2);
    expect((await get(tester, "/api/profile")).json.account.freeDuelsLeft).toBe(3);
    const other = await player();
    expect((await post(other, "/api/duels", { kind: "test" })).status).toBe(403);
  });

  it("zeigt die Pflichtseiten mit Kontakt", async () => {
    for (const path of ["/hilfe", "/regeln", "/datenschutz", "/impressum"]) {
      const response = await app.fetch(new Request(`http://localhost${path}`), env as never, createExecutionContext());
      expect(response.status).toBe(200);
      expect(await response.text()).toContain("hilfe@example.com");
    }
  });
});
