import { expect, it } from "vitest";
import { languages } from "../src/language.ts";
import { dailyQuestions } from "../src/questions.ts";
import { call } from "./helpers.ts";

const dayFrom = (offset: number) => new Date(Date.now() + offset * 86_400_000).toISOString().slice(0, 10);

it("liefert ohne Konto fünf Fragen aus fünf Kategorien", async () => {
  const response = await call("GET", `/api/tagesquiz?tag=${dayFrom(0)}`);
  expect(response.status).toBe(200);
  const { questions } = response.json as { questions: any[] };
  expect(questions).toHaveLength(5);
  expect(new Set(questions.map((question) => question.category)).size).toBe(5);
  for (const question of questions) expect(new Set([question.correctAnswer, ...question.wrongAnswers]).size).toBe(4);
});

it("verrät die Fragen von übermorgen nicht", async () => {
  for (const day of [dayFrom(2), dayFrom(-2), "morgen", ""]) {
    expect((await call("GET", `/api/tagesquiz?tag=${day}`)).status).toBe(400);
  }
  for (const day of [dayFrom(1), dayFrom(-1)]) expect((await call("GET", `/api/tagesquiz?tag=${day}`)).status).toBe(200);
});

it("stellt allen dieselben Fragen, in jeder Sprache", async () => {
  const german = await dailyQuestions("2026-12-25", "de");
  for (const language of languages) {
    const questions = await dailyQuestions("2026-12-25", language);
    expect(questions.map(({ id }) => id)).toEqual(german.map(({ id }) => id));
    if (language !== "de") expect(questions[0]!.text).not.toBe(german[0]!.text);
  }
});

it("wiederholt zwei Wochen lang keine Frage", async () => {
  const ids: string[] = [];
  for (let day = 0; day < 14; day++) {
    const date = new Date(Date.parse("2027-01-01") + day * 86_400_000).toISOString().slice(0, 10);
    ids.push(...(await dailyQuestions(date, "de")).map(({ id }) => id));
  }
  expect(new Set(ids).size).toBe(ids.length);
});
