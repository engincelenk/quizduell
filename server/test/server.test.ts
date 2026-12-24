import { createExecutionContext, env, waitOnExecutionContext } from "cloudflare:test";
import { exportJWK, generateKeyPair, SignJWT } from "jose";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import app from "../src/index.ts";

const apple = await generateKeyPair("RS256", { extractable: true });
let mails: { to: string[]; text: string }[] = [];
let address = 0;

beforeEach(() => {
  mails = [];
  address += 1;
  vi.spyOn(globalThis, "fetch").mockImplementation(async (input, init) => {
    const url = input instanceof Request ? input.url : String(input);
    if (url === "https://api.resend.com/emails") {
      mails.push(JSON.parse(String(init?.body)));
      return Response.json({ id: "mail" });
    }
    if (url === "https://appleid.apple.com/auth/keys") {
      return Response.json({ keys: [{ ...(await exportJWK(apple.publicKey)), kid: "test", alg: "RS256", use: "sig" }] });
    }
    throw new Error(`Unerwarteter Aufruf: ${url}`);
  });
});

afterEach(() => vi.restoreAllMocks());

async function call(method: string, path: string, body?: unknown, token?: string) {
  const context = createExecutionContext();
  const headers = new Headers({ "cf-connecting-ip": `203.0.113.${address}` });
  if (body !== undefined) headers.set("content-type", "application/json");
  if (token) headers.set("authorization", `Bearer ${token}`);
  const request = new Request(`http://localhost:8787${path}`, { method, headers, body: body === undefined ? null : JSON.stringify(body) });
  const response = await app.fetch(request, env as never, context);
  await waitOnExecutionContext(context);
  return { status: response.status, token: response.headers.get("set-auth-token"), json: (await response.json().catch(() => null)) as any };
}

const requestCode = (email: string) => call("POST", "/api/auth/email-otp/send-verification-otp", { email, type: "sign-in" });
const codeFor = (email: string) => mails.findLast((mail) => mail.to[0] === email)!.text.match(/\d{6}/)![0];

async function signIn(email: string): Promise<string> {
  await requestCode(email);
  const result = await call("POST", "/api/auth/sign-in/email-otp", { email, otp: codeFor(email) });
  expect(result.status).toBe(200);
  return result.token!;
}

const profile = {
  nickname: "Tintenfisch", ageGroup: "16+", gender: "divers", job: "gastronomie", interests: ["kochen", "musik"],
  opponentGender: "egal", shareGender: false, shareJob: true,
};

describe("Anmeldung per E-Mail", () => {
  it("registriert und meldet mit einem Code an", async () => {
    const token = await signIn("neu@example.com");
    expect((await call("GET", "/api/profile", undefined, token)).json).toEqual({ profile: null });
  });

  it("speichert den Code nicht im Klartext", async () => {
    await requestCode("klar@example.com");
    const { results } = await (env as any).DB.prepare("SELECT value FROM verification").all();
    expect(results.length).toBeGreaterThan(0);
    expect(JSON.stringify(results)).not.toContain(codeFor("klar@example.com"));
  });

  it("sperrt den Code nach drei Fehlversuchen", async () => {
    const email = "raten@example.com";
    await requestCode(email);
    const right = codeFor(email);
    const wrong = right === "000000" ? "111111" : "000000";
    for (let i = 0; i < 3; i++) {
      expect((await call("POST", "/api/auth/sign-in/email-otp", { email, otp: wrong })).status).toBe(400);
      address += 50; // Der Versuchszähler muss auch bei wechselnder IP greifen.
    }
    expect((await call("POST", "/api/auth/sign-in/email-otp", { email, otp: right })).status).not.toBe(200);
  });

  it("nimmt einen Code nur einmal an", async () => {
    const email = "einmal@example.com";
    await signIn(email);
    expect((await call("POST", "/api/auth/sign-in/email-otp", { email, otp: codeFor(email) })).status).toBe(400);
  });

  it("bremst massenhafte Code-Anfragen", async () => {
    const states = [];
    for (let i = 0; i < 5; i++) states.push((await requestCode(`flut${i}@example.com`)).status);
    expect(states).toContain(429);
  });
});

describe("Anmeldung mit Apple", () => {
  const idToken = (audience: string, key = apple.privateKey) =>
    new SignJWT({ email: "apfel@example.com", email_verified: true })
      .setProtectedHeader({ alg: "RS256", kid: "test" })
      .setIssuer("https://appleid.apple.com").setAudience(audience).setSubject("apple-1")
      .setIssuedAt().setExpirationTime("5m").sign(key);
  const withApple = (token: string) => call("POST", "/api/auth/sign-in/social", { provider: "apple", idToken: { token } });

  it("nimmt ein gültiges Token an", async () => {
    const result = await withApple(await idToken("de.quizkrake.app"));
    expect(result.status).toBe(200);
    expect((await call("GET", "/api/profile", undefined, result.token!)).status).toBe(200);
  });

  it("lehnt Tokens für andere Apps ab", async () => {
    expect((await withApple(await idToken("com.fremd.app"))).status).toBe(401);
  });

  it("lehnt gefälschte Tokens ab", async () => {
    const fake = await generateKeyPair("RS256");
    expect((await withApple(await idToken("de.quizkrake.app", fake.privateKey))).status).toBe(401);
  });
});

describe("Profil", () => {
  it("verlangt eine Anmeldung", async () => {
    expect((await call("GET", "/api/profile")).status).toBe(401);
    expect((await call("PUT", "/api/profile", profile, "erfunden")).status).toBe(401);
  });

  it("speichert und ändert Angaben", async () => {
    const token = await signIn("profil@example.com");
    expect((await call("PUT", "/api/profile", profile, token)).status).toBe(200);
    await call("PUT", "/api/profile", { ...profile, job: "handwerk" }, token);
    expect((await call("GET", "/api/profile", undefined, token)).json.profile).toEqual({ ...profile, job: "handwerk" });
  });

  it("erlaubt die Geschlechterwahl erst ab 16", async () => {
    const token = await signIn("jung@example.com");
    const result = await call("PUT", "/api/profile", { ...profile, ageGroup: "13-15", opponentGender: "weiblich" }, token);
    expect(result.status).toBe(400);
    expect(result.json.fields).toEqual(["opponentGender"]);
  });

  it("verlangt Beruf und Geschlecht, erlaubt aber keine Angabe", async () => {
    const token = await signIn("pflicht@example.com");
    const { job, gender, ...rest } = profile;
    expect((await call("PUT", "/api/profile", rest, token)).json.fields).toEqual(["gender", "job"]);
    expect((await call("PUT", "/api/profile", { ...rest, job: "keine-angabe", gender: "keine-angabe" }, token)).status).toBe(200);
  });
});

it("löscht das Konto mit allen Daten", async () => {
  const token = await signIn("weg@example.com");
  await call("PUT", "/api/profile", { ...profile, nickname: "Weg damit" }, token);
  expect((await call("POST", "/api/auth/delete-user", {}, token)).status).toBe(200);
  expect((await call("GET", "/api/profile", undefined, token)).status).toBe(401);
  const count = (sql: string) => (env as any).DB.prepare(sql).first("n");
  expect(await count(`SELECT count(*) n FROM "user" WHERE email = 'weg@example.com'`)).toBe(0);
  expect(await count("SELECT count(*) n FROM profile WHERE nickname = 'Weg damit'")).toBe(0);
});
