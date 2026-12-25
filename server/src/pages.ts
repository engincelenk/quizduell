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
  textarea, input:not([type=checkbox]) { box-sizing: border-box; width: 100%; padding: .75rem; border-radius: .75rem; border: 1px solid #ffffff80; background: #ffffff1a; color: #fff; font: inherit }
  address { font-style: normal; white-space: pre-line }`;

export const page = (title: string, body: Html) => html`<!doctype html>
<html lang="de"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>${title} · Quizkrake</title><style>${raw(css)}</style></head><body><main><h1>${title}</h1>${body}</main></body></html>`;

const mailLink = (env: Env) =>
  env.CONTACT_EMAIL ? html`<a href="mailto:${env.CONTACT_EMAIL}">${env.CONTACT_EMAIL}</a>` : html`(Adresse folgt)`;
const operator = (env: Env) => html`<address>${env.OPERATOR ?? "(Angaben folgen)"}</address><p>E-Mail: ${mailLink(env)}</p>`;

const links = html`<p><a href="/hilfe">Hilfe</a> · <a href="/regeln">Regeln</a> · <a href="/nutzungsbedingungen">Nutzungsbedingungen</a> · <a href="/datenschutz">Datenschutz</a> · <a href="/impressum">Impressum</a></p>`;

export const pages = new Hono<{ Bindings: Env }>();

pages.get("/", (c) => c.redirect("/hilfe"));

pages.get("/hilfe", (c) =>
  c.html(page("Hilfe", html`
    <p>Schreib uns an ${mailLink(c.env)}. Wir antworten so schnell wie möglich, bei Meldungen aus dem Chat in der Regel innerhalb von 24 Stunden.</p>
    <h2>Jemand benimmt sich daneben</h2>
    <p>Öffne im Duell den Chat und tippe oben auf die drei Punkte. Dort kannst du melden und blockieren. Einzelne Nachrichten meldest du, indem du sie gedrückt hältst.</p>
    <h2>Eine Frage ist falsch</h2>
    <p>Tippe im Duell nach der Antwort auf „Frage melden“ oder schreib uns eine E-Mail.</p>
    <h2>Kauf wiederherstellen</h2>
    <p>Öffne in der App die Einstellungen und tippe auf „Kauf wiederherstellen“. Du brauchst denselben Apple-Account wie beim Kauf. </p>
    <h2>Geld zurück oder Kauf widerrufen</h2>
    <p>Du kaufst die Vollversion bei Apple. Deshalb wickelt Apple auch Widerruf und Erstattung ab: <a href="https://reportaproblem.apple.com">reportaproblem.apple.com</a>. Nach einer Erstattung gelten wieder die Gratis-Duelle.</p>
    <h2>Für Eltern</h2>
    <p>Gegen den Kraken kann jeder ohne Konto spielen. Duelle gegen Menschen sind ab 13 Jahren, unter 16 nur mit eurer Zustimmung. Freier Chat mit Zufallsgegnern ist erst ab 16 möglich. Mit Freunden, die über einen Code eingeladen wurden, können auch Jüngere frei schreiben. Den Chat könnt ihr in den Einstellungen ausschalten. Käufe erlaubt oder sperrt ihr am iPhone unter „Bildschirmzeit“ und mit „Kaufanfrage“. Schreibt uns, wenn wir ein Konto eures Kindes löschen sollen.</p>
    <h2>Altersangabe ändern</h2>
    <p>Du bist inzwischen 16 oder hast dich vertippt? Schreib uns von der E-Mail-Adresse deines Kontos.</p>
    <h2>Konto löschen</h2>
    <p>Öffne „Mein Konto“ und tippe auf „Konto löschen“. Das wirkt sofort.</p>
    ${links}`)),
);

pages.get("/impressum", (c) =>
  c.html(page("Impressum", html`
    ${operator(c.env)}
    <h2>Kontaktstelle nach Art. 11 und 12 des Digital Services Act</h2>
    <p>Behörden und Nutzer erreichen uns direkt unter ${mailLink(c.env)}, auf Deutsch oder Englisch. Es antwortet ein Mensch.</p>
    <h2>Rechtswidrige Inhalte melden</h2>
    <p>In der App über die drei Punkte im Duell und im Chat, oder per E-Mail an dieselbe Adresse.</p>
    ${links}`)),
);

/** Muss zu `Terms.version` in der App passen. Neue Fassungen bestätigen die Spieler neu. */
export const termsVersion = "2026-12-25";

pages.get("/nutzungsbedingungen", (c) =>
  c.html(page("Nutzungsbedingungen", html`
    <p>Fassung vom 25.12.2026</p>
    <h2>Worum es geht</h2>
    <p>Diese Bedingungen gelten für Konto, Duelle und Chat in der App Quizkrake. Dein Vertragspartner dafür ist:</p>
    ${operator(c.env)}
    <h2>Wer mitmachen darf</h2>
    <p>Duelle gegen Menschen sind ab 13 Jahren. Bist du unter 16, brauchst du die Zustimmung deiner Eltern. Mach bitte richtige Angaben zu deinem Alter, denn davon hängt ab, wer dir schreiben kann. Jeder Mensch hat nur ein Konto.</p>
    <h2>Was kostenlos ist und was nicht</h2>
    <p>Das Spiel gegen den Computer ist kostenlos. Du kannst außerdem 3 Duelle gegen Menschen kostenlos spielen. Weitere Duelle brauchen die Vollversion. Du zahlst sie einmal, es gibt kein Abo. Den Preis siehst du vor dem Kauf. Verkauf, Zahlung, Widerruf und Erstattung laufen über Apple. Deine gesetzlichen Rechte bei Mängeln bleiben unberührt.</p>
    <h2>Fair spielen</h2>
    <p>Es gelten die <a href="/regeln">Regeln für das Miteinander</a>. Nicht erlaubt sind auch Hilfsprogramme, mehrere Konten, um Gratis-Duelle zu sammeln, und Angriffe auf den Dienst.</p>
    <h2>Deine Nachrichten</h2>
    <p>Für deine Nachrichten bist du selbst verantwortlich. Wir speichern sie und zeigen sie deinem Gegner. Ein automatischer Filter lehnt beleidigende Wörter, Links, E-Mail-Adressen und Telefonnummern ab.</p>
    <h2>Meldungen und Sperren</h2>
    <p>Gemeldete Inhalte prüft ein Mensch. Bei Verstößen können wir Nachrichten löschen, Namen zurücksetzen, dich vom Chat ausschließen oder dein Konto für Duelle sperren. Wir wägen dabei ab, wie schwer der Verstoß war und ob er sich wiederholt. Du bekommst eine Begründung per E-Mail und kannst widersprechen. Dann prüfen wir den Fall noch einmal. Wer ständig offensichtlich grundlos meldet, dessen Meldungen können wir vorübergehend zurückstellen.</p>
    <h2>Verfügbarkeit</h2>
    <p>Wir geben uns Mühe, können aber keinen Betrieb ohne Unterbrechung versprechen. Wollen wir die Duelle dauerhaft einstellen, kündigen wir das mindestens 3 Monate vorher in der App an. Deine gesetzlichen Rechte bleiben davon unberührt.</p>
    <h2>Haftung</h2>
    <p>Wir haften unbeschränkt bei Vorsatz und grober Fahrlässigkeit, bei Schäden an Leben, Körper und Gesundheit und nach dem Produkthaftungsgesetz. Bei einfacher Fahrlässigkeit haften wir nur, wenn wir eine Pflicht verletzen, auf deren Einhaltung du dich verlassen darfst, und nur für den typischen, vorhersehbaren Schaden.</p>
    <h2>Beenden</h2>
    <p>Du kannst dein Konto jederzeit in der App unter „Mein Konto“ löschen. Damit endet der Vertrag. Den Kauf kannst du mit einem neuen Konto wiederherstellen. Wir können den Vertrag mit einer Frist von 4 Wochen kündigen, bei schweren Verstößen sofort.</p>
    <h2>Änderungen</h2>
    <p>Ändern wir diese Bedingungen, fragen wir dich in der App nach deiner Zustimmung. Stimmst du nicht zu, kannst du keine neuen Duelle beginnen und dein Konto jederzeit löschen.</p>
    <h2>Recht und Streit</h2>
    <p>Es gilt deutsches Recht. Zwingende Verbraucherrechte des Landes, in dem du lebst, bleiben bestehen. An Verfahren vor einer Verbraucherschlichtungsstelle nehmen wir nicht teil und sind dazu nicht verpflichtet.</p>
    ${links}`)),
);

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
    <p>Jede Nachricht und jeder Spieler lässt sich melden. Ein Mensch prüft sie, in der Regel innerhalb von 24 Stunden. Wir löschen Verstöße, setzen Namen zurück und schließen Spieler vom Chat oder ganz von Duellen aus. Beide Seiten bekommen das Ergebnis per E-Mail.</p>
    <p>Du bist nicht einverstanden mit einer Sperre? Schreib an ${mailLink(c.env)}.</p>
    ${links}`)),
);

pages.get("/datenschutz", (c) =>
  c.html(page("Datenschutz", html`
    <p>Stand: 25.12.2026</p>
    <h2>Verantwortlich</h2>${operator(c.env)}
    <h2>Kurz gesagt</h2>
    <p>Gegen den Kraken spielst du ohne Konto. Spielstand und Statistik bleiben dann auf deinem Gerät. Für Duelle gegen Menschen speichern wir nur, was dafür nötig ist. Es gibt keine Werbung und kein Tracking.</p>
    <h2>Was wir für Duelle speichern</h2>
    <ul>
      <li><b>Konto:</b> deine E-Mail-Adresse. Bei der Anmeldung mit Apple kann das eine von Apple erzeugte Weiterleitung sein. Dazu eine Kennung, bei Apple auch einen Schlüssel, mit dem wir die Verbindung beim Löschen wieder trennen.</li>
      <li><b>Anmeldungen:</b> Zeitpunkt, IP-Adresse und Art des Geräts, um Missbrauch zu erkennen</li>
      <li><b>Zustimmungen:</b> wann du welche Fassung der Nutzungsbedingungen angenommen und Angaben zu Beruf und Geschlecht gemacht hast</li>
      <li><b>Profil:</b> Spielername, Altersgruppe, Interessen, Lieblingsgebiete und ab 16 auch Beruf, Geschlecht und Gegnerwunsch. Bei Beruf und Geschlecht kannst du „Keine Angabe“ wählen.</li>
      <li><b>Duelle:</b> Fragen, Antworten, Ergebnisse und Fristen</li>
      <li><b>Chat:</b> deine Nachrichten. Lesen können sie du und dein Gegner. Wird eine Nachricht gemeldet, sehen auch wir sie.</li>
      <li><b>Mitteilungen:</b> eine Kennung deines Geräts von Apple, wenn du Mitteilungen erlaubst</li>
      <li><b>Kauf:</b> die Kaufnummer von Apple und ob der Kauf erstattet wurde. Zahlungsdaten bekommen wir nicht.</li>
      <li><b>Meldungen und Sperren:</b> Grund, ein Auszug des gemeldeten Inhalts und die Entscheidung</li>
    </ul>
    <p>Pflicht sind nur E-Mail-Adresse, Spielername und Altersgruppe. Ohne sie gibt es keine Duelle. Bei allen anderen Angaben hast du die Wahl.</p>
    <h2>Was andere Spieler sehen</h2>
    <p>Dein Gegner sieht deinen Spielernamen, deine Antworten nach seiner eigenen Runde und deine Nachrichten. Beruf und Geschlecht sieht er nur, wenn du sie freigibst. Aus deinen Interessen und dem freigegebenen Beruf entsteht die Heimspiel-Runde. Daran kann er sie erahnen. Wer gezielt nach einem Geschlecht sucht, trifft nur Spieler, die es freigegeben haben.</p>
    <h2>Wozu und auf welcher Grundlage</h2>
    <ul>
      <li>Konto, Duelle, Chat und Kauf brauchen wir, um dir das Spiel anzubieten (Art. 6 Abs. 1 b DSGVO).</li>
      <li>Angaben zu Beruf, Geschlecht und Interessen, ihre Freigabe und Mitteilungen beruhen auf deiner Einwilligung (Art. 6 Abs. 1 a). Du kannst sie jederzeit im Profil oder in den Einstellungen ändern. Das gilt dann für die Zukunft.</li>
      <li>Schutz vor Missbrauch und die Sicherheit des Dienstes sind unser berechtigtes Interesse (Art. 6 Abs. 1 f).</li>
      <li>Meldungen bearbeiten wir, weil das Gesetz es verlangt (Art. 6 Abs. 1 c zusammen mit dem Digital Services Act).</li>
    </ul>
    <p>Über Sperren entscheidet immer ein Mensch. Automatisch lehnt nur der Wortfilter einzelne Nachrichten und Namen ab.</p>
    <h2>Wer uns hilft</h2>
    <ul>
      <li><b>Cloudflare</b> (USA) betreibt Server und Datenbank. Die Datenbank liegt in der EU.</li>
      <li><b>Resend</b> (USA) verschickt unsere E-Mails und speichert sie dort bis zu 30 Tage.</li>
      <li><b>Apple</b> wickelt „Mit Apple anmelden“ und den Kauf ab und stellt Mitteilungen zu. Dafür ist Apple selbst verantwortlich.</li>
    </ul>
    <p>Bei Übermittlungen in die USA stützen wir uns auf den Angemessenheitsbeschluss zum EU-US Data Privacy Framework, soweit der Anbieter daran teilnimmt, und auf Standardvertragsklauseln der EU-Kommission. Auf Anfrage schicken wir dir eine Kopie. Wir verkaufen keine Daten.</p>
    <h2>Wie lange</h2>
    <ul>
      <li>Nachrichten: bis 30 Tage nach Ende des Duells</li>
      <li>Konto, Profil und Duelle: bis du dein Konto löschst</li>
      <li>Anmeldungen: bis du dich abmeldest, sonst 60 Tage nach der letzten Nutzung</li>
      <li>Meldungen: etwa 6 Monate</li>
      <li>Prüfwert deiner E-Mail-Adresse zum Schutz vor Mailfluten: ein Tag</li>
      <li>Technische Fehlerprotokolle: bis zu 7 Tage</li>
    </ul>
    <p>Wenn du dein Konto in der App löschst, löschen wir Konto, Profil, Nachrichten und Kaufzuordnung sofort. In Duellen deiner Gegner bleiben nur Antworten ohne deinen Namen. In Sicherungen der Datenbank sind die Daten noch bis zu 30 Tage enthalten. War dein Konto gesperrt, behalten wir 12 Monate lang einen Prüfwert deiner Anmeldung, damit die Sperre bestehen bleibt. Deine E-Mail-Adresse lässt sich daraus nicht ablesen.</p>
    <h2>Deine Rechte</h2>
    <p>Du kannst Auskunft, Berichtigung, Löschung, Einschränkung und Übertragung deiner Daten verlangen, eine Einwilligung widerrufen und der Verarbeitung aus berechtigtem Interesse widersprechen. Schreib dazu an ${mailLink(c.env)}. Du kannst dich auch bei einer Datenschutzbehörde beschweren, zum Beispiel an deinem Wohnort. In der Schweiz ist das der EDÖB, in Österreich die Datenschutzbehörde in Wien.</p>
    <h2>Alter</h2>
    <p>Duelle gegen Menschen sind ab 13 Jahren, unter 16 mit Zustimmung der Eltern. Von Spielern unter 16 speichern wir weder Beruf noch Geschlecht. Die Gegnerwahl nach Geschlecht und freier Chat mit Zufallsgegnern sind ab 16. Unter Freunden, die sich mit einem Code eingeladen haben, ist freier Chat auch vorher möglich.</p>
    ${links}`)),
);
