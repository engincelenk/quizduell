import type { Env } from "./env.ts";
import { ApiError } from "./errors.ts";
import type { Language } from "./language.ts";
import { sign } from "./signing.ts";
import { texts } from "./texts.ts";

const minute = 60_000;
const day = 24 * 60 * minute;
/** Der kostenlose Tarif von Resend erlaubt 100 Mails am Tag. Der Rest bleibt für Meldungen frei. */
const defaultDailyCodes = 85;

export async function sendMail(env: Env, to: string, subject: string, text: string): Promise<void> {
  if (!env.RESEND_API_KEY || !env.MAIL_FROM) throw new Error("RESEND_API_KEY oder MAIL_FROM fehlt");
  const response = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: { authorization: `Bearer ${env.RESEND_API_KEY}`, "content-type": "application/json" },
    body: JSON.stringify({ from: env.MAIL_FROM, to: [to], subject, text }),
  });
  if (!response.ok) throw new Error(`Mailversand fehlgeschlagen: ${response.status}`);
}

/** Bucht eine Codemail oder lehnt sie ab: höchstens 3 je Viertelstunde und 10 je Tag an dieselbe Adresse. */
export async function reserveLoginMail(env: Env, email: string): Promise<void> {
  const receiver = await sign(env, `mail:${email.trim().toLowerCase()}`);
  const now = Date.now();
  const count = "(SELECT count(*) FROM mail_log WHERE receiver = ?1 AND sent_at >";
  const limit = Number(env.DAILY_LOGIN_MAILS) || defaultDailyCodes;
  const { meta } = await env.DB
    .prepare(
      `INSERT INTO mail_log SELECT ?1, ?2 WHERE ${count} ?3) < 3 AND ${count} ?4) < 10
       AND (SELECT count(*) FROM mail_log WHERE sent_at > ?4) < ?5`,
    )
    .bind(receiver, now, now - 15 * minute, now - day, limit)
    .run();
  if (meta.changes === 1) return;
  const total = await env.DB.prepare("SELECT count(*) n FROM mail_log WHERE sent_at > ?").bind(now - day).first<number>("n");
  if ((total ?? 0) >= limit) {
    console.error("Tagesgrenze für Anmeldemails erreicht");
    throw new ApiError(503, "mail-grenze");
  }
  throw new ApiError(429, "zu-schnell");
}

export async function sendLoginCode(env: Env, email: string, code: string, language: Language): Promise<void> {
  if (env.LOG_LOGIN_CODES === "1") {
    console.log(`Anmeldecode für ${email}: ${code}`);
    return;
  }
  const { subject, body } = texts[language].loginMail(code);
  await sendMail(env, email, subject, body);
}
