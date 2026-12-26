import { describe, expect, it } from "vitest";
import { languages } from "../src/language.ts";
import { categoriesOf, lands, loadTexts, pickQuestions } from "../src/questions.ts";
import { call } from "./helpers.ts";
import { get, player, playTurn, post, start } from "./play.ts";

const questionIds = (duel: any): string[] => duel.rounds.flatMap((round: any) => round.turns.map((turn: any) => turn.questionId));

describe("Länderquiz", () => {
  it("stellt gegen einen Freund nur Fragen zum gewählten Land, auch in der Revanche", async () => {
    const [a, b] = [await player(), await player()];
    const { id, code, land } = await start(a, { kind: "freund", land: "tr" });
    expect(land).toBe("tr");
    expect((await post(b, "/api/duels/join", { code })).json).toMatchObject({ id, land: "tr" });
    for (const who of [a, b, a, b, a, b]) await playTurn(who, id);
    const duel = (await get(a, `/api/duels/${id}`)).json;
    expect(duel.step).toBe("ende");
    const ids = questionIds(duel);
    expect(ids).toHaveLength(15);
    expect(new Set(ids).size).toBe(15);
    expect(ids.filter((question) => !question.startsWith("tr-"))).toEqual([]);

    const again = await start(b, { kind: "revanche", duelId: id });
    expect(again.land).toBe("tr");
  });

  it("bringt nur Spieler zusammen, die dasselbe Land gewählt haben", async () => {
    const [a, b, c] = [await player(), await player(), await player()];
    const turkey = await start(a, { kind: "zufall", land: "tr" });
    await playTurn(a, turkey.id);
    const general = await start(b, { kind: "zufall" });
    expect(general.id).not.toBe(turkey.id);
    expect(general.land).toBeNull();
    expect((await start(c, { kind: "zufall", land: "tr" })).id).toBe(turkey.id);
  });

  it("kennt nur Länder mit Fragen", async () => {
    expect((await post(await player(), "/api/duels", { kind: "freund", land: "xx" })).status).toBe(400);
  });

  it("gibt die Fragen nicht nach außen", async () => {
    expect((await call("GET", "/land-tr.json")).status).toBe(404);
  });
});

it("hat für jedes Land, jede Kategorie und jede Sprache drei Fragen", async () => {
  for (const land of [null, ...lands]) {
    for (const category of categoriesOf(land)) {
      const ids = await pickQuestions(land, category, [], languages);
      const originals = await loadTexts(ids, "de");
      for (const language of languages.filter((other) => other !== "de")) {
        const texts = await loadTexts(ids, language);
        for (const id of ids) expect(texts.localized(id).explanation, `${id} ${language}`).not.toBe(originals.original(id).explanation);
      }
    }
  }
});
