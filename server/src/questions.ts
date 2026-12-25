import { env } from "cloudflare:workers";
import type { Env } from "./env.ts";
import { languages, type Language } from "./language.ts";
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
  /** Sprachen ohne Übersetzung, weil die Frage nur auf Deutsch Sinn ergibt */
  missing?: string[];
}

export const categories = [
  "geschichte", "erdkunde", "natur", "wissenschaft", "sport", "filmTv", "musik", "kunstLiteratur", "alltag",
  "essen", "technik", "mythen",
] as const;
export type Category = (typeof categories)[number];

/** In einem Länderquiz fehlen Wissenschaft und Technik, dafür gäbe es nicht in jedem Land genug Fragen. */
const landCategories = categories.filter((category) => category !== "wissenschaft" && category !== "technik");
export const categoriesOf = (land: Land | null): readonly Category[] => (land ? landCategories : categories);

/** Länder und Kulturen mit eigenem Fragenkatalog. Jedes braucht `land-xx.json` und je Sprache `land-xx-yy.json` in QuizCore. */
export const lands = ["tr"] as const;
export type Land = (typeof lands)[number];

/** Länderfragen beginnen mit dem Kürzel des Landes: `tr-sport-leicht-1`. Allgemeine Fragen beginnen mit der Kategorie. */
const landOf = (id: string): Land | null => lands.find((land) => id.startsWith(`${land}-`)) ?? null;

/** Frage, richtige Antwort, drei falsche in derselben Reihenfolge wie im Deutschen, Erklärung */
type Translation = readonly [string, string, string, string, string, string];

// Alle Fragen in allen Sprachen wären zu groß für den Server. Jede Datei wird erst geladen, wenn jemand sie braucht.
const files = new Map<string, Promise<unknown>>();
const filesKept = 40;

function load<Content>(name: string): Promise<Content> {
  const file = files.get(name) ?? read(name);
  // Zuletzt benutzte Dateien stehen hinten, vorn fällt die älteste heraus.
  files.delete(name);
  files.set(name, file);
  if (files.size > filesKept) files.delete(files.keys().next().value!);
  return file as Promise<Content>;
}

async function read(name: string): Promise<unknown> {
  try {
    const response = await (env as unknown as Env).ASSETS.fetch(`https://fragen/${name}.json`);
    if (!response.ok) throw new Error(`Fragen ${name} fehlen (${response.status})`);
    return await response.json();
  } catch (error) {
    files.delete(name);
    throw error;
  }
}

const loadOriginals = async (land: Land | null): Promise<Question[]> => load(land ? `land-${land}` : "testfragen");
const loadTranslations = async (land: Land | null, language: Exclude<Language, "de">): Promise<Record<string, Translation>> =>
  load(land ? `land-${land}-${language}` : `fragen-${language}`);

const answersOf = ({ correctAnswer, wrongAnswers }: Question) => [correctAnswer, ...wrongAnswers];

/** Fragen in der Sprache eines Spielers. Gespeichert und verglichen wird immer die deutsche Fassung. */
export interface Texts {
  has(id: string): boolean;
  original(id: string): Question;
  localized(id: string): Question;
  translateAnswer(id: string, answer: string | null): string | null;
  /** Macht aus der Antwort eines Spielers die deutsche. */
  originalAnswer(id: string, answer: string): string | null;
}

/** Lädt die Texte zu diesen Fragen. */
export async function loadTexts(ids: Iterable<string>, language: Language): Promise<Texts> {
  const originals = new Map<string, Question>();
  const translations: Record<string, Translation> = {};
  const wanted = new Set(ids);
  await Promise.all([...new Set([...wanted].map(landOf))].map(async (land) => {
    const [all, translated] = await Promise.all([loadOriginals(land), language === "de" ? {} : loadTranslations(land, language)]);
    for (const question of all) if (wanted.has(question.id)) originals.set(question.id, question);
    for (const id of wanted) if (id in translated) translations[id] = (translated as Record<string, Translation>)[id]!;
  }));

  /** Eine unbekannte Frage darf keine Duell-Liste unbrauchbar machen. */
  const original = (id: string): Question =>
    originals.get(id) ?? {
      id, category: "alltag", difficulty: "leicht", text: "Diese Frage gibt es nicht mehr.",
      correctAnswer: "Richtig", wrongAnswers: ["Weiter", "Nächste", "Egal"], explanation: "Wir haben sie entfernt.",
    };
  const localized = (id: string): Question => {
    const translation = translations[id];
    if (!translation) return original(id);
    const [text, correctAnswer, one, two, three, explanation] = translation;
    return { ...original(id), text, correctAnswer, wrongAnswers: [one, two, three], explanation };
  };
  return {
    has: (id) => originals.has(id),
    original,
    localized,
    translateAnswer(id, answer) {
      const index = answer === null ? -1 : answersOf(original(id)).indexOf(answer);
      return answersOf(localized(id))[index] ?? answer;
    },
    originalAnswer: (id, answer) => answersOf(original(id))[answersOf(localized(id)).indexOf(answer)] ?? null,
  };
}

/** Die Sprache kann ein Spieler zwischen Frage und Antwort gewechselt haben. */
export async function originalAnswer(id: string, answer: string, language: Language): Promise<string> {
  for (const candidate of [language, ...languages.filter((other) => other !== language)]) {
    const found = (await loadTexts([id], candidate)).originalAnswer(id, answer);
    if (found !== null) return found;
  }
  return answer;
}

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
 * `seen` beginnt mit den zuletzt gespielten Fragen. Es kommen nur Fragen, die es in allen `spoken` Sprachen gibt.
 */
export async function pickQuestions(
  land: Land | null, category: Category, seen: string[], spoken: readonly Language[],
): Promise<string[]> {
  const questions = await loadOriginals(land);
  const age = new Map<string, number>();
  seen.forEach((id, index) => age.has(id) || age.set(id, index));
  return ["leicht", "mittel", "schwer"].map((difficulty) => {
    const pool = shuffled(questions.filter((q) =>
      q.category === category && q.difficulty === difficulty && !q.retired && !spoken.some((language) => q.missing?.includes(language))));
    const pick = pool.toSorted((one, two) => (age.get(two.id) ?? Infinity) - (age.get(one.id) ?? Infinity) || 0)[0];
    if (!pick) throw new Error(`Keine Frage für ${category}, ${difficulty}`);
    return pick.id;
  });
}

const dailyDifficulties = ["leicht", "leicht", "mittel", "mittel", "schwer"];

/**
 * Das Tagesquiz: jeden Tag fünf Fragen aus fünf Kategorien, für alle Spieler dieselben. Die Kategorien laufen reihum,
 * und erst wenn eine Kategorie durch ist, beginnt sie von vorn. `day` sieht so aus: `2026-12-25`.
 */
export async function dailyQuestions(day: string, language: Language): Promise<Question[]> {
  const questions = (await loadOriginals(null)).filter((question) => !question.retired && !question.missing);
  const first = (Date.parse(day) / 86_400_000) * dailyDifficulties.length;
  const ids = dailyDifficulties.map((difficulty, index) => {
    const category = categories[(first + index) % categories.length];
    const pool = questions.filter((question) => question.category === category && question.difficulty === difficulty);
    return pool[Math.floor((first + index) / categories.length) % pool.length]!.id;
  });
  const texts = await loadTexts(ids, language);
  return ids.map((id) => texts.localized(id));
}

const jobCategories: Partial<Record<Profile["job"], Category>> = {
  "handwerk": "alltag", "technik-it": "technik", "gesundheit": "wissenschaft", "bildung": "kunstLiteratur",
  "gastronomie": "essen", "handel": "alltag", "buero-recht": "geschichte", "kreativ-medien": "filmTv",
  "verkehr-logistik": "erdkunde", "oeffentlicher-dienst": "geschichte", "landwirtschaft": "natur",
  "schule-studium": "wissenschaft",
};

const interestCategories: Record<Profile["interests"][number], Category> = {
  "fussball": "sport", "fitness": "sport", "gaming": "technik", "kochen": "essen", "reisen": "erdkunde", "musik": "musik",
  "filme-serien": "filmTv", "buecher": "kunstLiteratur", "autos": "technik", "tiere-garten": "natur",
  "technik": "technik", "mode": "kunstLiteratur",
};

/** Mögliche Kategorien der Heimspiel-Runde: erst der Beruf, aber nur mit Freigabe, weil sie ihn verraten würde. Dann Interessen. */
export function homeCategories(profile: Profile): Category[] {
  const job = profile.shareJob ? jobCategories[profile.job] : undefined;
  return [...(job ? [job] : []), ...profile.interests.map((interest) => interestCategories[interest])];
}
