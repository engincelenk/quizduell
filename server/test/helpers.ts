import { createExecutionContext, env, waitOnExecutionContext } from "cloudflare:test";
import type { Language } from "../src/language.ts";
import { exportJWK, generateKeyPair } from "jose";
import { afterEach, beforeEach, expect, vi } from "vitest";
import app from "../src/index.ts";

export const db = (env as unknown as { DB: D1Database }).DB;
export const apple = await generateKeyPair("RS256", { extractable: true });
export let mails: { to: string[]; subject: string; text: string }[] = [];
export let pushes: { aps: { alert: { body: string } } }[] = [];
let address = 0;
export let build: string | undefined;
export const setBuild = (value: string | undefined) => void (build = value);
/** Sprache der App, von der die Anfragen kommen */
export let language: Language | undefined;
export const setLanguage = (value: Language | undefined) => void (language = value);

beforeEach(() => {
  mails = [];
  pushes = [];
  changeAddress();
  vi.spyOn(globalThis, "fetch").mockImplementation(async (input, init) => {
    const url = input instanceof Request ? input.url : String(input);
    if (url === "https://api.resend.com/emails") {
      mails.push(JSON.parse(String(init?.body)));
      return Response.json({ id: "mail" });
    }
    if (url.startsWith("https://api.push.apple.com/3/device/")) {
      if (url.includes("dede")) return Response.json({ reason: "BadDeviceToken" }, { status: 400 });
      pushes.push(JSON.parse(String(init?.body)));
      return new Response(null, { status: 200 });
    }
    if (url === "https://appleid.apple.com/auth/keys") {
      return Response.json({ keys: [{ ...(await exportJWK(apple.publicKey)), kid: "test", alg: "RS256", use: "sig" }] });
    }
    throw new Error(`Unerwarteter Aufruf: ${url}`);
  });
});

afterEach(() => vi.restoreAllMocks());

export async function call(method: string, path: string, body?: unknown, token?: string) {
  const context = createExecutionContext();
  const headers = new Headers({ "cf-connecting-ip": `203.0.${address >> 8}.${address & 255}` });
  if (body !== undefined) headers.set("content-type", "application/json");
  if (build) headers.set("x-app-build", build);
  if (language) headers.set("x-app-language", language);
  if (token) headers.set("authorization", `Bearer ${token}`);
  const request = new Request(`http://localhost:8787${path}`, { method, headers, body: body === undefined ? null : JSON.stringify(body) });
  const response = await app.fetch(request, env as never, context);
  await waitOnExecutionContext(context);
  return { status: response.status, token: response.headers.get("set-auth-token"), json: (await response.json().catch(() => null)) as any };
}

export const requestCode = (email: string) => call("POST", "/api/auth/email-otp/send-verification-otp", { email, type: "sign-in" });
export const codeFor = (email: string) => mails.findLast((mail) => mail.to[0] === email)!.text.match(/\d{6}/)![0];

export async function signIn(email: string): Promise<string> {
  await requestCode(email);
  const result = await call("POST", "/api/auth/sign-in/email-otp", { email, otp: codeFor(email) });
  expect(result.status).toBe(200);
  return result.token!;
}

export const profile = {
  nickname: "Tintenfisch", ageGroup: "16+", gender: "divers", job: "gastronomie", interests: ["kochen", "musik"],
  opponentGender: "egal", shareGender: false, shareJob: true,
};


/** Tut so, als käme die nächste Anfrage von einem anderen Anschluss. */
export const changeAddress = () => void (address += 1);
