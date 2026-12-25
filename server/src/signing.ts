import type { Env } from "./env.ts";

const encoder = new TextEncoder();
const keyFor = (env: Env) =>
  crypto.subtle.importKey("raw", encoder.encode(env.AUTH_SECRET), { name: "HMAC", hash: "SHA-256" }, false, ["sign", "verify"]);

/** Prüfwert mit dem Geheimnis des Servers. Der Zweck steht im Text, damit kein Wert für etwas anderes gilt. */
export const sign = async (env: Env, text: string): Promise<string> =>
  Buffer.from(await crypto.subtle.sign("HMAC", await keyFor(env), encoder.encode(text))).toString("base64url");

export const isSigned = async (env: Env, text: string, given: string): Promise<boolean> =>
  crypto.subtle.verify("HMAC", await keyFor(env), Buffer.from(given, "base64url"), encoder.encode(text));
