/** Notschalter, die der Betreiber auf der Verwaltungsseite ohne neue Version umlegen kann. */
export const switchNames = ["duelle", "chat", "freitext-zufall"] as const;
export type SwitchName = (typeof switchNames)[number];

export interface Switches {
  off: Set<SwitchName>;
  /** Hinweis, den die App auf der Startseite der Duelle zeigt */
  notice: string | null;
  /** Älteste Version der App, die noch mitspielen darf */
  minBuild: number;
}

const freshFor = 30_000;
let cached: { value: Switches; at: number } | undefined;

export async function loadSwitches(db: D1Database): Promise<Switches> {
  if (!cached || Date.now() - cached.at > freshFor) {
    const { results } = await db.prepare("SELECT name, value FROM switch").all<{ name: string; value: string }>();
    const values = new Map(results.map((row) => [row.name, row.value]));
    cached = {
      at: Date.now(),
      value: {
        off: new Set(switchNames.filter((name) => values.get(name) === "aus")),
        notice: values.get("hinweis") || null,
        minBuild: Number(values.get("min-build")) || 0,
      },
    };
  }
  return cached.value;
}

export async function saveSwitches(db: D1Database, values: Record<string, string>): Promise<void> {
  await db.batch(
    Object.entries(values).map(([name, value]) =>
      db.prepare("INSERT INTO switch VALUES (?1, ?2) ON CONFLICT (name) DO UPDATE SET value = ?2").bind(name, value),
    ),
  );
  cached = undefined;
}
