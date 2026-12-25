import { Hono, type Context } from "hono";
import { bodyLimit } from "hono/body-limit";
import { z } from "zod";
import { keepAppleToken } from "./apple.ts";
import { createAuth, reviewEmail } from "./auth.ts";
import { restoreBan } from "./ban.ts";
import { allowChat, block, chatState, deleteOldData, listMessages, questionReports, quickMessages, report, reportQuestion, reportReasons, sendMessage, unblockAll } from "./chat.ts";
import {
  choose, describeDuel, duelsUsed, expireDuels, findDuel, freeDuels, joinFriend, listDuels, playTestOpponent, recordAnswer,
  rematch, resign, showQuestion, spillInk, startRandom, startTest, startWithFriend, trialEnd, type DuelRow, type Side,
} from "./duel.ts";
import type { Env } from "./env.ts";
import { ApiError } from "./errors.ts";
import { nameProblem } from "./filter.ts";
import { appLanguage, languages } from "./language.ts";
import { reserveLoginMail } from "./mail.ts";
import { administration, moderation } from "./moderation.ts";
import { pages } from "./pages.ts";
import { loadProfile, profileSchema, saveProfile, withoutSensitive } from "./profile.ts";
import { pushExpired, pushJoined, pushMessage, pushProgress, remindPlayers } from "./push.ts";
import { categories, dailyQuestions, lands } from "./questions.ts";
import { isUnlocked, savePurchase } from "./purchase.ts";
import { loadSwitches } from "./switches.ts";

type App = { Bindings: Env; Variables: { userId: string; email: string } };
type C = Context<App>;

const app = new Hono<App>();

// Die eigene Adresse kommt aus der Anfrage. Cloudflare stellt nur Anfragen an die eingerichteten Adressen zu.
const languageOf = (c: C) => appLanguage(c.req.header("x-app-language"));
const authFor = (c: C) => createAuth(c.env, new URL(c.req.url).origin, languageOf(c), (work) => c.executionCtx.waitUntil(work));

async function body<T extends z.ZodType>(c: C, schema: T): Promise<z.infer<T>> {
  const parsed = schema.safeParse(await c.req.json().catch(() => null));
  if (!parsed.success) throw new ApiError(400, "ungueltig");
  return parsed.data;
}

app.get("/health", async (c) => {
  await c.env.DB.prepare("SELECT 1").first();
  return c.json({ ok: true });
});
app.route("/meldung", moderation);
app.route("/verwaltung", administration);
app.route("/", pages);

app.use("/api/*", bodyLimit({ maxSize: 64 * 1024 }));

// Alte Versionen der App bitten wir um ein Update, statt sie mit unverständlichen Fehlern stehen zu lassen.
app.use("/api/*", async (c, next) => {
  const build = Number(c.req.header("x-app-build"));
  if (build && build < (await loadSwitches(c.env.DB)).minBuild) throw new ApiError(426, "update-noetig");
  await next();
});

const authHandler = (c: C) => authFor(c).handler(c.req.raw);

/** Vor jeder Prüfung ist alles wie neu: keine Blockierungen, Käufe oder alten Duelle der letzten Prüfer. */
const resetReviewAccount = (db: D1Database) => {
  const id = `(SELECT id FROM "user" WHERE email = ?1)`;
  return db.batch([
    `DELETE FROM block WHERE user_id = ${id}`, `DELETE FROM purchase WHERE user_id = ${id}`, `DELETE FROM trial WHERE user_id = ${id}`, `DELETE FROM ban WHERE user_id = ${id}`,
    `DELETE FROM duel WHERE player_a = ${id} OR player_b = ${id}`,
  ].map((sql) => db.prepare(sql).bind(reviewEmail)));
};

// Nur diese Wege der Anmeldung nutzt die App. Alles andere aus der Bibliothek bleibt zu.
app.post("/api/auth/email-otp/send-verification-otp", async (c) => {
  const schema = z.strictObject({ email: z.email().max(254), type: z.literal("sign-in") });
  const parsed = schema.safeParse(await c.req.raw.clone().json().catch(() => null));
  if (!parsed.success) throw new ApiError(400, "ungueltig");
  if (parsed.data.email.toLowerCase() !== reviewEmail) await reserveLoginMail(c.env, parsed.data.email);
  return authHandler(c);
});
app.post("/api/auth/sign-in/email-otp", async (c) => {
  const input = (await c.req.raw.clone().json().catch(() => null)) as { email?: unknown } | null;
  const response = await authHandler(c);
  if (response.ok && String(input?.email).toLowerCase() === reviewEmail) await resetReviewAccount(c.env.DB);
  return response;
});
app.post("/api/auth/sign-in/social", authHandler);
app.post("/api/auth/sign-out", authHandler);
app.post("/api/auth/delete-user", authHandler);
app.all("/api/auth/*", (c) => c.json({ error: "nicht-gefunden" }, 404));

app.use("/api/*", async (c, next) => {
  const key = c.req.header("authorization") ?? c.req.header("cf-connecting-ip") ?? "";
  if (!(await c.env.API_LIMIT.limit({ key })).success) throw new ApiError(429, "zu-schnell");
  await next();
});

// Das Tagesquiz geht ohne Konto.
app.get("/api/tagesquiz", async (c) => {
  const day = c.req.query("tag") ?? "";
  const time = /^\d{4}-\d\d-\d\d$/.test(day) ? Date.parse(day) : NaN;
  // Je nach Zeitzone ist schon morgen oder noch gestern. Weiter voraus schauen darf niemand.
  if (!(Math.abs(time - Math.floor(Date.now() / 86_400_000) * 86_400_000) <= 86_400_000)) throw new ApiError(400, "ungueltig");
  const questions = await dailyQuestions(day, languageOf(c));
  return c.json({
    questions: questions.map(({ id, category, difficulty, text, correctAnswer, wrongAnswers, explanation }) =>
      ({ id, category, difficulty, text, correctAnswer, wrongAnswers, explanation })),
  });
});

// Auch Fragen melden geht ohne Konto.
app.post("/api/fragen/melden", async (c) => {
  const { questionId } = await body(c, z.strictObject({ questionId: z.string().max(60) }));
  const { id, mail } = await reportQuestion(c.env, new URL(c.req.url).origin, questionId, languageOf(c));
  if (mail) inBackground(c, mail);
  return c.json({ id });
});
app.post("/api/fragen/meldungen", async (c) => {
  const { ids } = await body(c, z.strictObject({ ids: z.array(z.uuid()).max(50) }));
  return c.json({ reports: await questionReports(c.env.DB, ids) });
});

app.use("/api/*", async (c, next) => {
  const session = await authFor(c).api.getSession({ headers: c.req.raw.headers });
  if (!session) return c.json({ error: "nicht-angemeldet" }, 401);
  c.set("userId", session.user.id);
  c.set("email", session.user.email);
  await next();
});

// MARK: Konto

const mayTest = (c: C) => c.env.TEST_DUELS === "1" || (c.env.REVIEW_CODE !== undefined && c.get("email") === reviewEmail);

app.get("/api/profile", async (c) => {
  const [db, userId] = [c.env.DB, c.get("userId")];
  const [profile, apple, settings, used, unlocked, trialEndsAt, { notice }] = await Promise.all([
    loadProfile(db, userId),
    db.prepare("SELECT 1 FROM account WHERE userId = ? AND providerId = 'apple'").bind(userId).first(),
    db.prepare("SELECT chat_enabled, any_language FROM settings WHERE user_id = ?").bind(userId).first<{ chat_enabled: number; any_language: number }>(),
    duelsUsed(db, userId),
    isUnlocked(db, userId),
    trialEnd(db, userId),
    loadSwitches(db),
  ]);
  return c.json({
    profile,
    account: {
      login: apple ? "apple" : "email", email: c.get("email"), chatEnabled: settings?.chat_enabled !== 0,
      anyLanguage: settings?.any_language === 1,
      freeDuelsLeft: Math.max(0, freeDuels - used), trialEndsAt, unlocked, testDuels: mayTest(c), notice,
    },
  });
});

app.put("/api/profile", async (c) => {
  const parsed = profileSchema.safeParse(await c.req.json().catch(() => null));
  if (!parsed.success) {
    return c.json({ error: "ungueltig", fields: [...new Set(parsed.error.issues.map((issue) => issue.path.join(".")))] }, 400);
  }
  const [profile, userId] = [withoutSensitive(parsed.data), c.get("userId")];
  const before = await loadProfile(c.env.DB, userId);
  const problem = before?.nickname === profile.nickname ? null : nameProblem(profile.nickname);
  if (problem) throw new ApiError(422, problem);
  // Sonst könnte sich jeder unter 16 den Chat mit Fremden selbst freischalten.
  if (before?.ageGroup === "13-15" && profile.ageGroup === "16+") throw new ApiError(403, "alter-gesperrt");
  await saveProfile(c.env.DB, userId, profile);
  if (!before) await restoreBan(c.env, userId);
  return c.json({ profile });
});

app.put("/api/settings", async (c) => {
  const { chatEnabled, quickChatOnly, favorites, terms, language, anyLanguage } = await body(
    c,
    z.strictObject({
      chatEnabled: z.boolean().optional(),
      quickChatOnly: z.boolean().optional(),
      favorites: z.array(z.enum(categories)).max(categories.length).optional(),
      terms: z.string().regex(/^\d{4}-\d{2}-\d{2}$/).optional(),
      language: z.enum(languages).optional(),
      anyLanguage: z.boolean().optional(),
    }),
  );
  await c.env.DB
    .prepare(
      `INSERT INTO settings (user_id, chat_enabled, favorites, terms_version, terms_at, language, any_language, quick_chat_only)
       VALUES (?1, coalesce(?2, 1), coalesce(?3, '[]'), ?4, CASE WHEN ?4 IS NOT NULL THEN ?5 END, coalesce(?6, 'de'), coalesce(?7, 0), coalesce(?8, 0))
       ON CONFLICT (user_id) DO UPDATE SET chat_enabled = coalesce(?2, chat_enabled), favorites = coalesce(?3, favorites),
         terms_at = CASE WHEN ?4 IS NULL OR ?4 = terms_version THEN terms_at ELSE ?5 END, terms_version = coalesce(?4, terms_version),
         language = coalesce(?6, language), any_language = coalesce(?7, any_language), quick_chat_only = coalesce(?8, quick_chat_only)`,
    )
    .bind(
      c.get("userId"), chatEnabled === undefined ? null : Number(chatEnabled), favorites ? JSON.stringify(favorites) : null,
      terms ?? null, Date.now(), language ?? null, anyLanguage === undefined ? null : Number(anyLanguage),
      quickChatOnly === undefined ? null : Number(quickChatOnly),
    )
    .run();
  return c.json({ ok: true });
});

app.post("/api/purchase", async (c) => {
  const { jws } = await body(c, z.strictObject({ jws: z.string().max(20_000) }));
  return c.json({ unlocked: await savePurchase(c.env, c.get("userId"), jws) });
});

app.post("/api/apple-code", async (c) => {
  const { code } = await body(c, z.strictObject({ code: z.string().max(2000) }));
  c.executionCtx.waitUntil(keepAppleToken(c.env, c.get("userId"), code).catch((error) => console.error(error)));
  return c.json({ ok: true });
});

app.delete("/api/blocks", async (c) => {
  await unblockAll(c.env.DB, c.get("userId"));
  return c.json({ ok: true });
});

app.post("/api/device", async (c) => {
  const { token } = await body(c, z.strictObject({ token: z.string().regex(/^[0-9a-f]{64,200}$/) }));
  const [db, userId] = [c.env.DB, c.get("userId")];
  await db.batch([
    db
      .prepare("INSERT INTO device VALUES (?1, ?2, ?3) ON CONFLICT (token) DO UPDATE SET user_id = ?2, created_at = ?3")
      .bind(token, userId, Date.now()),
    // Höchstens fünf Geräte je Konto
    db
      .prepare("DELETE FROM device WHERE user_id = ?1 AND token NOT IN (SELECT token FROM device WHERE user_id = ?1 ORDER BY created_at DESC LIMIT 5)")
      .bind(userId),
  ]);
  return c.json({ ok: true });
});

app.delete("/api/device", async (c) => {
  const { token } = await body(c, z.strictObject({ token: z.string() }));
  await c.env.DB.prepare("DELETE FROM device WHERE token = ? AND user_id = ?").bind(token, c.get("userId")).run();
  return c.json({ ok: true });
});

// MARK: Duelle

const inBackground = (c: C, work: Promise<void>) => c.executionCtx.waitUntil(work.catch((error) => console.error(error)));

async function answerWithDuel(c: C, id: string) {
  await playTestOpponent(c.env.DB, id);
  const { duel, side } = await findDuel(c.env.DB, id, c.get("userId"));
  return { ...(await describeDuel(c.env.DB, duel, side, languageOf(c))), chat: await chatState(c.env.DB, duel, side) };
}

/** Beendet abgelaufene Duelle des Spielers und sagt den Gegnern Bescheid. */
async function expireMine(c: C): Promise<void> {
  const ended = await expireDuels(c.env.DB, Date.now(), c.get("userId"));
  if (ended.length > 0) inBackground(c, pushExpired(c.env, ended));
}

async function current(c: C): Promise<{ duel: DuelRow; side: Side }> {
  await expireMine(c);
  return findDuel(c.env.DB, c.req.param("id")!, c.get("userId"));
}

app.get("/api/duels", async (c) => {
  await expireMine(c);
  return c.json({ duels: await listDuels(c.env.DB, c.get("userId"), languageOf(c)) });
});

app.post("/api/duels", async (c) => {
  const { kind, duelId, land } = await body(
    c,
    z.strictObject({
      kind: z.enum(["zufall", "freund", "test", "revanche"]), duelId: z.string().optional(), land: z.enum(lands).nullable().default(null),
    }),
  );
  const [env, userId] = [c.env, c.get("userId")];
  await expireMine(c);
  if (kind === "test" && !mayTest(c)) throw new ApiError(403, "nicht-erlaubt");
  if (kind === "revanche" && !duelId) throw new ApiError(400, "ungueltig");
  const id =
    kind === "zufall" ? await startRandom(env, userId, land)
    : kind === "freund" ? await startWithFriend(env, userId, land)
    : kind === "test" ? await startTest(env, userId, land)
    : await rematch(env, userId, duelId!);
  if (kind === "zufall") inBackground(c, announceJoin(c, id));
  return c.json(await answerWithDuel(c, id));
});

/** Meldet dem Eröffner, dass jemand dazugekommen ist. */
async function announceJoin(c: C, id: string): Promise<void> {
  const { duel, side } = await findDuel(c.env.DB, id, c.get("userId"));
  if (side === "b") await pushJoined(c.env, duel);
}

app.post("/api/duels/join", async (c) => {
  // Codes haben sechs Zeichen. Ohne Bremse ließen sie sich durchprobieren.
  if (!(await c.env.CODE_LIMIT.limit({ key: c.get("userId") })).success) throw new ApiError(429, "zu-schnell");
  const { code } = await body(c, z.strictObject({ code: z.string().max(20) }));
  const id = await joinFriend(c.env, c.get("userId"), code);
  inBackground(c, announceJoin(c, id));
  return c.json(await answerWithDuel(c, id));
});

app.get("/api/duels/:id", async (c) => {
  const { duel } = await current(c);
  return c.json(await answerWithDuel(c, duel.id));
});

app.post("/api/duels/:id/category", async (c) => {
  const { duel, side } = await current(c);
  const { category } = await body(c, z.strictObject({ category: z.string() }));
  await choose(c.env.DB, duel, side, category);
  return c.json(await answerWithDuel(c, duel.id));
});

app.post("/api/duels/:id/question", async (c) => {
  const { duel, side } = await current(c);
  const question = await showQuestion(c.env.DB, duel, side, languageOf(c));
  // War die Zeit der letzten Frage abgelaufen, ist jetzt vielleicht der Gegner dran.
  if (!question) inBackground(c, findDuel(c.env.DB, duel.id, c.get("userId")).then((after) => pushProgress(c.env, duel, after.duel, side)));
  return c.json({ question, duel: await answerWithDuel(c, duel.id) });
});

app.post("/api/duels/:id/answer", async (c) => {
  const { duel, side } = await current(c);
  const { questionId, answer } = await body(c, z.strictObject({ questionId: z.string(), answer: z.string().nullable() }));
  const { duel: after, ...solution } = await recordAnswer(c.env.DB, duel, side, answer, languageOf(c), questionId);
  inBackground(c, pushProgress(c.env, duel, after, side));
  return c.json({ ...solution, duel: await answerWithDuel(c, duel.id) });
});

app.post("/api/duels/:id/ink", async (c) => {
  const { duel, side } = await current(c);
  const { questionId } = await body(c, z.strictObject({ questionId: z.string() }));
  await spillInk(c.env.DB, duel, side, questionId);
  return c.json({ ok: true });
});

app.post("/api/duels/:id/resign", async (c) => {
  const { duel, side } = await current(c);
  await resign(c.env.DB, duel, side);
  inBackground(c, pushProgress(c.env, duel, (await findDuel(c.env.DB, duel.id, c.get("userId"))).duel, side));
  return c.json(await answerWithDuel(c, duel.id));
});

// MARK: Chat und Schutz

app.post("/api/duels/:id/chat", async (c) => {
  const { duel, side } = await current(c);
  const { allow } = await body(c, z.strictObject({ allow: z.boolean() }));
  await allowChat(c.env.DB, duel, side, allow);
  return c.json(await answerWithDuel(c, duel.id));
});

app.get("/api/duels/:id/messages", async (c) => {
  const { duel, side } = await current(c);
  const after = z.coerce.number().int().min(0).catch(0).parse(c.req.query("after"));
  return c.json({ messages: await listMessages(c.env.DB, duel, side, after, languageOf(c)), chat: await chatState(c.env.DB, duel, side) });
});

app.post("/api/duels/:id/messages", async (c) => {
  const { duel, side } = await current(c);
  const message = await body(
    c,
    z.union([
      z.strictObject({ text: z.string().trim().min(1).max(300), questionId: z.string().optional() }),
      z.strictObject({ quick: z.enum(quickMessages), questionId: z.string().optional() }),
    ]),
  );
  await sendMessage(c.env.DB, duel, side, message, languageOf(c));
  inBackground(c, pushMessage(c.env, duel, side));
  return c.json({ ok: true });
});

app.post("/api/duels/:id/block", async (c) => {
  const { duel, side } = await current(c);
  await block(c.env.DB, duel, side);
  return c.json(await answerWithDuel(c, duel.id));
});

app.post("/api/duels/:id/report", async (c) => {
  const { duel, side } = await current(c);
  const input = await body(
    c, z.strictObject({ messageId: z.number().int().optional(), questionId: z.string().optional(), reason: z.enum(reportReasons), note: z.string().trim().max(500).optional() }),
  );
  const { mail } = await report(c.env, new URL(c.req.url).origin, duel, side, input);
  inBackground(c, mail);
  return c.json({ ok: true });
});

app.notFound((c) => c.json({ error: "nicht-gefunden" }, 404));

app.onError((error, c) => {
  if (error instanceof ApiError) return c.json({ error: error.code }, error.status);
  console.error(error);
  return c.json({ error: "serverfehler" }, 500);
});

export default {
  fetch: app.fetch,
  async scheduled(controller, env) {
    const now = controller.scheduledTime;
    // Erst das Pflichtprogramm. Scheitert eine Mitteilung, ist trotzdem alles gelöscht.
    await deleteOldData(env.DB, now);
    const ended = await expireDuels(env.DB, now);
    await pushExpired(env, ended);
    await remindPlayers(env, now);
  },
} satisfies ExportedHandler<Env>;
