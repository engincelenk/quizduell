import { Hono } from "hono";
import { html } from "hono/html";
import type { Env } from "./env.ts";
import { sendMail } from "./mail.ts";
import { page } from "./pages.ts";

const encoder = new TextEncoder();
const keyFor = (env: Env) =>
  crypto.subtle.importKey("raw", encoder.encode(env.AUTH_SECRET), { name: "HMAC", hash: "SHA-256" }, false, ["sign", "verify"]);

const signature = async (env: Env, id: string) =>
  Buffer.from(await crypto.subtle.sign("HMAC", await keyFor(env), encoder.encode(`meldung:${id}`))).toString("base64url");

const isSigned = async (env: Env, id: string, given: string) =>
  crypto.subtle.verify("HMAC", await keyFor(env), Buffer.from(given, "base64url"), encoder.encode(`meldung:${id}`));

/** Der Link in der Mail ist die Berechtigung. Er öffnet eine Seite, erst ein Knopf dort ändert etwas. */
export async function sendModerationMail(env: Env, origin: string, id: string, reason: string, excerpt: string): Promise<void> {
  if (!env.CONTACT_EMAIL) {
    console.warn(`Meldung ${id} gespeichert, aber CONTACT_EMAIL fehlt`);
    return;
  }
  await sendMail(
    env, env.CONTACT_EMAIL, `Quizkrake: neue Meldung (${reason})`,
    `Grund: ${reason}\n\nGemeldeter Inhalt:\n${excerpt}\n\nBitte innerhalb von 24 Stunden prüfen:\n${origin}/meldung/${id}?s=${await signature(env, id)}`,
  );
}

interface ReportRow { id: string; reported: string | null; message_id: number | null; excerpt: string; reason: string; state: string; created_at: number }

export const moderation = new Hono<{ Bindings: Env }>();

moderation.use("/:id", async (c, next) => {
  if (!(await isSigned(c.env, c.req.param("id"), c.req.query("s") ?? ""))) return c.text("Der Link ist ungültig.", 403);
  c.header("referrer-policy", "no-referrer");
  await next();
});

moderation.get("/:id", async (c) => {
  const row = await c.env.DB.prepare("SELECT * FROM report WHERE id = ?").bind(c.req.param("id")).first<ReportRow>();
  if (!row) return c.text("Die Meldung gibt es nicht mehr.", 404);
  const button = (action: string, label: string) => html`<button name="aktion" value="${action}">${label}</button>`;
  return c.html(
    page("Meldung prüfen", html`
      <p><b>Grund:</b> ${row.reason}<br><b>Stand:</b> ${row.state}</p>
      <blockquote>${row.excerpt}</blockquote>
      <form method="post">
        ${row.message_id ? button("loeschen", "Nachricht löschen") : ""}
        ${row.reported ? button("chat", "Löschen und vom Chat ausschließen") : ""}
        ${row.reported ? button("alles", "Spieler ganz sperren") : ""}
        ${button("erledigt", "In Ordnung, nichts tun")}
      </form>`),
  );
});

moderation.post("/:id", async (c) => {
  const id = c.req.param("id");
  const action = (await c.req.parseBody())["aktion"];
  const row = await c.env.DB.prepare("SELECT * FROM report WHERE id = ?").bind(id).first<ReportRow>();
  if (!row) return c.text("Die Meldung gibt es nicht mehr.", 404);
  if (action !== "loeschen" && action !== "chat" && action !== "alles" && action !== "erledigt") return c.text("Unbekannte Aktion", 400);
  const db = c.env.DB;
  const writes = [db.prepare("UPDATE report SET state = ? WHERE id = ?").bind(action, id)];
  if (action !== "erledigt" && row.message_id) writes.push(db.prepare("DELETE FROM message WHERE id = ?").bind(row.message_id));
  if ((action === "chat" || action === "alles") && row.reported) {
    writes.push(
      db
        .prepare("INSERT INTO ban (user_id, scope, created_at) VALUES (?1, ?2, ?3) ON CONFLICT (user_id) DO UPDATE SET scope = ?2")
        .bind(row.reported, action, Date.now()),
    );
  }
  await db.batch(writes);
  return c.html(page("Erledigt", html`<p>Gespeichert: ${action}. Du kannst die Seite schließen.</p>`));
});
