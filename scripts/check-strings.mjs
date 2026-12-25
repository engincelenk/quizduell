// Prüft nach dem Bauen, ob jeder Text der App in allen Sprachen im Katalog steht. Aufruf: node check-strings.mjs <build-Ordner>
import { readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";

const languages = ["en", "es", "tr", "ar"];
const { strings } = JSON.parse(readFileSync(new URL("../Quizkrake/Localizable.xcstrings", import.meta.url), "utf8"));

// Der Compiler schreibt die Texte jeder Swift-Datei in eine eigene Datei.
const used = new Set();
for (const file of readdirSync(process.argv[2], { recursive: true })) {
  if (!file.endsWith(".stringsdata") || !file.includes("Quizkrake.build")) continue;
  const { tables } = JSON.parse(readFileSync(join(process.argv[2], file), "utf8"));
  for (const { key } of tables?.Localizable ?? []) used.add(key);
}
if (!used.size) throw new Error("Keine Texte gefunden, der Ordner stimmt nicht");

const isDone = (key) => strings[key]?.shouldTranslate === false || languages.every((language) => strings[key]?.localizations?.[language]);
const missing = [...used].filter((key) => /\p{L}/u.test(key.replace(/%(\d+\$)?(@|lld|l?f)/g, "")) && !isDone(key));
for (const key of missing) console.log(`::error::Nicht in allen Sprachen: ${key}`);
console.log(`${used.size} Texte geprüft, ${missing.length} unvollständig`);
process.exitCode = missing.length ? 1 : 0;
