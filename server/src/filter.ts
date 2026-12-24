/** Wortstämme, die in keiner Nachricht und keinem Namen stehen dürfen. Verglichen wird ohne Leerzeichen und Tricks. */
const stems = [
  "arschloch", "arschgeige", "wichser", "wixer", "hurensohn", "hurentochter", "nutte", "schlampe", "fotze", "fickdich",
  "ficken", "gefickt", "ficker", "missgeburt", "spasti", "mongo", "behindert", "schwuchtel", "kanake", "neger", "nigger",
  "nigga", "judensau", "zigeuner", "kameltreiber", "vergas", "heilhitler", "siegheil", "hitlergruss", "bringdichum",
  "toetedich", "erhaengdich", "vergewaltig", "kinderporn", "nacktbild", "nacktfoto", "dickpic", "pimmel", "blowjob",
  "bumsen", "fuckyou", "motherfucker", "bitch", "cunt", "faggot", "whore", "killyourself", "kysnow", "porno",
];
/** Harmlose Wörter, die einen der Stämme enthalten. */
const harmless = ["mongolei", "mongolisch", "mongole", "vergaser", "schwarzenegger", "minutte"];

const lookalikes: Record<string, string> = {
  "0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "7": "t", "@": "a", "$": "s", "!": "i", "€": "e",
};

const flatten = (text: string) =>
  text
    .toLowerCase()
    .replace(/ä/g, "ae").replace(/ö/g, "oe").replace(/ü/g, "ue").replace(/ß/g, "ss")
    .normalize("NFKD")
    .replace(/[013457@$!€]/g, (char) => lookalikes[char]!)
    .replace(/[^a-z]/g, "");

export function isOffensive(text: string): boolean {
  let flat = flatten(text);
  for (const word of harmless) flat = flat.replaceAll(word, " ");
  const squeezed = flat.replace(/(.)\1+/g, "$1");
  return stems.some((stem) => flat.includes(stem) || squeezed.includes(stem.replace(/(.)\1+/g, "$1")));
}

/** Links, E-Mail-Adressen und Telefonnummern führen aus der App heraus und sind deshalb gesperrt. */
export const hasContactData = (text: string) =>
  /https?:|www\.|\b[a-z0-9-]{2,}\.(de|com|net|org|at|ch|io|me|app|info|eu|tv|gg|ly)\b|\S+@\S+\.\S+/i.test(text) ||
  /(?:\d[\s/().-]*){7,}/.test(text);
