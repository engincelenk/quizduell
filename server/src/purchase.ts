import { X509Certificate } from "node:crypto";
import { compactVerify, decodeProtectedHeader } from "jose";
import type { Env } from "./env.ts";
import { ApiError } from "./errors.ts";

export const productId = "de.quizkrake.app.vollversion";
/** SHA-256 von „Apple Root CA - G3“. */
const appleRoot = "63:34:3A:BF:B8:9A:6A:03:EB:B5:7E:9B:3F:5F:A7:BE:7C:4F:5C:75:6F:30:17:B3:A8:C4:88:C3:65:3E:91:79";
/** Kennungen, mit denen Apple die Zertifikate für App-Store-Belege markiert (DER-kodiert). */
const leafMark = "060a2a864886f76364060b01";
const intermediateMark = "060a2a864886f76364060201";

export const isUnlocked = async (db: D1Database, userId: string) =>
  (await db.prepare("SELECT 1 FROM purchase WHERE user_id = ? AND revoked_at IS NULL").bind(userId).first()) !== null;

interface Transaction {
  bundleId: string;
  productId: string;
  originalTransactionId: string;
  environment: string;
  purchaseDate?: number;
  revocationDate?: number;
}

/** Prüft den von Apple signierten Beleg mitsamt Zertifikatskette. */
export async function verifyTransaction(jws: string, env: Env): Promise<Transaction> {
  try {
    const { alg, x5c } = decodeProtectedHeader(jws);
    if (alg !== "ES256" || x5c?.length !== 3) throw new Error("Aufbau");
    const [leaf, intermediate, root] = x5c.map((text) => new X509Certificate(Buffer.from(text, "base64"))) as [
      X509Certificate, X509Certificate, X509Certificate,
    ];
    const now = Date.now();
    const isValid = (cert: X509Certificate) => Date.parse(cert.validFrom) <= now && now <= Date.parse(cert.validTo);
    if (root.fingerprint256 !== (env.TEST_ROOT_FINGERPRINT ?? appleRoot)) throw new Error("Wurzel");
    if (!leaf.verify(intermediate.publicKey) || !intermediate.verify(root.publicKey)) throw new Error("Kette");
    if (![leaf, intermediate, root].every(isValid)) throw new Error("Gültigkeit");
    if (!leaf.raw.toString("hex").includes(leafMark) || !intermediate.raw.toString("hex").includes(intermediateMark)) {
      throw new Error("Kennung");
    }
    const { payload } = await compactVerify(jws, leaf.publicKey, { algorithms: ["ES256"] });
    const transaction = JSON.parse(new TextDecoder().decode(payload)) as Transaction;
    if (transaction.bundleId !== env.APPLE_BUNDLE_ID || transaction.productId !== productId) throw new Error("Produkt");
    return transaction;
  } catch (error) {
    console.warn("Beleg abgelehnt:", error);
    throw new ApiError(400, "beleg-ungueltig");
  }
}

/** Ein Kauf gehört immer dem Konto, das ihn zuletzt vorgelegt hat. So klappt das Wiederherstellen. */
export async function savePurchase(env: Env, userId: string, jws: string): Promise<boolean> {
  const transaction = await verifyTransaction(jws, env);
  await env.DB
    .prepare(
      // Ein alter Beleg hebt eine Erstattung nicht auf, ein neuer Kauf danach schon.
      `INSERT INTO purchase (transaction_id, user_id, environment, created_at, revoked_at) VALUES (?1, ?2, ?3, ?4, ?5)
       ON CONFLICT (transaction_id) DO UPDATE SET user_id = ?2,
         revoked_at = CASE WHEN ?5 IS NOT NULL THEN ?5 WHEN revoked_at < ?6 THEN NULL ELSE revoked_at END`,
    )
    .bind(
      transaction.originalTransactionId, userId, transaction.environment, Date.now(),
      transaction.revocationDate ?? null, transaction.purchaseDate ?? 0,
    )
    .run();
  return isUnlocked(env.DB, userId);
}
