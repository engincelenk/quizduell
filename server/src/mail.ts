import type { Env } from "./env.ts";

export async function sendMail(env: Env, to: string, subject: string, text: string): Promise<void> {
  if (!env.RESEND_API_KEY || !env.MAIL_FROM) throw new Error("RESEND_API_KEY oder MAIL_FROM fehlt");
  const response = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: { authorization: `Bearer ${env.RESEND_API_KEY}`, "content-type": "application/json" },
    body: JSON.stringify({ from: env.MAIL_FROM, to: [to], subject, text }),
  });
  if (!response.ok) throw new Error(`Mailversand fehlgeschlagen: ${response.status}`);
}

export async function sendLoginCode(env: Env, email: string, code: string): Promise<void> {
  if (env.LOG_LOGIN_CODES === "1") {
    console.log(`Anmeldecode für ${email}: ${code}`);
    return;
  }
  await sendMail(
    env, email, `${code} ist dein Code für Quizkrake`,
    `Dein Anmeldecode lautet: ${code}\n\nEr gilt 10 Minuten. Du wolltest dich nicht anmelden? Dann ignoriere diese E-Mail.`,
  );
}
