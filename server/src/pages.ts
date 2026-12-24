import { Hono } from "hono";
import { html, raw } from "hono/html";
import type { Env } from "./env.ts";

type Html = ReturnType<typeof html>;

const css = `
  :root { color-scheme: dark }
  body { margin: 0; background: #081733; color: #fff; font: 17px/1.55 ui-rounded, system-ui, sans-serif }
  main { max-width: 42rem; margin: auto; padding: 1.5rem 1.25rem 4rem }
  h1 { font-size: 1.8rem; line-height: 1.2 } h2 { font-size: 1.2rem; margin-top: 2rem }
  a { color: #ff9a8a } blockquote { margin: 1rem 0; padding: 1rem; background: #ffffff1a; border-radius: 1rem; overflow-wrap: anywhere }
  button { display: block; width: 100%; margin: .75rem 0; padding: 1rem; border: 0; border-radius: 1rem; background: #ff7a66; color: #081733; font: inherit; font-weight: 700 }
  address { font-style: normal; white-space: pre-line }`;

export const page = (title: string, body: Html) => html`<!doctype html>
<html lang="de"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>${title} · Quizkrake</title><style>${raw(css)}</style></head><body><main><h1>${title}</h1>${body}</main></body></html>`;

const mailLink = (env: Env) =>
  env.CONTACT_EMAIL ? html`<a href="mailto:${env.CONTACT_EMAIL}">${env.CONTACT_EMAIL}</a>` : html`(Adresse folgt)`;
const operator = (env: Env) => html`<address>${env.OPERATOR ?? "(Angaben folgen)"}</address><p>E-Mail: ${mailLink(env)}</p>`;

export const pages = new Hono<{ Bindings: Env }>();

pages.get("/", (c) => c.redirect("/hilfe"));

pages.get("/hilfe", (c) =>
  c.html(page("Hilfe", html`
    <p>Schreib uns an ${mailLink(c.env)}. Wir antworten so schnell wie möglich, bei Meldungen aus dem Chat innerhalb von 24 Stunden.</p>
    <h2>Jemand benimmt sich daneben</h2>
    <p>Öffne im Duell den Chat und tippe oben auf die drei Punkte. Dort kannst du melden und blockieren. Einzelne Nachrichten meldest du, indem du sie gedrückt hältst.</p>
    <h2>Eine Frage ist falsch</h2>
    <p>Tippe im Duell nach der Antwort auf „Frage melden“ oder schreib uns eine E-Mail.</p>
    <h2>Kauf wiederherstellen</h2>
    <p>Öffne in der App die Einstellungen und tippe auf „Kauf wiederherstellen“. Du brauchst denselben Apple-Account wie beim Kauf. Erstattungen beantragst du bei Apple unter <a href="https://reportaproblem.apple.com">reportaproblem.apple.com</a>.</p>
    <h2>Konto löschen</h2>
    <p>Öffne „Mein Konto“ und tippe auf „Konto löschen“. Das wirkt sofort.</p>
    <p><a href="/regeln">Regeln</a> · <a href="/datenschutz">Datenschutz</a> · <a href="/impressum">Impressum</a></p>`)),
);

pages.get("/impressum", (c) => c.html(page("Impressum", operator(c.env))));

pages.get("/regeln", (c) =>
  c.html(page("Regeln für das Miteinander", html`
    <p>Wer gegen Menschen spielt oder schreibt, hält sich an diese Regeln. Beleidigende Inhalte und Belästigung dulden wir nicht.</p>
    <ul>
      <li>Keine Beleidigungen, Drohungen oder Hetze</li>
      <li>Keine sexuellen Inhalte und keine Anmache, der andere nicht zugestimmt hat</li>
      <li>Keine Werbung, Links, Telefonnummern oder Adressen</li>
      <li>Keine privaten Daten anderer</li>
      <li>Kein fremder Name und kein Name, der andere verletzt</li>
    </ul>
    <h2>Was bei Verstößen passiert</h2>
    <p>Jede Nachricht und jeder Spieler lässt sich melden. Wir prüfen Meldungen innerhalb von 24 Stunden, löschen Verstöße und schließen Spieler vom Chat oder ganz von Duellen aus.</p>
    <p>Du bist nicht einverstanden mit einer Sperre? Schreib an ${mailLink(c.env)}.</p>`)),
);

pages.get("/datenschutz", (c) =>
  c.html(page("Datenschutz", html`
    <p>Stand: 24.12.2026</p>
    <h2>Verantwortlich</h2>${operator(c.env)}
    <h2>Kurz gesagt</h2>
    <p>Gegen den Kraken spielst du ohne Konto. Spielstand und Statistik bleiben dann auf deinem Gerät. Für Duelle gegen Menschen speichern wir nur, was dafür nötig ist. Es gibt keine Werbung und kein Tracking.</p>
    <h2>Was wir für Duelle speichern</h2>
    <ul>
      <li><b>Konto:</b> deine E-Mail-Adresse. Bei der Anmeldung mit Apple kann das eine von Apple erzeugte Weiterleitung sein. Dazu eine Kennung, deine Anmeldungen und deren IP-Adresse, um Missbrauch zu erkennen.</li>
      <li><b>Profil:</b> Spielername, Altersgruppe, Beruf, Geschlecht, Interessen, Lieblingsgebiete und Gegnerwunsch. Bei Beruf und Geschlecht kannst du „Keine Angabe“ wählen. Dein Gegner sieht beides nur, wenn du es freigibst.</li>
      <li><b>Duelle:</b> Fragen, Antworten, Ergebnisse und Fristen</li>
      <li><b>Chat:</b> deine Nachrichten. Lesen können sie du und dein Gegner. Wird eine Nachricht gemeldet, sehen auch wir sie.</li>
      <li><b>Mitteilungen:</b> eine Kennung deines Geräts von Apple, wenn du Mitteilungen erlaubst</li>
      <li><b>Kauf:</b> die Kaufnummer von Apple. Zahlungsdaten bekommen wir nicht.</li>
      <li><b>Meldungen und Sperren:</b> Grund, gemeldeter Inhalt und Entscheidung</li>
    </ul>
    <h2>Wozu und auf welcher Grundlage</h2>
    <p>Konto, Duelle, Chat und Kauf brauchen wir, um dir das Spiel anzubieten (Art. 6 Abs. 1 b DSGVO). Freiwillige Angaben und ihre Freigabe beruhen auf deiner Einwilligung (Art. 6 Abs. 1 a). Du kannst sie jederzeit im Profil ändern. Schutz vor Missbrauch ist unser berechtigtes Interesse (Art. 6 Abs. 1 f).</p>
    <h2>Wer uns hilft</h2>
    <ul>
      <li><b>Cloudflare</b> betreibt Server und Datenbank. Die Datenbank liegt in der EU.</li>
      <li><b>Resend</b> verschickt die E-Mails mit dem Anmeldecode.</li>
      <li><b>Apple</b> wickelt „Mit Apple anmelden“ und den Kauf ab und stellt Mitteilungen zu.</li>
    </ul>
    <p>Diese Anbieter sitzen in den USA oder haben dort Mutterfirmen. Dabei können Daten auch dort verarbeitet werden. Wir verkaufen keine Daten.</p>
    <h2>Wie lange</h2>
    <ul>
      <li>Nachrichten: bis 30 Tage nach Ende des Duells</li>
      <li>Konto, Profil und Duelle: bis du dein Konto löschst</li>
      <li>Erledigte Meldungen: etwa 6 Monate</li>
    </ul>
    <p>Wenn du dein Konto in der App löschst, löschen wir Konto, Profil, Nachrichten und Kaufzuordnung sofort. In Duellen deiner Gegner bleiben nur Antworten ohne deinen Namen.</p>
    <h2>Deine Rechte</h2>
    <p>Du kannst Auskunft, Berichtigung, Löschung, Einschränkung und Übertragung deiner Daten verlangen und der Verarbeitung widersprechen. Schreib dazu an ${mailLink(c.env)}. Du kannst dich auch bei einer Datenschutzbehörde beschweren.</p>
    <h2>Alter</h2>
    <p>Duelle gegen Menschen sind ab 13 Jahren. Die Gegnerwahl nach Geschlecht und freier Chat mit Zufallsgegnern sind ab 16.</p>`)),
);
