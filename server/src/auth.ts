import { betterAuth, type BetterAuthOptions } from "better-auth";
import { bearer, emailOTP } from "better-auth/plugins";
import type { Env } from "./env.ts";
import { sendLoginCode } from "./mail.ts";

export function authOptions(env: Env, baseURL: string, runInBackground: (work: Promise<unknown>) => void) {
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
    user: { deleteUser: { enabled: true } },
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
        sendVerificationOTP: async ({ email, otp }) => {
          // Nicht abwarten: Die Antwortzeit soll nicht verraten, ob es das Konto gibt.
          runInBackground(sendLoginCode(env, email, otp));
        },
      }),
    ],
    rateLimit: { enabled: true, storage: "database", window: 60, max: 60 },
    advanced: { ipAddress: { ipAddressHeaders: ["cf-connecting-ip"] }, backgroundTasks: { handler: runInBackground } },
    telemetry: { enabled: false },
  } satisfies BetterAuthOptions;
}

export const createAuth = (env: Env, baseURL: string, runInBackground: (work: Promise<unknown>) => void) =>
  betterAuth(authOptions(env, baseURL, runInBackground));
