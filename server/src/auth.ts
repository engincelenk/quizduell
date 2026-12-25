import { betterAuth, type BetterAuthOptions } from "better-auth";
import { bearer, emailOTP } from "better-auth/plugins";
import { revokeAppleToken } from "./apple.ts";
import { rememberBan } from "./ban.ts";
import { leaveAllDuels } from "./duel.ts";
import type { Env } from "./env.ts";
import type { Language } from "./language.ts";
import { sendLoginCode } from "./mail.ts";

/** Konto der App-Store-Prüfung. Die Endung .invalid kann niemandem gehören. */
export const reviewEmail = "pruefung@quizkrake.invalid";

export function authOptions(env: Env, baseURL: string, language: Language, runInBackground: (work: Promise<unknown>) => void) {
  return {
    appName: "Quizkrake",
    baseURL,
    basePath: "/api/auth",
    secret: env.AUTH_SECRET,
    database: env.DB,
    session: {
      expiresIn: 60 * 60 * 24 * 60,
      updateAge: 60 * 60 * 24,
      // Das Konto muss jederzeit löschbar sein, auch lange nach der Anmeldung.
      freshAge: 0,
    },
    user: {
      deleteUser: {
        enabled: true,
        beforeDelete: async ({ id }) => {
          await rememberBan(env, id);
          await leaveAllDuels(env.DB, id);
          await revokeAppleToken(env, id);
        },
      },
    },
    socialProviders: {
      // Die App schickt nur das ID-Token von Apple. Ein Web-Login gibt es nicht, also auch kein Secret.
      apple: { clientId: env.APPLE_BUNDLE_ID, clientSecret: "", appBundleIdentifier: env.APPLE_BUNDLE_ID },
    },
    plugins: [
      bearer({ requireSignature: true }),
      emailOTP({
        otpLength: 6,
        expiresIn: 600,
        allowedAttempts: 3,
        storeOTP: "hashed",
        // Nur das Prüfkonto bekommt einen festen Code, alle anderen einen zufälligen.
        generateOTP: ({ email }) => (email === reviewEmail ? env.REVIEW_CODE : undefined),
        sendVerificationOTP: async ({ email, otp }) => {
          if (email === reviewEmail) return;
          // Nicht abwarten: Die Antwortzeit soll nicht verraten, ob es das Konto gibt.
          runInBackground(sendLoginCode(env, email, otp, language));
        },
      }),
    ],
    rateLimit: { enabled: true, storage: "database", window: 60, max: 60 },
    advanced: {
      // Unsere Migrationen legen das Schema an. Die Prüfung bei jeder Anfrage kostet über 20 Abfragen.
      database: { validateSchema: false },
      ipAddress: { ipAddressHeaders: ["cf-connecting-ip"] },
      backgroundTasks: { handler: runInBackground },
    },
    telemetry: { enabled: false },
  } satisfies BetterAuthOptions;
}

export const createAuth = (env: Env, baseURL: string, language: Language, runInBackground: (work: Promise<unknown>) => void) =>
  betterAuth(authOptions(env, baseURL, language, runInBackground));
