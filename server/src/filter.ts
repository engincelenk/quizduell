/** Wortstämme, die in keiner Nachricht und keinem Namen stehen dürfen. Verglichen wird ohne Leerzeichen und Tricks. */
const stems = [
  "arschloch", "arschgeige", "wichser", "wixer", "hurensohn", "hurentochter", "nutte", "schlampe", "fotze", "fickdich",
  "ficken", "gefickt", "ficker", "missgeburt", "spasti", "mongo", "behindert", "schwuchtel", "kanake", "neger", "nigger",
  "nigga", "judensau", "zigeuner", "kameltreiber", "vergas", "heilhitler", "siegheil", "hitlergruss", "bringdichum",
  "toetedich", "erhaengdich", "vergewaltig", "kinderporn", "nacktbild", "nacktfoto", "dickpic", "pimmel", "blowjob",
  "bumsen", "fuckyou", "motherfucker", "bitch", "cunt", "faggot", "whore", "killyourself", "kysnow", "porno",
  "hijodeputa", "hijadeputa", "hijueputa", "maricon", "gilipollas", "pendejo", "chupamela", "pajillero", "follarte", "tevoyamatar",
  "orospu", "siktir", "sikerim", "sikeyim", "siktigim", "amcik", "aminakoy", "yarrak", "pezevenk", "gotveren", "kahpe",
];
/** Kurze Wörter, die in harmlosen stecken, etwa „computadora“. Sie zählen nur für sich allein. */
const words = new Set(["puta", "putas", "puto", "putos", "verga", "zorra", "sik", "ibne", "gavat", "retard", "slut"]);
/** Arabische Stämme ohne Vokalzeichen, mit vereinheitlichtem Alif und Ta marbuta */
const arabicStems = ["شرموط", "قحبه", "كسامك", "كساختك", "منيوك", "متناك", "ابنالكلب", "ابنالقحبه", "ابنالشرموط", "عاهره", "ساقتلك", "انيكك", "اغتصبك"];
/** Harmlose Wörter, die einen der Stämme enthalten. */
const harmless = ["mongolei", "mongolisch", "mongole", "vergaser", "schwarzenegger", "minutte"];

const lookalikes: Record<string, string> = {
  "0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "7": "t", "@": "a", "$": "s", "!": "i", "€": "e",
};
/** Kyrillische und griechische Zeichen, die wie lateinische aussehen */
const foreign: Record<string, string> = {
  а: "a", в: "b", с: "c", е: "e", н: "h", і: "i", ј: "j", к: "k", м: "m", о: "o", р: "p", ѕ: "s", т: "t", у: "y", х: "x",
  α: "a", ε: "e", ι: "i", κ: "k", ν: "v", ο: "o", ρ: "p", τ: "t", υ: "u", χ: "x",
};

/** Bringt Sonderformen wie Vollbreite auf normale Zeichen und entfernt unsichtbare. */
export const normalized = (text: string) => text.normalize("NFKC").replace(/[\p{Cf}\p{Cc}]/gu, (char) => (char === "\n" ? char : ""));

/** Arabische und persische Ziffern */
const digits = (text: string) => text.replace(/[٠-٩۰-۹]/g, (char) => String(char.charCodeAt(0) & 0xf));

const latin = (text: string) => digits(normalized(text)).toLowerCase().replace(/[\u0370-\u04ff]/g, (char) => foreign[char] ?? char);

const flatten = (text: string) =>
  latin(text)
    .replace(/ı/g, "i").replace(/ä/g, "ae").replace(/ö/g, "oe").replace(/ü/g, "ue").replace(/ß/g, "ss")
    .normalize("NFKD")
    .replace(/[013457@$!€]/g, (char) => lookalikes[char]!)
    .replace(/[^a-z]/g, "");

const flattenArabic = (text: string) =>
  normalized(text).replace(/[أإآٱ]/g, "ا").replace(/ة/g, "ه").replace(/ى/g, "ي").replace(/[^ء-غف-ي]/g, "").replace(/(.)\1{2,}/g, "$1");

export function isOffensive(text: string): boolean {
  if (text.split(/\s+/).some((word) => words.has(flatten(word.replace(/[^\p{L}\p{N}]/gu, ""))))) return true;
  const arabic = flattenArabic(text);
  if (arabicStems.some((stem) => arabic.includes(stem))) return true;
  let flat = flatten(text);
  for (const word of harmless) flat = flat.replaceAll(word, " ");
  const squeezed = flat.replace(/(.)\1+/g, "$1");
  return stems.some((stem) => flat.includes(stem) || squeezed.includes(stem.replace(/(.)\1+/g, "$1")));
}

const endings = "de|com|net|org|at|ch|io|me|app|info|eu|tv|gg|ly|xyz|online|shop|site|link|club|live|fun|top|biz|ru|pl|nl|fr|it|uk|us|cc|to|dev|page|chat";

/** Links, E-Mail-Adressen und Telefonnummern führen aus der App heraus und sind deshalb gesperrt. */
export function hasContactData(text: string): boolean {
  const plain = latin(text);
  return (
    /https?:|www\.|\S+@\S+\.\S+/.test(plain) ||
    new RegExp(`\\b[a-z0-9-]{2,}\\.(${endings})\\b`).test(plain) ||
    /\b[a-z0-9-]{2,}\.[a-z]{2,}\/\w/.test(plain) ||
    /(?:\d[\s/().-]*){7,}/.test(plain)
  );
}

const reserved = ["quizkrake", "support", "admin", "moderator", "moderation", "testgegner", "betreiber", "system", "offiziell"];

/** Kürzel des Grundes, aus dem ein Spielername nicht geht. */
export function nameProblem(name: string): string | null {
  if (isOffensive(name)) return "beleidigend";
  if (hasContactData(name)) return "kontaktdaten";
  // Eine Schrift je Name. Gemischt ließen sich Namen anderer täuschend echt nachmachen.
  if (!/^[\p{Script=Latin}\p{N} _.-]+$/u.test(name) && !/^[\p{Script=Arabic}\p{Mn}\p{N} _.-]+$/u.test(name)) return "name-zeichen";
  const flat = flatten(name);
  return reserved.some((word) => flat.includes(word)) ? "name-vergeben" : null;
}
