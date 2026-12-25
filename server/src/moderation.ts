import { Hono } from "hono";
import { html } from "hono/html";
import { banStatement, liftBan, type BanScope } from "./ban.ts";
import type { Env } from "./env.ts";
import { sendMail } from "./mail.ts";
import { page } from "./pages.ts";
import { isSigned, sign } from "./signing.ts";
import { loadSwitches, saveSwitches, switchNames, type SwitchName } from "./switches.ts";

const day = 24 * 60 * 60 * 1000;
/** Danach öffnet ein Link aus einer alten Mail nichts mehr. */
const linkLifetime = 30 * day;

const reportText = (id: string, until: number) => `meldung:${id}:${until}`;
const adminText = (until: number) => `verwaltung:${until}`;
const link = async (env: Env, path: string, text: (until: number) => string) => {
  const until = Date.now() + linkLifetime;
  return `${path}?bis=${until}&s=${await sign(env, text(until))}`;
};

/** Der Link in der Mail ist die Berechtigung. Er öffnet eine Seite, erst ein Knopf dort ändert etwas. */
export async function sendModerationMail(
  env: Env, origin: string, id: string, reason: string, excerpt: string, note?: string,
): Promise<void> {
  if (!env.CONTACT_EMAIL) {
    console.warn(`Meldung ${id} gespeichert, aber CONTACT_EMAIL fehlt`);
    return;
  }
  const single = origin + (await link(env, `/meldung/${id}`, (until) => reportText(id, until)));
  const overview = origin + (await link(env, "/verwaltung", adminText));
  await sendMail(
    env, env.CONTACT_EMAIL, `Quizkrake: neue Meldung (${reason})`,
    `Grund: ${reason}\n\nGemeldeter Inhalt:\n${excerpt}${note ? `\n\nHinweis des Melders:\n${note}` : ""}\n\n` +
      `Bitte innerhalb von 24 Stunden prüfen:\n${single}\n\nAlle offenen Meldungen und Notschalter:\n${overview}\n\nDie Links gelten 30 Tage. Bitte nicht weitergeben.`,
  );
}

interface ReportRow {
  id: string; reporter: string | null; reported: string | null; message_id: number | null; excerpt: string; reason: string;
  state: string; note: string | null; created_at: number;
}

type App = { Bindings: Env };
const isAllowed = async (env: Env, until: string, given: string, text: (until: number) => string) =>
  Number(until) > Date.now() && (await isSigned(env, text(Number(until)), given));

export const moderation = new Hono<App>();

moderation.use("/:id", async (c, next) => {
  const id = c.req.param("id");
  if (!(await isAllowed(c.env, c.req.query("bis") ?? "", c.req.query("s") ?? "", (until) => reportText(id, until)))) {
    return c.text("Der Link ist ungültig oder abgelaufen.", 403);
  }
  c.header("referrer-policy", "no-referrer");
  c.header("cache-control", "no-store");
  await next();
});

const button = (action: string, label: string) => html`<button name="aktion" value="${action}">${label}</button>`;

moderation.get("/:id", async (c) => {
  const row = await c.env.DB.prepare("SELECT * FROM report WHERE id = ?").bind(c.req.param("id")).first<ReportRow>();
  if (!row) return c.text("Die Meldung gibt es nicht mehr.", 404);
  const player = row.reported
    ? await c.env.DB
        .prepare("SELECT p.nickname, b.scope, (SELECT count(*) FROM report WHERE reported = ?1) reports FROM profile p LEFT JOIN ban b ON b.user_id = p.user_id WHERE p.user_id = ?1")
        .bind(row.reported)
        .first<{ nickname: string; scope: BanScope | null; reports: number }>()
    : null;
  return c.html(
    page("Meldung prüfen", html`
      <p><b>Grund:</b> ${row.reason}<br><b>Stand:</b> ${row.state}</p>
      <blockquote>${row.excerpt}</blockquote>
      ${row.note ? html`<p><b>Hinweis des Melders:</b> ${row.note}</p>` : ""}
      ${player ? html`<p><b>Spieler:</b> ${player.nickname}, ${player.reports} Meldungen insgesamt, Sperre: ${player.scope ?? "keine"}</p>` : ""}
      <form method="post">
        ${row.message_id ? button("loeschen", "Nachricht löschen") : ""}
        ${player ? button("name", "Spielernamen zurücksetzen") : ""}
        ${player ? button("chat", "Löschen und vom Chat ausschließen") : ""}
        ${player ? button("alles", "Spieler ganz sperren") : ""}
        ${player?.scope ? button("aufheben", "Sperre aufheben") : ""}
        ${button("erledigt", "In Ordnung, nichts tun")}
      </form>
      <p>Melder und Betroffene bekommen über die Entscheidung eine E-Mail.</p>`),
  );
});

/** Was der Betroffene über eine Entscheidung erfährt */
const notices: Record<string, string> = {
  loeschen: "Wir haben eine deiner Nachrichten gelöscht.",
  name: "Wir haben deinen Spielernamen zurückgesetzt. Du kannst dir im Profil einen neuen aussuchen.",
  chat: "Wir haben dich vom Chat ausgeschlossen. Spielen kannst du weiterhin.",
  alles: "Wir haben dein Konto für Duelle gesperrt.",
  aufheben: "Wir haben deine Sperre aufgehoben.",
};

async function tellBothSides(env: Env, row: ReportRow, action: string): Promise<void> {
  const mailOf = async (id: string | null) => {
    const email = id && (await env.DB.prepare(`SELECT email FROM "user" WHERE id = ?`).bind(id).first<string>("email"));
    return email && !email.endsWith(".invalid") ? email : null;
  };
  const appeal = `Du bist nicht einverstanden? Antworte an ${env.CONTACT_EMAIL ?? "die Adresse im Impressum"}, dann prüft ein Mensch den Fall noch einmal. Der Rechtsweg steht dir außerdem offen.`;
  const [reporter, reported] = [await mailOf(row.reporter), await mailOf(row.reported)];
  if (reporter && action !== "aufheben") {
    const result = action === "erledigt" ? "Wir haben keinen Verstoß gegen unsere Regeln gefunden." : "Du hattest recht, wir haben eingegriffen.";
    await sendMail(env, reporter, "Deine Meldung bei Quizkrake", `Danke für deine Meldung. Ein Mensch hat sie geprüft. ${result}\n\n${appeal}`);
  }
  if (reported && notices[action]) {
    const cause = action === "aufheben"
      ? ""
      : `\n\nAnlass war die Meldung eines anderen Spielers (Grund: ${row.reason}). Es ging um:\n„${row.excerpt}“\n\nDas verstößt gegen unsere Regeln für das Miteinander und die Nutzungsbedingungen. Entschieden hat ein Mensch.\n\n${appeal}`;
    await sendMail(env, reported, "Dein Konto bei Quizkrake", notices[action] + cause);
  }
}

moderation.post("/:id", async (c) => {
  const id = c.req.param("id");
  const action = String((await c.req.parseBody())["aktion"]);
  const row = await c.env.DB.prepare("SELECT * FROM report WHERE id = ?").bind(id).first<ReportRow>();
  if (!row) return c.text("Die Meldung gibt es nicht mehr.", 404);
  if (action !== "erledigt" && !notices[action]) return c.text("Unbekannte Aktion", 400);
  if (["name", "chat", "alles", "aufheben"].includes(action) && !row.reported) return c.text("Den Spieler gibt es nicht mehr.", 409);
  const db = c.env.DB;
  const writes = [db.prepare("UPDATE report SET state = ? WHERE id = ?").bind(action, id)];
  if (["loeschen", "chat", "alles"].includes(action) && row.message_id) {
    writes.push(db.prepare("DELETE FROM message WHERE id = ?").bind(row.message_id));
  }
  if (action === "name") {
    const number = crypto.getRandomValues(new Uint32Array(1))[0]! % 100_000;
    writes.push(db.prepare("UPDATE profile SET nickname = ? WHERE user_id = ?").bind(`Krakenfreund ${number}`, row.reported));
  }
  if (action === "chat" || action === "alles") writes.push(banStatement(db, row.reported!, action));
  await db.batch(writes);
  if (action === "aufheben") await liftBan(c.env, row.reported!);
  if (action !== row.state) c.executionCtx.waitUntil(tellBothSides(c.env, row, action).catch((error) => console.error(error)));
  return c.html(page("Erledigt", html`<p>Gespeichert: ${action}. Du kannst die Seite schließen.</p>`));
});

// MARK: Verwaltung

const switchTitles: Record<SwitchName, string> = {
  "duelle": "Neue Duelle", "chat": "Chat insgesamt", "freitext-zufall": "Freier Text mit Zufallsgegnern",
};

export const administration = new Hono<App>();

administration.use("*", async (c, next) => {
  if (!(await isAllowed(c.env, c.req.query("bis") ?? "", c.req.query("s") ?? "", adminText))) {
    return c.text("Der Link ist ungültig oder abgelaufen.", 403);
  }
  c.header("referrer-policy", "no-referrer");
  c.header("cache-control", "no-store");
  await next();
});

administration.get("/", async (c) => {
  const [{ results }, { off, notice, minBuild }] = await Promise.all([
    c.env.DB.prepare("SELECT * FROM report WHERE state = 'offen' ORDER BY created_at LIMIT 50").all<ReportRow>(),
    loadSwitches(c.env.DB),
  ]);
  const links = await Promise.all(results.map((row) => link(c.env, `/meldung/${row.id}`, (until) => reportText(row.id, until))));
  return c.html(
    page("Verwaltung", html`
      <h2>Offene Meldungen (${results.length})</h2>
      ${results.map((row, index) => html`<blockquote><b>${row.reason}</b>, vor ${Math.floor((Date.now() - row.created_at) / 3_600_000)} Stunden<br>${row.excerpt}<br><a href="${links[index]}">Prüfen</a></blockquote>`)}
      <h2>Notschalter</h2>
      <form method="post">
        ${switchNames.map((name) => html`<p><label><input type="checkbox" name="${name}" ${off.has(name) ? "" : "checked"}> ${switchTitles[name]}</label></p>`)}
        <p><label>Hinweis in der App (leer: keiner)<br><textarea name="hinweis" rows="3" maxlength="300">${notice ?? ""}</textarea></label></p>
        <p><label>Älteste erlaubte Build-Nummer der App<br><input name="min-build" inputmode="numeric" value="${minBuild}"></label></p>
        <button>Speichern</button>
      </form>
      <p>Änderungen wirken nach spätestens einer Minute.</p>`),
  );
});

administration.post("/", async (c) => {
  const input = await c.req.parseBody();
  const minBuild = Number(input["min-build"]);
  if (!Number.isInteger(minBuild) || minBuild < 0) return c.text("Die Build-Nummer muss eine Zahl sein.", 400);
  await saveSwitches(c.env.DB, {
    ...Object.fromEntries(switchNames.map((name) => [name, input[name] === undefined ? "aus" : "an"])),
    "hinweis": String(input["hinweis"] ?? "").trim().slice(0, 300),
    "min-build": String(minBuild),
  });
  return c.redirect(c.req.url, 303);
});
