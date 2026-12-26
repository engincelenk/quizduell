import { z } from "zod";
import { normalized } from "./filter.ts";

export const jobs = [
  "handwerk", "technik-it", "gesundheit", "bildung", "gastronomie", "handel", "buero-recht",
  "kreativ-medien", "verkehr-logistik", "oeffentlicher-dienst", "landwirtschaft",
  "schule-studium", "ohne-beruf", "keine-angabe",
] as const;

export const interests = [
  "fussball", "fitness", "gaming", "kochen", "reisen", "musik", "filme-serien", "buecher",
  "autos", "tiere-garten", "technik", "mode",
] as const;

export const profileSchema = z
  .strictObject({
    nickname: z.string().transform(normalized).pipe(z.string().trim().regex(/^[\p{L}\p{N}][\p{L}\p{N} _.-]{1,18}[\p{L}\p{N}]$/u)),
    ageGroup: z.enum(["13-15", "16+"]),
    gender: z.enum(["weiblich", "maennlich", "divers", "keine-angabe"]),
    job: z.enum(jobs),
    interests: z.array(z.enum(interests)).max(3).refine((list) => new Set(list).size === list.length),
    opponentGender: z.enum(["egal", "weiblich", "maennlich", "divers"]),
    shareGender: z.boolean(),
    shareJob: z.boolean(),
  })
  .refine((profile) => profile.ageGroup === "16+" || profile.opponentGender === "egal", {
    path: ["opponentGender"],
    message: "Die Auswahl nach Geschlecht gibt es erst ab 16.",
  });

export type Profile = z.infer<typeof profileSchema>;

/** Unter 16 speichern wir weder Geschlecht noch Beruf, auch wenn eine App sie mitschickt. */
export const withoutSensitive = (profile: Profile): Profile =>
  profile.ageGroup === "16+"
    ? profile
    : { ...profile, gender: "keine-angabe", job: "keine-angabe", opponentGender: "egal", shareGender: false, shareJob: false };

export interface ProfileRow {
  user_id: string;
  nickname: string;
  age_group: string;
  gender: string;
  job: string;
  interests: string;
  opponent_gender: string;
  share_gender: number;
  share_job: number;
}

export async function loadProfile(db: D1Database, userId: string): Promise<Profile | null> {
  const row = await db.prepare("SELECT * FROM profile WHERE user_id = ?").bind(userId).first<ProfileRow>();
  return row && profileOf(row);
}

export const profileOf = (row: ProfileRow): Profile =>
  profileSchema.parse({
    nickname: row.nickname,
    ageGroup: row.age_group,
    gender: row.gender,
    job: row.job,
    interests: JSON.parse(row.interests),
    opponentGender: row.opponent_gender,
    shareGender: row.share_gender === 1,
    shareJob: row.share_job === 1,
  });

/** `consent_at` hält fest, seit wann die Einwilligung in die Angaben zu Beruf und Geschlecht gilt. */
export async function saveProfile(db: D1Database, userId: string, profile: Profile): Promise<void> {
  await db
    .prepare(
      `INSERT INTO profile (user_id, nickname, age_group, gender, job, interests, opponent_gender, share_gender, share_job, updated_at, consent_at)
       VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11)
       ON CONFLICT (user_id) DO UPDATE SET nickname = ?2, age_group = ?3, gender = ?4, job = ?5, interests = ?6,
         opponent_gender = ?7, share_gender = ?8, share_job = ?9, updated_at = ?10,
         consent_at = CASE WHEN ?11 IS NULL THEN NULL ELSE coalesce(consent_at, ?11) END`,
    )
    .bind(
      userId, profile.nickname, profile.ageGroup, profile.gender, profile.job, JSON.stringify(profile.interests),
      profile.opponentGender, Number(profile.shareGender), Number(profile.shareJob), Date.now(),
      profile.gender === "keine-angabe" && profile.job === "keine-angabe" ? null : Date.now(),
    )
    .run();
}
