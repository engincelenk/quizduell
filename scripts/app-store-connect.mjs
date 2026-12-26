// Richtet bei Apple ein, was ein Upload braucht. Aufruf: node app-store-connect.mjs pruefen|signieren|aufraeumen|kauf
// Gibt nichts aus, was Rückschlüsse auf das Konto zulässt: Das Protokoll ist öffentlich.
import { createPrivateKey, sign } from "node:crypto";
import { appendFileSync, existsSync, readFileSync, writeFileSync } from "node:fs";

const { ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY, RUNNER_TEMP, GITHUB_ENV } = process.env;
const bundle = "de.quizkrake.app";
const stateFile = `${RUNNER_TEMP}/signieren.json`;

const base64url = (value) => Buffer.from(typeof value === "string" ? value : JSON.stringify(value)).toString("base64url");

function token() {
  const now = Math.floor(Date.now() / 1000);
  const head = base64url({ alg: "ES256", kid: ASC_KEY_ID, typ: "JWT" });
  const text = `${head}.${base64url({ iss: ASC_ISSUER_ID, iat: now, exp: now + 600, aud: "appstoreconnect-v1" })}`;
  const signature = sign("sha256", Buffer.from(text), { key: createPrivateKey(ASC_KEY), dsaEncoding: "ieee-p1363" });
  return `${text}.${signature.toString("base64url")}`;
}

async function api(method, path, data, included) {
  const response = await fetch(`https://api.appstoreconnect.apple.com${path}`, {
    method,
    headers: { authorization: `Bearer ${token()}`, "content-type": "application/json" },
    body: data && JSON.stringify({ data, included }),
  });
  if (response.status === 204) return null;
  const answer = await response.json().catch(() => null);
  if (!response.ok) {
    // `source` nennt das betroffene Feld, `detail` könnte Kontodaten enthalten und bleibt deshalb weg.
    const reasons = answer?.errors?.map((error) => `${error.code}: ${error.title} ${error.source?.pointer ?? ""}`).join("; ");
    const error = new Error(`${method} ${path.split("?")[0].replace(/\/[\w-]{10,}(?=\/|$)/g, "/…")}: ${response.status} ${reasons ?? ""}`);
    throw Object.assign(error, { status: response.status });
  }
  return answer.data;
}

/** Wie `api`, aber `null` für etwas, das es noch nicht gibt. */
const find = (path) =>
  api("GET", path).catch((error) => {
    if (error.status === 404) return null;
    throw error;
  });

const to = (type, id) => ({ data: { type, id } });

async function bundleId() {
  const found = (await api("GET", `/v1/bundleIds?filter[identifier]=${bundle}`)).find((item) => item.attributes.identifier === bundle);
  if (found) return found;
  return api("POST", "/v1/bundleIds", { type: "bundleIds", attributes: { identifier: bundle, name: "Quizkrake", platform: "IOS" } });
}

const findApp = async () =>
  (await api("GET", `/v1/apps?filter[bundleId]=${bundle}`)).find((item) => item.attributes.bundleId === bundle);

/** Vor dem langen Bauen: Kennung anlegen und nachsehen, ob es den App-Eintrag gibt. Den kann nur ein Mensch anlegen. */
async function check() {
  await bundleId();
  if (await findApp()) return console.log("Der App-Eintrag ist da");
  console.log(`::error::Der App-Eintrag fehlt. App Store Connect > Apps > + > Neue App: iOS, Name Quizkrake, Deutsch, Paket-ID ${bundle}, SKU quizkrake`);
  process.exitCode = 1;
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
  // Scheitert ein Schritt, soll der andere trotzdem laufen. Zertifikate sind bei Apple knapp.
  const results = await Promise.allSettled([
    profile && api("DELETE", `/v1/profiles/${profile}`),
    certificate && api("DELETE", `/v1/certificates/${certificate}`),
  ]);
  for (const { reason } of results) if (reason) console.log(`::warning::${reason.message}`);
}

/** China und Vietnam lassen Spiele nur mit eigener Lizenz zu. */
const excludedTerritories = ["CHN", "VNM"];

/**
 * Den Gratis-Kauf mit dem Namen „3-day Trial“ verlangt Apple für eine Testphase mit Frist (App Review Guidelines, 3.1.1).
 * Texte: höchstens 30 Zeichen für den Namen und 45 für die Beschreibung.
 */
const products = [
  {
    productId: `${bundle}.vollversion`,
    name: "Vollversion",
    price: 0.99,
    reviewNote:
      "Einstellungen > Vollversion ansehen. Der Kauf schaltet unbegrenzte Duelle gegen Menschen und Spiele gegen den Computer frei. " +
      "Vorher gibt es eine kostenlose Testphase von 3 Tagen mit 5 Duellen und 5 Spielen, siehe 3-day Trial.",
    texts: {
      "de-DE": ["Vollversion", "Unbegrenzt Duelle und Spiele"],
      "en-GB": ["Full version", "Unlimited duels and games"],
      "es-ES": ["Versión completa", "Duelos y partidas sin límite"],
      tr: ["Tam sürüm", "Sınırsız düello ve oyun"],
      "ar-SA": ["النسخة الكاملة", "مبارزات وألعاب بلا حدود"],
    },
  },
  {
    productId: `${bundle}.testphase`,
    name: "3-day Trial",
    price: 0,
    reviewNote:
      "Kostenlose Testphase: Startseite > Spielen > Los geht’s > Gratis starten. 3 Tage lang 5 Duelle gegen Menschen und 5 Spiele " +
      "gegen den Computer. Danach ist dafür der einmalige Kauf der Vollversion nötig, es wird nichts automatisch abgebucht.",
    texts: {
      "de-DE": ["3 Tage Testphase", "5 Duelle und 5 Spiele, endet von selbst"],
      "en-GB": ["3-day Trial", "5 duels and 5 games, ends by itself"],
      "es-ES": ["Prueba de 3 días", "5 duelos y 5 partidas, termina sola"],
      tr: ["3 günlük deneme", "5 düello ve 5 oyun, kendiliğinden biter"],
      "ar-SA": ["تجربة لمدة 3 أيام", "5 مبارزات و5 ألعاب، تنتهي تلقائيًا"],
    },
  },
];

/** Holt bei jedem Lauf nach, was an den Käufen noch fehlt. */
async function createPurchases() {
  const app = await findApp();
  if (!app) throw new Error("Den App-Eintrag in App Store Connect gibt es noch nicht");
  for (const product of products) await createPurchase(app, product);
  console.log("Die Käufe sind vollständig angelegt. Es fehlen nur noch die Bilder der Kaufseiten für die Prüfung.");
}

async function createPurchase(app, { productId, name, price, reviewNote, texts }) {
  const known = await api("GET", `/v1/apps/${app.id}/inAppPurchasesV2?filter[productId]=${productId}`);
  const purchase = known[0] ?? await api("POST", "/v2/inAppPurchases", {
    type: "inAppPurchases",
    attributes: { name, productId, inAppPurchaseType: "NON_CONSUMABLE", familySharable: false, reviewNote },
    relationships: { app: to("apps", app.id) },
  });
  const path = `/v2/inAppPurchases/${purchase.id}`;
  const relation = { inAppPurchaseV2: to("inAppPurchases", purchase.id) };

  if (known[0] && known[0].attributes.reviewNote !== reviewNote) {
    await api("PATCH", path, { type: "inAppPurchases", id: purchase.id, attributes: { reviewNote } });
  }

  const existing = await api("GET", `${path}/inAppPurchaseLocalizations`);
  for (const [locale, [title, description]] of Object.entries(texts)) {
    const old = existing.find((item) => item.attributes.locale === locale);
    if (old?.attributes.name === title && old.attributes.description === description) continue;
    const text = { type: "inAppPurchaseLocalizations", attributes: { name: title, description } };
    if (old) await api("PATCH", `/v1/inAppPurchaseLocalizations/${old.id}`, { ...text, id: old.id });
    else {
      await api("POST", "/v1/inAppPurchaseLocalizations", {
        ...text, attributes: { ...text.attributes, locale }, relationships: relation,
      });
    }
  }

  // Ein neuer Eintrag ersetzt den alten. So gelten die Länder von hier, auch wenn sie sich ändern.
  const territories = await api("GET", "/v1/territories?limit=200");
  await api("POST", "/v1/inAppPurchaseAvailabilities", {
    type: "inAppPurchaseAvailabilities",
    attributes: { availableInNewTerritories: false },
    relationships: {
      inAppPurchase: to("inAppPurchases", purchase.id),
      availableTerritories: {
        data: territories.filter(({ id }) => !excludedTerritories.includes(id)).map(({ id }) => ({ type: "territories", id })),
      },
    },
  });

  // Einen bestehenden Preis ändern wir nie, er könnte absichtlich in App Store Connect gesetzt worden sein.
  const prices = await find(`/v1/inAppPurchasePriceSchedules/${purchase.id}/manualPrices`);
  if (!prices?.length) {
    const points = await api("GET", `${path}/pricePoints?filter[territory]=DEU&limit=8000`);
    const point = points.find((item) => Number(item.attributes.customerPrice) === price);
    if (!point) throw new Error("Preisstufe nicht gefunden");
    await api("POST", "/v1/inAppPurchasePriceSchedules", {
      type: "inAppPurchasePriceSchedules",
      relationships: {
        inAppPurchase: to("inAppPurchases", purchase.id),
        baseTerritory: to("territories", "DEU"),
        manualPrices: { data: [{ type: "inAppPurchasePrices", id: "${preis}" }] },
      },
    }, [{
      type: "inAppPurchasePrices",
      id: "${preis}",
      attributes: { startDate: null },
      relationships: { ...relation, inAppPurchasePricePoint: to("inAppPurchasePricePoints", point.id) },
    }]);
  }
}

const task = { pruefen: check, signieren: prepareSigning, aufraeumen: cleanUp, kauf: createPurchases }[process.argv[2]];
if (!task) throw new Error("Unbekannter Aufruf");
await task();
