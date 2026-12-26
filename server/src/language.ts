/** Sprachen der App. Neue brauchen Texte in `texts.ts` und `pages/` und Fragen in QuizCore. */
export const languages = ["de", "en", "es", "tr", "ar"] as const;
export type Language = (typeof languages)[number];

const isLanguage = (code: string): code is Language => (languages as readonly string[]).includes(code);

/** Ältere Apps schicken keine Sprache mit, sie können nur Deutsch. */
export const appLanguage = (header: string | undefined): Language => (header && isLanguage(header) ? header : "de");

/** Für Webseiten: erst der Link aus der App, dann der Browser. Wer nichts davon spricht, bekommt Englisch. */
export function pageLanguage(query: string | undefined, accepted: string | undefined): Language {
  const wishes = [query ?? "", ...(accepted ?? "de").split(",")].map((part) => part.trim().slice(0, 2).toLowerCase());
  return wishes.find(isLanguage) ?? "en";
}

export async function loadLanguage(db: D1Database, userId: string): Promise<Language> {
  return appLanguage((await db.prepare("SELECT language FROM settings WHERE user_id = ?").bind(userId).first<string>("language")) ?? undefined);
}
