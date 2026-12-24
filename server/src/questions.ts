import all from "../../QuizCore/Sources/QuizCore/Resources/testfragen.json";
import type { Profile } from "./profile.ts";

export interface Question {
  id: string;
  category: string;
  difficulty: string;
  text: string;
  correctAnswer: string;
  wrongAnswers: string[];
  explanation: string;
}

export const categories = [
  "geschichte", "erdkunde", "natur", "wissenschaft", "sport", "filmMusik", "kunstLiteratur", "alltag",
] as const;
export type Category = (typeof categories)[number];

const questions: Question[] = all;
const byId = new Map(questions.map((question) => [question.id, question]));

export function question(id: string): Question {
  const found = byId.get(id);
  if (!found) throw new Error(`Unbekannte Frage: ${id}`);
  return found;
}

export const isQuestion = (id: string) => byId.has(id);

export function shuffled<T>(list: readonly T[]): T[] {
  const copy = [...list];
  for (let i = copy.length - 1; i > 0; i--) {
    const j = crypto.getRandomValues(new Uint32Array(1))[0]! % (i + 1);
    [copy[i], copy[j]] = [copy[j]!, copy[i]!];
  }
  return copy;
}

/** Eine leichte, eine mittlere und eine schwere Frage. Ungesehene kommen zuerst. */
export function pickQuestions(category: Category, seen: Set<string>): string[] {
  return ["leicht", "mittel", "schwer"].map((difficulty) => {
    const pool = shuffled(questions.filter((q) => q.category === category && q.difficulty === difficulty));
    const pick = pool.find((q) => !seen.has(q.id)) ?? pool[0];
    if (!pick) throw new Error(`Keine Frage für ${category}, ${difficulty}`);
    return pick.id;
  });
}

const homeCategories: Partial<Record<Profile["job"], Category>> = {
  "handwerk": "alltag", "technik-it": "wissenschaft", "gesundheit": "wissenschaft", "bildung": "kunstLiteratur",
  "gastronomie": "alltag", "handel": "alltag", "buero-recht": "geschichte", "kreativ-medien": "filmMusik",
  "verkehr-logistik": "erdkunde", "oeffentlicher-dienst": "geschichte", "landwirtschaft": "natur",
  "schule-studium": "wissenschaft",
};

/** Kategorie der Heimspiel-Runde. Ohne Freigabe des Berufs gibt es keine, denn sie würde ihn verraten. */
export const homeCategory = (profile: Profile): Category | undefined =>
  profile.shareJob ? homeCategories[profile.job] : undefined;
