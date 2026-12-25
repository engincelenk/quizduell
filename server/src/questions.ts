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
  /** Kommt nicht mehr dran. Löschen darf man Fragen nie, alte Duelle verweisen auf sie. */
  retired?: boolean;
}

export const categories = [
  "geschichte", "erdkunde", "natur", "wissenschaft", "sport", "filmMusik", "kunstLiteratur", "alltag",
] as const;
export type Category = (typeof categories)[number];

const questions: Question[] = all;
const byId = new Map(questions.map((question) => [question.id, question]));

/** Eine unbekannte Frage darf keine Duell-Liste unbrauchbar machen. */
export const question = (id: string): Question =>
  byId.get(id) ?? {
    id, category: "alltag", difficulty: "leicht", text: "Diese Frage gibt es nicht mehr.",
    correctAnswer: "Richtig", wrongAnswers: ["Weiter", "Nächste", "Egal"], explanation: "Wir haben sie entfernt.",
  };

export const isQuestion = (id: string) => byId.has(id);

export function shuffled<T>(list: readonly T[]): T[] {
  const copy = [...list];
  for (let i = copy.length - 1; i > 0; i--) {
    const j = crypto.getRandomValues(new Uint32Array(1))[0]! % (i + 1);
    [copy[i], copy[j]] = [copy[j]!, copy[i]!];
  }
  return copy;
}

/**
 * Eine leichte, eine mittlere und eine schwere Frage. Ungesehene kommen zuerst, danach die am längsten zurückliegenden.
 * `seen` beginnt mit den zuletzt gespielten Fragen.
 */
export function pickQuestions(category: Category, seen: string[]): string[] {
  const age = new Map<string, number>();
  seen.forEach((id, index) => age.has(id) || age.set(id, index));
  return ["leicht", "mittel", "schwer"].map((difficulty) => {
    const pool = shuffled(questions.filter((q) => q.category === category && q.difficulty === difficulty && !q.retired));
    const pick = pool.toSorted((one, two) => (age.get(two.id) ?? Infinity) - (age.get(one.id) ?? Infinity) || 0)[0];
    if (!pick) throw new Error(`Keine Frage für ${category}, ${difficulty}`);
    return pick.id;
  });
}

const jobCategories: Partial<Record<Profile["job"], Category>> = {
  "handwerk": "alltag", "technik-it": "wissenschaft", "gesundheit": "wissenschaft", "bildung": "kunstLiteratur",
  "gastronomie": "alltag", "handel": "alltag", "buero-recht": "geschichte", "kreativ-medien": "filmMusik",
  "verkehr-logistik": "erdkunde", "oeffentlicher-dienst": "geschichte", "landwirtschaft": "natur",
  "schule-studium": "wissenschaft",
};

const interestCategories: Record<Profile["interests"][number], Category> = {
  "fussball": "sport", "fitness": "sport", "gaming": "wissenschaft", "kochen": "alltag", "reisen": "erdkunde", "musik": "filmMusik",
  "filme-serien": "filmMusik", "buecher": "kunstLiteratur", "autos": "wissenschaft", "tiere-garten": "natur",
  "technik": "wissenschaft", "mode": "kunstLiteratur",
};

/** Mögliche Kategorien der Heimspiel-Runde: erst der Beruf, aber nur mit Freigabe, weil sie ihn verraten würde. Dann Interessen. */
export function homeCategories(profile: Profile): Category[] {
  const job = profile.shareJob ? jobCategories[profile.job] : undefined;
  return [...(job ? [job] : []), ...profile.interests.map((interest) => interestCategories[interest])];
}
