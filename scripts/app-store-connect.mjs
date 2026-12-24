// Richtet bei Apple ein, was ein Upload braucht. Aufruf: node app-store-connect.mjs signieren|aufraeumen|kauf
// Gibt nichts aus, was Rückschlüsse auf das Konto zulässt: Das Protokoll ist öffentlich.
import { createPrivateKey, sign } from "node:crypto";
import { appendFileSync, existsSync, readFileSync, writeFileSync } from "node:fs";

const { ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY, RUNNER_TEMP, GITHUB_ENV } = process.env;
const bundle = "de.quizkrake.app";
const product = `${bundle}.vollversion`;
const stateFile = `${RUNNER_TEMP}/signieren.json`;

const base64url = (value) => Buffer.from(typeof value === "string" ? value : JSON.stringify(value)).toString("base64url");

function token() {
  const now = Math.floor(Date.now() / 1000);
  const head = base64url({ alg: "ES256", kid: ASC_KEY_ID, typ: "JWT" });
  const text = `${head}.${base64url({ iss: ASC_ISSUER_ID, iat: now, exp: now + 600, aud: "appstoreconnect-v1" })}`;
  const signature = sign("sha256", Buffer.from(text), { key: createPrivateKey(ASC_KEY), dsaEncoding: "ieee-p1363" });
  return `${text}.${signature.toString("base64url")}`;
}

async function api(method, path, data) {
  const response = await fetch(`https://api.appstoreconnect.apple.com${path}`, {
    method,
    headers: { authorization: `Bearer ${token()}`, "content-type": "application/json" },
    body: data && JSON.stringify({ data }),
  });
  if (response.status === 204) return null;
  const answer = await response.json().catch(() => null);
  if (!response.ok) {
    const reasons = answer?.errors?.map((error) => `${error.code}: ${error.title}`).join("; ");
    throw new Error(`${method} ${path.split("?")[0].replace(/\/[\w-]{10,}(?=\/|$)/g, "/…")}: ${response.status} ${reasons ?? ""}`);
  }
  return answer.data;
}

const to = (type, id) => ({ data: { type, id } });

async function bundleId() {
  const found = (await api("GET", `/v1/bundleIds?filter[identifier]=${bundle}`)).find((item) => item.attributes.identifier === bundle);
  if (found) return found;
  return api("POST", "/v1/bundleIds", { type: "bundleIds", attributes: { identifier: bundle, name: "Quizkrake", platform: "IOS" } });
}

/** Legt ein Zertifikat und ein Profil nur für diesen Lauf an. */
async function prepareSigning() {
  const { id, attributes } = await bundleId();
  const capabilities = await api("GET", `/v1/bundleIds/${id}/bundleIdCapabilities`);
  if (!capabilities.some((item) => item.attributes.capabilityType === "PUSH_NOTIFICATIONS")) {
    await api("POST", "/v1/bundleIdCapabilities", {
      type: "bundleIdCapabilities",
      attributes: { capabilityType: "PUSH_NOTIFICATIONS" },
      relationships: { bundleId: to("bundleIds", id) },
    });
  }
  if (!capabilities.some((item) => item.attributes.capabilityType === "APPLE_ID_AUTH")) {
    await api("POST", "/v1/bundleIdCapabilities", {
      type: "bundleIdCapabilities",
      attributes: {
        capabilityType: "APPLE_ID_AUTH",
        settings: [{ key: "APPLE_ID_AUTH_APP_CONSENT", options: [{ key: "PRIMARY_APP_CONSENT" }] }],
      },
      relationships: { bundleId: to("bundleIds", id) },
    });
  }
  const certificate = await api("POST", "/v1/certificates", {
    type: "certificates",
    attributes: { certificateType: "DISTRIBUTION", csrContent: readFileSync(`${RUNNER_TEMP}/anfrage.csr`, "utf8") },
  });
  writeFileSync(stateFile, JSON.stringify({ certificate: certificate.id }));
  writeFileSync(`${RUNNER_TEMP}/zertifikat.cer`, Buffer.from(certificate.attributes.certificateContent, "base64"));
  const name = `Quizkrake CI ${Date.now()}`;
  const profile = await api("POST", "/v1/profiles", {
    type: "profiles",
    attributes: { name, profileType: "IOS_APP_STORE" },
    relationships: { bundleId: to("bundleIds", id), certificates: { data: [{ type: "certificates", id: certificate.id }] } },
  });
  writeFileSync(stateFile, JSON.stringify({ certificate: certificate.id, profile: profile.id }));
  writeFileSync(`${RUNNER_TEMP}/profil.mobileprovision`, Buffer.from(profile.attributes.profileContent, "base64"));
  console.log(`::add-mask::${attributes.seedId}`);
  appendFileSync(GITHUB_ENV, `TEAM_ID=${attributes.seedId}\nPROFILE_NAME=${name}\nPROFILE_UUID=${profile.attributes.uuid}\n`);
}

/** Entfernt nur, was `prepareSigning` in diesem Lauf angelegt hat. Hochgeladene Versionen bleiben gültig. */
async function cleanUp() {
  if (!existsSync(stateFile)) return;
  const { certificate, profile } = JSON.parse(readFileSync(stateFile, "utf8"));
  if (profile) await api("DELETE", `/v1/profiles/${profile}`);
  if (certificate) await api("DELETE", `/v1/certificates/${certificate}`);
}

async function createPurchase() {
  const app = (await api("GET", `/v1/apps?filter[bundleId]=${bundle}`)).find((item) => item.attributes.bundleId === bundle);
  if (!app) throw new Error("Den App-Eintrag in App Store Connect gibt es noch nicht");
  const known = await api("GET", `/v1/apps/${app.id}/inAppPurchasesV2?filter[productId]=${product}`);
  if (known.length > 0) return console.log("Der Kauf ist schon angelegt");
  const purchase = await api("POST", "/v2/inAppPurchases", {
    type: "inAppPurchases",
    attributes: { name: "Vollversion", productId: product, inAppPurchaseType: "NON_CONSUMABLE", familySharable: false },
    relationships: { app: to("apps", app.id) },
  });
  const relation = { inAppPurchaseV2: to("inAppPurchases", purchase.id) };
  await api("POST", "/v1/inAppPurchaseLocalizations", {
    type: "inAppPurchaseLocalizations",
    attributes: { locale: "de-DE", name: "Vollversion", description: "Unbegrenzt Duelle gegen Menschen" },
    relationships: relation,
  });
  const points = await api("GET", `/v2/inAppPurchases/${purchase.id}/pricePoints?filter[territory]=DEU&limit=200`);
  const priced = (price) => points.find((point) => Number(point.attributes.customerPrice) === price);
  const point = priced(1) ?? priced(0.99);
  if (!point) throw new Error("Preisstufe für 1 Euro nicht gefunden");
  const response = await fetch("https://api.appstoreconnect.apple.com/v1/inAppPurchasePriceSchedules", {
    method: "POST",
    headers: { authorization: `Bearer ${token()}`, "content-type": "application/json" },
    body: JSON.stringify({
      data: {
        type: "inAppPurchasePriceSchedules",
        relationships: {
          inAppPurchase: to("inAppPurchases", purchase.id),
          baseTerritory: to("territories", "DEU"),
          manualPrices: { data: [{ type: "inAppPurchasePrices", id: "${preis}" }] },
        },
      },
      included: [{
        type: "inAppPurchasePrices",
        id: "${preis}",
        attributes: { startDate: null },
        relationships: { ...relation, inAppPurchasePricePoint: to("inAppPurchasePricePoints", point.id) },
      }],
    }),
  });
  if (!response.ok) throw new Error(`Preis: ${response.status}`);
  console.log(`Kauf angelegt für ${point.attributes.customerPrice} Euro`);
}

const task = { signieren: prepareSigning, aufraeumen: cleanUp, kauf: createPurchase }[process.argv[2]];
if (!task) throw new Error("Unbekannter Aufruf");
await task();
