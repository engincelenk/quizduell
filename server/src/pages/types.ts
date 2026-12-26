import type { html } from "hono/html";

export type Html = ReturnType<typeof html>;

export const pageNames = ["hilfe", "regeln", "nutzungsbedingungen", "datenschutz", "impressum"] as const;
export type PageName = (typeof pageNames)[number];

/** Kontakt und Anschrift aus der Umgebung, damit sie nicht im öffentlichen Code stehen */
interface Contact { mail: Html; operator: Html }

export type PageTexts = Record<PageName, (contact: Contact) => Html> & {
  titles: Record<PageName, string>;
  links: Record<PageName, string>;
  missing: string;
  email: string;
};
