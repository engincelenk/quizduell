import { createExecutionContext, createScheduledController, env } from "cloudflare:test";
import { beforeEach, describe, expect, it } from "vitest";
import app from "../src/index.ts";
import { loadTexts } from "../src/questions.ts";
import { saveSwitches } from "../src/switches.ts";
import { call, changeAddress, codeFor, db, mails, profile, requestCode, setBuild, signIn } from "./helpers.ts";
import { friends, get, player, playTurn, post, start, type Player } from "./play.ts";

const freeLeft = async (who: Player) => (await get(who, "/api/profile")).json.account.freeDuelsLeft;
const buy = async (who: Player) => {
  const user = await db.prepare(`SELECT id FROM "user" WHERE email = ?`).bind(who.email).first<string>("id");
  await db.prepare("INSERT INTO purchase (transaction_id, user_id, environment, created_at) VALUES (?, ?, 'Sandbox', 0)").bind(who.email, user).run();
};
const run = (hours: number) =>
  app.scheduled(createScheduledController({ scheduledTime: Date.now() + hours * 60 * 60 * 1000, cron: "17 * * * *" }), env as never);

describe("Revanche", () => {
  async function finished() {
    const [a, b] = [await player(), await player()];
    const id = await friends(a, b);
    await post(b, `/api/duels/${id}/resign`);
    return { a, b, id };
  }

  it("zählt für den Herausgeforderten erst, wenn er mitspielt, und läuft nur einmal", async () => {
    const { a, b, id } = await finished();
    const again = await start(a, { kind: "revanche", duelId: id });
    expect(await start(a, { kind: "revanche", duelId: id })).toMatchObject({ id: again.id });
    expect(await start(b, { kind: "revanche", duelId: id })).toMatchObject({ id: again.id, isInvitation: true });
    await playTurn(a, again.id);
    expect([await freeLeft(a), await freeLeft(b)]).toEqual([1, 2]);
    await playTurn(b, again.id);
    expect(await freeLeft(b)).toBe(1);
  });

  it("verliert niemand, der sie ablehnt oder liegen lässt", async () => {
    const { a, b, id } = await finished();
    const first = await start(a, { kind: "revanche", duelId: id });
    await playTurn(a, first.id);
    expect((await post(b, `/api/duels/${first.id}/resign`)).json).toMatchObject({ state: "abgebrochen", result: null, endReason: "aufgabe" });
    const second = await start(a, { kind: "revanche", duelId: id });
    await playTurn(a, second.id);
    await db.prepare("UPDATE duel SET deadline = 1 WHERE id = ?").bind(second.id).run();
    expect((await get(b, `/api/duels/${second.id}`)).json).toMatchObject({ state: "abgebrochen", result: null, endReason: "frist" });
    expect(await freeLeft(b)).toBe(2);
  });

  it("braucht zum Annehmen ein freies Duell", async () => {
    const { a, b, id } = await finished();
    for (let i = 0; i < 2; i++) await start(b, { kind: "freund" });
    const again = await start(a, { kind: "revanche", duelId: id });
    await playTurn(a, again.id);
    expect((await post(b, `/api/duels/${again.id}/question`)).status).toBe(402);
    await buy(b);
    expect((await post(b, `/api/duels/${again.id}/question`)).status).toBe(200);
  });
});

describe("Schutz vor Missbrauch", () => {
  it("hält die Grenzen auch bei gleichzeitigen Anfragen", async () => {
    const a = await player();
    await Promise.all(Array.from({ length: 12 }, () => post(a, "/api/duels", { kind: "freund" })));
    expect((await get(a, "/api/duels")).json.duels).toHaveLength(3);
    await buy(a);
    await Promise.all(Array.from({ length: 12 }, () => post(a, "/api/duels", { kind: "freund" })));
    expect((await get(a, "/api/duels")).json.duels).toHaveLength(10);
    expect((await post(a, "/api/duels", { kind: "freund" })).json.error).toBe("zu-viele-duelle");
  });

  it("schickt an eine Adresse höchstens drei Codes in 15 Minuten", async () => {
    for (let i = 0; i < 4; i++) {
      changeAddress();
      expect((await requestCode("Opfer@example.com")).status).toBe(i < 3 ? 200 : 429);
    }
    expect(JSON.stringify((await db.prepare("SELECT * FROM mail_log").all()).results)).not.toContain("pfer");
  });

  it("lässt am Tag Mails für Meldungen übrig", async () => {
    Object.assign(env, { DAILY_LOGIN_MAILS: "1" });
    try {
      await requestCode("erste@example.com");
      const second = await requestCode("zweite@example.com");
      expect([second.status, second.json.error]).toEqual([503, "mail-grenze"]);
    } finally {
      delete (env as any).DAILY_LOGIN_MAILS;
    }
  });

  it("öffnet nur die Wege der Anmeldung, die die App braucht", async () => {
    for (const path of ["sign-up/email", "email-otp/verify-email", "update-user", "change-email", "request-password-reset"]) {
      expect((await call("POST", `/api/auth/${path}`, {})).status, path).toBe(404);
    }
    expect((await call("GET", "/api/auth/ok")).status).toBe(404);
  });

  it("bremst das Durchprobieren von Codes und zu viele Anfragen", async () => {
    const a = await player();
    const states = [];
    for (let i = 0; i < 12; i++) states.push((await post(a, "/api/duels/join", { code: "AAAAAA" })).status);
    expect(states).toEqual([...Array(10).fill(404), 429, 429]);
  });

  it("prüft Spielernamen", async () => {
    const token = await signIn("namen@example.com");
    const named = async (nickname: string) => (await call("PUT", "/api/profile", { ...profile, nickname }, token)).json.error;
    expect(await named("Quizkrake Support")).toBe("name-vergeben");
    expect(await named("0170 1234567")).toBe("kontaktdaten");
    expect(await named("anna.xyz")).toBe("kontaktdaten");
    expect(await named("Ѕuреrheld")).toBe("name-zeichen");
    expect(await named("Ｈｕｒｅｎｓｏｈｎ")).toBe("beleidigend");
    expect(await named("Jörg Şahin-Łuk")).toBeUndefined();
  });

  it("erkennt getarnte Links im Chat", async () => {
    const [a, b] = [await player(), await player()];
    const id = await friends(a, b);
    for (const text of ["evil.xyz/abc", "ｗｗｗ.x.de", "ww\u200bw.x.de", "schau auf böse.irgendwas/abc oder evil.irgendwas/abc"]) {
      expect((await post(a, `/api/duels/${id}/messages`, { text })).json.error, text).toBe("kontaktdaten");
    }
    expect((await post(a, `/api/duels/${id}/messages`, { text: "Ich z.B. mag 3/4 Takt. Und du?" })).status).toBe(200);
  });
});

describe("Jugendschutz", () => {
  it("speichert unter 16 weder Beruf noch Geschlecht und lässt das Alter nicht hochsetzen", async () => {
    const token = await signIn("teen@example.com");
    const teen = { ...profile, ageGroup: "13-15", shareGender: true };
    expect((await call("PUT", "/api/profile", teen, token)).json.profile).toMatchObject({ job: "keine-angabe", gender: "keine-angabe", shareGender: false });
    expect((await call("PUT", "/api/profile", profile, token)).json.error).toBe("alter-gesperrt");
    expect((await call("PUT", "/api/profile", { ...teen, nickname: "Neuer Name" }, token)).status).toBe(200);
  });

  it("merkt sich Zustimmungen mit Fassung und Zeitpunkt", async () => {
    const a = await player();
    await call("PUT", "/api/settings", { terms: "2026-12-25" }, a.token);
    await call("PUT", "/api/settings", { favorites: ["sport"] }, a.token);
    const row = await db.prepare(`SELECT s.*, p.consent_at FROM settings s JOIN profile p USING (user_id) JOIN "user" u ON u.id = user_id WHERE u.email = ?`).bind(a.email).first<any>();
    expect(row).toMatchObject({ terms_version: "2026-12-25", favorites: '["sport"]' });
    expect(row.terms_at).toBeGreaterThan(0);
    expect(row.consent_at).toBeGreaterThan(0);
  });
});

describe("Moderation", () => {
  const open = (link: URL | string, init?: RequestInit) => app.fetch(new Request(link, init), env as never, createExecutionContext());
  const decide = (link: string, aktion: string) => open(link, { method: "POST", body: new URLSearchParams({ aktion }) });

  async function reported() {
    const [a, b] = [await player(), await player()];
    const id = await friends(a, b);
    await post(b, `/api/duels/${id}/report`, { reason: "sonstiges", note: "Der Name ist gemein" });
    const text = mails.findLast((mail) => mail.to[0] === "hilfe@example.com")!.text;
    expect(text).toContain("Der Name ist gemein");
    const [single, overview] = text.match(/http\S+/g)!;
    return { a, b, id, single: single!, overview: overview! };
  }

  it("sperrt über das Löschen des Kontos hinaus, erklärt sich und hebt wieder auf", async () => {
    const { a, b, single } = await reported();
    await decide(single, "alles");
    await new Promise((done) => setTimeout(done, 300));
    expect(mails.findLast((mail) => mail.to[0] === a.email)!.text).toContain("gesperrt");
    expect(mails.findLast((mail) => mail.to[0] === b.email)!.subject).toBe("Deine Meldung bei Quizkrake");
    await decide(single, "chat");
    expect((await post(a, "/api/duels", { kind: "freund" })).json.error).toBe("gesperrt");
    await call("POST", "/api/auth/delete-user", {}, a.token);
    const token = await signIn(a.email);
    await call("PUT", "/api/profile", { ...profile, nickname: a.name }, token);
    expect((await call("POST", "/api/duels", { kind: "freund" }, token)).json.error).toBe("gesperrt");
  });

  it("hebt Sperren auf und setzt Namen zurück", async () => {
    const { a, single } = await reported();
    await decide(single, "alles");
    await decide(single, "aufheben");
    expect((await post(a, "/api/duels", { kind: "freund" })).status).toBe(200);
    await decide(single, "name");
    expect((await get(a, "/api/profile")).json.profile.nickname).toMatch(/^Krakenfreund \d+$/);
  });

  it("nimmt Meldungen zu Fragen ohne Konto an und sagt später, was daraus wurde", async () => {
    const send = (questionId: string) => call("POST", "/api/fragen/melden", { questionId });
    const states = async (ids: string[]) => (await call("POST", "/api/fragen/meldungen", { ids })).json.reports;
    const { id } = (await send("sport-leicht-1")).json;
    await new Promise((done) => setTimeout(done, 300));
    const mail = mails.findLast((one) => one.text.includes("sport-leicht-1"))!;
    expect((await send("sport-leicht-1")).json.id).toBe(id);
    const second = (await send("tr-1")).json.id;
    expect(second).not.toBe(id);
    expect(mails.some((one) => one.text.includes("Frage tr-1,"))).toBe(false);
    expect(await states([id])).toEqual([{ id, state: "offen" }]);
    await decide(mail.text.match(/http\S+/)![0], "korrigiert");
    expect(await states([id])).toEqual([{ id, state: "korrigiert" }]);
    expect((await send("gibt-es-nicht")).status).toBe(404);

    // Meldungen von Spielern gehen niemanden etwas an.
    await reported();
    const other = await db.prepare("SELECT id FROM report WHERE question_id IS NULL").first<string>("id");
    expect(await states([other!])).toEqual([]);
  });

  it("zeigt offene Meldungen und schaltet Funktionen ab", async () => {
    const { a, b, id, overview } = await reported();
    expect(await (await open(overview)).text()).toContain(a.name);
    try {
      const form = new URLSearchParams({ "duelle": "on", "freitext-zufall": "on", "hinweis": "Heute Wartung", "min-build": "7" });
      expect((await open(overview, { method: "POST", body: form, redirect: "manual" })).status).toBe(303);
      expect((await get(b, "/api/profile")).json.account.notice).toBe("Heute Wartung");
      expect((await post(b, `/api/duels/${id}/messages`, { text: "Hallo" })).status).toBe(403);
      setBuild("6");
      expect((await get(b, "/api/profile")).json.error).toBe("update-noetig");
      setBuild("7");
      expect((await get(b, "/api/profile")).status).toBe(200);
    } finally {
      setBuild(undefined);
      await saveSwitches(db, { "chat": "an", "hinweis": "", "min-build": "0" });
    }
    const late = new URL(overview);
    late.searchParams.set("bis", String(Date.now() + 60 * 24 * 60 * 60 * 1000));
    expect((await open(late)).status).toBe(403);
  });
});

describe("Betrieb", () => {
  it("übersteht entfernte Fragen und meldet zu späte Antworten", async () => {
    const a = await player();
    const { id, options } = await start(a, { kind: "freund" });
    await post(a, `/api/duels/${id}/category`, { category: options[0] });
    const { question: shown } = (await post(a, `/api/duels/${id}/question`)).json;
    await db.prepare("UPDATE duel_answer SET shown_at = shown_at - 30000 WHERE duel_id = ?").bind(id).run();
    const late = await post(a, `/api/duels/${id}/answer`, { questionId: shown.id, answer: (await loadTexts([shown.id], "de")).original(shown.id).correctAnswer });
    expect(late.json).toMatchObject({ correct: false, late: true });
    await db.prepare("UPDATE duel_round SET questions = '[\"weg-1\",\"weg-2\",\"weg-3\"]' WHERE duel_id = ?").bind(id).run();
    expect((await get(a, "/api/duels")).status).toBe(200);
  });

  it("räumt Abgelaufenes weg", async () => {
    await requestCode("alt@example.com");
    codeFor("alt@example.com");
    await signIn("sitzung@example.com");
    const count = (table: string) => db.prepare(`SELECT count(*) n FROM ${table}`).first<number>("n");
    await run(24 * 70);
    expect([await count("mail_log"), await count("session"), await count("verification")]).toEqual([0, 0, 0]);
  });

  it("setzt das Prüfkonto bei jeder Anmeldung zurück", async () => {
    const email = "pruefung@quizkrake.invalid";
    const enter = async () => {
      changeAddress();
      await requestCode(email);
      return (await call("POST", "/api/auth/sign-in/email-otp", { email, otp: "428193" })).token!;
    };
    const token = await enter();
    await call("PUT", "/api/profile", { ...profile, nickname: "Prüfer" }, token);
    const { id } = (await call("POST", "/api/duels", { kind: "test" }, token)).json;
    await call("POST", `/api/duels/${id}/block`, {}, token);
    const again = await enter();
    expect((await call("GET", "/api/duels", undefined, again)).json.duels).toEqual([]);
    expect(await db.prepare("SELECT count(*) n FROM block").first("n")).toBe(0);
  });
});
