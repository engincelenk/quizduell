import { generateKeyPair, SignJWT } from "jose";
import { describe, expect, it } from "vitest";
import { loadTexts } from "../src/questions.ts";
import { apple, call, changeAddress, codeFor, db, profile, requestCode, signIn } from "./helpers.ts";

describe("Anmeldung per E-Mail", () => {
  it("registriert und meldet mit einem Code an", async () => {
    const token = await signIn("neu@example.com");
    expect((await call("GET", "/api/profile", undefined, token)).json).toMatchObject({ profile: null, account: { login: "email", freeDuelsLeft: 5, trialEndsAt: null, unlocked: false } });
  });

  it("speichert den Code nicht im Klartext", async () => {
    await requestCode("klar@example.com");
    const { results } = await db.prepare("SELECT value FROM verification").all();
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
      changeAddress(); // Der Versuchszähler muss auch bei wechselnder IP greifen.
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
  const count = (sql: string) => db.prepare(sql).first("n");
  expect(await count(`SELECT count(*) n FROM "user" WHERE email = 'weg@example.com'`)).toBe(0);
  expect(await count("SELECT count(*) n FROM profile WHERE nickname = 'Weg damit'")).toBe(0);
});

it("behält jede je veröffentlichte Frage, weil alte Duelle auf sie verweisen", async () => {
  const published = ["geschichte", "erdkunde", "natur", "wissenschaft", "sport", "filmMusik", "kunstLiteratur", "alltag"];
  const ids = published.flatMap((topic) =>
    ["leicht", "mittel", "schwer"].flatMap((difficulty) => Array.from({ length: 22 }, (_, no) => `${topic}-${difficulty}-${no + 1}`)));
  const texts = await loadTexts(ids, "de");
  expect(ids.filter((id) => !texts.has(id))).toEqual([]);
});
