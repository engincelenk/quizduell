import { env } from "cloudflare:test";
import { exportPKCS8, generateKeyPair } from "jose";
import { describe, expect, it, vi } from "vitest";
import { keepAppleToken, revokeAppleToken } from "../src/apple.ts";
import { trialTime } from "../src/duel.ts";
import type { Env } from "../src/env.ts";
import { savePurchase, saveTransaction, trialId } from "../src/purchase.ts";
import { call, db, signIn } from "./helpers.ts";
import receipts from "./receipts.json";

const testEnv: Env = { ...(env as unknown as Env), TEST_ROOT_FINGERPRINT: receipts.root };
const userId = async (token: string) =>
  (await db.prepare("SELECT userId FROM session WHERE token = ?").bind(token.split(".")[0]!).first<string>("userId"))!;
const isUnlocked = async (token: string) => (await call("GET", "/api/profile", undefined, token)).json.account.unlocked;

describe("Kauf", () => {
  it("schaltet mit gültigem Beleg frei, zieht beim Wiederherstellen um und endet mit der Erstattung", async () => {
    const [first, second] = [await signIn("kauf1@example.com"), await signIn("kauf2@example.com")];
    expect(await savePurchase(testEnv, await userId(first), receipts.valid)).toBe(true);
    expect(await isUnlocked(first)).toBe(true);
    await savePurchase(testEnv, await userId(second), receipts.valid);
    expect([await isUnlocked(first), await isUnlocked(second)]).toEqual([false, true]);
    expect(await savePurchase(testEnv, await userId(second), receipts.revoked)).toBe(false);
  });

  it("beginnt die Testphase mit Apples Datum und kein zweites Mal", async () => {
    const [first, second] = [await signIn("test1@example.com"), await signIn("test2@example.com")];
    const receipt = { bundleId: "de.quizkrake.app", productId: trialId, originalTransactionId: "t1", environment: "Sandbox", purchaseDate: 1000 };
    const end = async (token: string) => (await call("GET", "/api/profile", undefined, token)).json.account.trialEndsAt;
    expect(await saveTransaction(testEnv, await userId(first), receipt)).toBe(false);
    await saveTransaction(testEnv, await userId(first), { ...receipt, originalTransactionId: "t2", purchaseDate: 5000 });
    await saveTransaction(testEnv, await userId(second), receipt);
    expect([await end(first), await end(second)]).toEqual([1000 + trialTime, 1000 + trialTime]);
  });

  it("lehnt fremde und veränderte Belege ab", async () => {
    const token = await signIn("betrug@example.com");
    const id = await userId(token);
    const [head, , signature] = receipts.valid.split(".");
    const forged = `${head}.${receipts.otherApp.split(".")[1]}.${signature}`;
    for (const jws of [receipts.otherApp, receipts.unmarked, forged, "quatsch"]) {
      await expect(savePurchase(testEnv, id, jws)).rejects.toThrow("beleg-ungueltig");
    }
    // Ohne Testschalter zählt nur Apples eigenes Wurzelzertifikat.
    expect((await call("POST", "/api/purchase", { jws: receipts.valid }, token)).status).toBe(400);
  });
});

it("widerruft das Apple-Token beim Löschen", async () => {
  const id = await userId(await signIn("widerruf@example.com"));
  const { privateKey } = await generateKeyPair("ES256", { extractable: true });
  const appleEnv = { ...testEnv, APPLE_TEAM_ID: "TEAM", APPLE_KEY_ID: "KEY", APPLE_PRIVATE_KEY: await exportPKCS8(privateKey) };
  const calls: [string, URLSearchParams][] = [];
  vi.spyOn(globalThis, "fetch").mockImplementation(async (url, init) => {
    calls.push([String(url), new URLSearchParams(String(init?.body))]);
    return Response.json({ refresh_token: "r1" });
  });
  await keepAppleToken(appleEnv, id, "code1");
  await revokeAppleToken(appleEnv, id);
  expect(calls.map(([url]) => url)).toEqual(["https://appleid.apple.com/auth/token", "https://appleid.apple.com/auth/revoke"]);
  expect(calls[1]![1].get("token")).toBe("r1");
});
