import { afterEach, describe, expect, it } from "vitest";
import app from "../src/index.ts";
import { languages, type Language } from "../src/language.ts";
import { loadTexts } from "../src/questions.ts";
import { env } from "cloudflare:test";
import { call, changeAddress, codeFor, db, mails, requestCode, setLanguage } from "./helpers.ts";
import { friends, get, player, playTurn, post, start, type Player } from "./play.ts";

afterEach(() => setLanguage(undefined));

/** Meldet einen Spieler an, dessen App diese Sprache hat. */
async function speaker(language: Language, anyLanguage = false): Promise<Player> {
  setLanguage(language);
  const who = await player();
  expect((await call("PUT", "/api/settings", { language, anyLanguage }, who.token)).status).toBe(200);
  return who;
}

describe("Sprachen", () => {
  it.each(languages.filter((language) => language !== "de"))("stellt Fragen auf %s und wertet die Antworten", async (language) => {
    const [german, other] = [await speaker("de"), await speaker(language)];
    setLanguage("de");
    const id = await friends(german, other);
    await playTurn(german, id);
    setLanguage(language);
    // `playTurn` vergleicht jede Frage und jedes Ergebnis mit der Übersetzung.
    await playTurn(other, id);
    setLanguage("de");
    expect((await playTurn(german, id, false)).step).toBe("warten");
  });

  it("wertet eine Antwort auch nach einem Wechsel der Sprache", async () => {
    const [a, b] = [await speaker("en"), await speaker("en")];
    const id = await friends(a, b);
    const { options } = (await get(a, `/api/duels/${id}`)).json;
    await post(a, `/api/duels/${id}/category`, { category: options[0] });
    const { question } = (await post(a, `/api/duels/${id}/question`)).json;
    setLanguage("ar");
    const answer = (await loadTexts([question.id], "en")).localized(question.id).correctAnswer;
    expect((await post(a, `/api/duels/${id}/answer`, { questionId: question.id, answer })).json.correct).toBe(true);
  });

  it("lost zuerst Gegner mit derselben Sprache zu", async () => {
    await db.prepare("UPDATE duel SET state = 'abgebrochen' WHERE state = 'sucht'").run();
    const waiting = async (language: Language, anyLanguage = false) => {
      const who = await speaker(language, anyLanguage);
      const { id } = await start(who, { kind: "zufall" });
      await playTurn(who, id);
      return id;
    };
    const [spanish, open, turkish] = [await waiting("es"), await waiting("en", true), await waiting("tr")];
    expect((await start(await speaker("tr"), { kind: "zufall" })).id).toBe(turkish);
    expect([spanish, open]).not.toContain((await start(await speaker("de"), { kind: "zufall" })).id);
    expect((await start(await speaker("ar", true), { kind: "zufall" })).id).toBe(open);
  });

  it("nimmt arabische Namen an und filtert Beleidigungen", async () => {
    setLanguage("ar");
    const who = await player({ nickname: "أخطبوط ذكي" });
    expect((await get(who, "/api/profile")).json.profile.nickname).toBe("أخطبوط ذكي");
    const [a, b] = [await speaker("es"), await speaker("es")];
    const id = await friends(a, b);
    expect((await post(a, `/api/duels/${id}/messages`, { text: "Hola, suerte" })).status).toBe(200);
    expect((await post(a, `/api/duels/${id}/messages`, { text: "puta" })).status).toBe(422);
  });

  it("schreibt E-Mails in der Sprache der App", async () => {
    const texts = new Set<string>();
    for (const language of languages) {
      setLanguage(language);
      changeAddress();
      await requestCode(`post-${language}@example.com`);
      expect(codeFor(`post-${language}@example.com`)).toMatch(/^\d{6}$/);
      texts.add(mails.at(-1)!.subject.replace(/\d+/g, ""));
    }
    expect(texts.size).toBe(languages.length);
  });

  it("zeigt die Pflichtseiten in jeder Sprache", async () => {
    for (const language of languages) {
      for (const path of ["/hilfe", "/regeln", "/datenschutz", "/impressum", "/nutzungsbedingungen"]) {
        const page = await app.fetch(new Request(`http://localhost:8787${path}?lang=${language}`), env as never);
        const html = await page.text();
        expect([page.status, html.includes(`lang="${language}"`), html.includes('dir="rtl"')]).toEqual([200, true, language === "ar"]);
      }
    }
  });
});
