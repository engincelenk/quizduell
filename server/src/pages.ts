import { Hono } from "hono";
import { html, raw } from "hono/html";
import type { Env } from "./env.ts";
import { languages, pageLanguage, type Language } from "./language.ts";
import { ar } from "./pages/ar.ts";
import { de } from "./pages/de.ts";
import { en } from "./pages/en.ts";
import { es } from "./pages/es.ts";
import { tr } from "./pages/tr.ts";
import { pageNames, type Html, type PageTexts } from "./pages/types.ts";

const css = `
  :root { color-scheme: dark }
  body { margin: 0; background: #081733; color: #fff; font: 17px/1.55 ui-rounded, system-ui, sans-serif }
  main { max-width: 42rem; margin: auto; padding: 1.5rem 1.25rem 4rem }
  h1 { font-size: 1.8rem; line-height: 1.2 } h2 { font-size: 1.2rem; margin-top: 2rem }
  a { color: #ff9a8a } blockquote { margin: 1rem 0; padding: 1rem; background: #ffffff1a; border-radius: 1rem; overflow-wrap: anywhere }
  button { display: block; width: 100%; margin: .75rem 0; padding: 1rem; border: 0; border-radius: 1rem; background: #ff7a66; color: #081733; font: inherit; font-weight: 700 }
  textarea, input:not([type=checkbox]) { box-sizing: border-box; width: 100%; padding: .75rem; border-radius: .75rem; border: 1px solid #ffffff80; background: #ffffff1a; color: #fff; font: inherit }
  address { font-style: normal; white-space: pre-line }`;

export const page = (title: string, body: Html, language: Language = "de") => html`<!doctype html>
<html lang="${language}" dir="${language === "ar" ? "rtl" : "ltr"}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>${title} · Quizkrake</title><style>${raw(css)}</style></head><body><main><h1>${title}</h1>${body}</main></body></html>`;

const pageTexts: Record<Language, PageTexts> = { de, en, es, tr, ar };
const languageNames: Record<Language, string> = { de: "Deutsch", en: "English", es: "Español", tr: "Türkçe", ar: "العربية" };

/** Muss zu `GameModel.currentTerms` in der App passen. Neue Fassungen bestätigen die Spieler neu. */
export const termsVersion = "2026-12-25";

export const pages = new Hono<{ Bindings: Env }>();

pages.get("/", (c) => c.redirect("/hilfe"));

for (const name of pageNames) {
  pages.get(`/${name}`, (c) => {
    const language = pageLanguage(c.req.query("lang"), c.req.header("accept-language"));
    const text = pageTexts[language];
    const { CONTACT_EMAIL, OPERATOR } = c.env;
    const mail = CONTACT_EMAIL ? html`<a dir="ltr" href="mailto:${CONTACT_EMAIL}">${CONTACT_EMAIL}</a>` : html`${text.missing}`;
    const operator = html`<address dir="auto">${OPERATOR ?? text.missing}</address><p>${text.email}: ${mail}</p>`;
    c.header("vary", "accept-language");
    return c.html(page(text.titles[name], html`
      ${text[name]({ mail, operator })}
      <p>${pageNames.map((other, index) => html`${index > 0 ? " · " : ""}<a href="/${other}?lang=${language}">${text.links[other]}</a>`)}</p>
      <p>${languages.map((other, index) => html`${index > 0 ? " · " : ""}<a lang="${other}" href="/${name}?lang=${other}">${languageNames[other]}</a>`)}</p>`, language));
  });
}
