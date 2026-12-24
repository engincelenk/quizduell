import { Hono, type Context } from "hono";
import { bodyLimit } from "hono/body-limit";
import { z } from "zod";
import { keepAppleToken } from "./apple.ts";
import { createAuth, reviewEmail } from "./auth.ts";
import { allowChat, block, chatState, deleteOldData, listMessages, quickMessages, report, reportReasons, sendMessage, unblockAll } from "./chat.ts";
import {
  choose, describeDuel, duelsUsed, expireDuels, findDuel, freeDuels, joinFriend, listDuels, playTestOpponent, recordAnswer,
  rematch, resign, showQuestion, spillInk, startRandom, startTest, startWithFriend, type DuelRow, type Side,
} from "./duel.ts";
import type { Env } from "./env.ts";
import { ApiError } from "./errors.ts";
import { isOffensive } from "./filter.ts";
import { moderation } from "./moderation.ts";
import { pages } from "./pages.ts";
import { loadProfile, profileSchema, saveProfile } from "./profile.ts";
import { pushMessage, pushProgress, remindPlayers } from "./push.ts";
import { categories } from "./questions.ts";
import { isUnlocked, savePurchase } from "./purchase.ts";

type App = { Bindings: Env; Variables: { userId: string; email: string } };
type C = Context<App>;

const app = new Hono<App>();

// Die eigene Adresse kommt aus der Anfrage. Cloudflare stellt nur Anfragen an die eingerichteten Adressen zu.
const authFor = (c: C) => createAuth(c.env, new URL(c.req.url).origin, (work) => c.executionCtx.waitUntil(work));

async function body<T extends z.ZodType>(c: C, schema: T): Promise<z.infer<T>> {
  const parsed = schema.safeParse(await c.req.json().catch(() => null));
  if (!parsed.success) throw new ApiError(400, "ungueltig");
  return parsed.data;
}

app.get("/health", (c) => c.json({ ok: true }));
app.route("/meldung", moderation);
app.route("/", pages);

app.use("/api/*", bodyLimit({ maxSize: 64 * 1024 }));
app.on(["GET", "POST"], "/api/auth/*", (c) => authFor(c).handler(c.req.raw));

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
  const [profile, apple, chatEnabled, used, unlocked] = await Promise.all([
    loadProfile(db, userId),
    db.prepare("SELECT 1 FROM account WHERE userId = ? AND providerId = 'apple'").bind(userId).first(),
    db.prepare("SELECT chat_enabled FROM settings WHERE user_id = ?").bind(userId).first<number>("chat_enabled"),
    duelsUsed(db, userId),
    isUnlocked(db, userId),
  ]);
  return c.json({
    profile,
    account: {
      login: apple ? "apple" : "email", email: c.get("email"), chatEnabled: chatEnabled !== 0,
      freeDuelsLeft: Math.max(0, freeDuels - used), unlocked, testDuels: mayTest(c),
    },
  });
});

app.put("/api/profile", async (c) => {
  const parsed = profileSchema.safeParse(await c.req.json().catch(() => null));
  if (!parsed.success) {
    return c.json({ error: "ungueltig", fields: [...new Set(parsed.error.issues.map((issue) => issue.path.join(".")))] }, 400);
  }
  if (isOffensive(parsed.data.nickname)) throw new ApiError(422, "beleidigend");
  await saveProfile(c.env.DB, c.get("userId"), parsed.data);
  return c.json({ profile: parsed.data });
});

app.put("/api/settings", async (c) => {
  const { chatEnabled, favorites } = await body(
    c, z.strictObject({ chatEnabled: z.boolean().optional(), favorites: z.array(z.enum(categories)).max(categories.length).optional() }),
  );
  await c.env.DB
    .prepare(
      `INSERT INTO settings (user_id, chat_enabled, favorites) VALUES (?1, coalesce(?2, 1), coalesce(?3, '[]'))
       ON CONFLICT (user_id) DO UPDATE SET chat_enabled = coalesce(?2, chat_enabled), favorites = coalesce(?3, favorites)`,
    )
    .bind(c.get("userId"), chatEnabled === undefined ? null : Number(chatEnabled), favorites ? JSON.stringify(favorites) : null)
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
  await c.env.DB
    .prepare("INSERT INTO device VALUES (?1, ?2, ?3) ON CONFLICT (token) DO UPDATE SET user_id = ?2")
    .bind(token, c.get("userId"), Date.now())
    .run();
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
  return { ...(await describeDuel(c.env.DB, duel, side)), chat: await chatState(c.env.DB, duel, side) };
}

async function current(c: C): Promise<{ duel: DuelRow; side: Side }> {
  await expireDuels(c.env.DB, Date.now(), c.get("userId"));
  return findDuel(c.env.DB, c.req.param("id")!, c.get("userId"));
}

app.get("/api/duels", async (c) => {
  await expireDuels(c.env.DB, Date.now(), c.get("userId"));
  return c.json({ duels: await listDuels(c.env.DB, c.get("userId")) });
});

app.post("/api/duels", async (c) => {
  const { kind, duelId } = await body(
    c, z.strictObject({ kind: z.enum(["zufall", "freund", "test", "revanche"]), duelId: z.string().optional() }),
  );
  const [env, userId] = [c.env, c.get("userId")];
  await expireDuels(env.DB, Date.now(), userId);
  if (kind === "test" && !mayTest(c)) throw new ApiError(403, "nicht-erlaubt");
  if (kind === "revanche" && !duelId) throw new ApiError(400, "ungueltig");
  const id =
    kind === "zufall" ? await startRandom(env, userId)
    : kind === "freund" ? await startWithFriend(env, userId)
    : kind === "test" ? await startTest(env, userId)
    : await rematch(env, userId, duelId!);
  return c.json(await answerWithDuel(c, id));
});

app.post("/api/duels/join", async (c) => {
  const { code } = await body(c, z.strictObject({ code: z.string().max(20) }));
  return c.json(await answerWithDuel(c, await joinFriend(c.env, c.get("userId"), code)));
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
  const question = await showQuestion(c.env.DB, duel, side);
  return c.json({ question, duel: await answerWithDuel(c, duel.id) });
});

app.post("/api/duels/:id/answer", async (c) => {
  const { duel, side } = await current(c);
  const { questionId, answer } = await body(c, z.strictObject({ questionId: z.string(), answer: z.string().nullable() }));
  const { duel: after, ...solution } = await recordAnswer(c.env.DB, duel, side, answer, questionId);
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
  return c.json({ messages: await listMessages(c.env.DB, duel, side, after), chat: await chatState(c.env.DB, duel, side) });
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
  await sendMessage(c.env.DB, duel, side, message);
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
    c, z.strictObject({ messageId: z.number().int().optional(), questionId: z.string().optional(), reason: z.enum(reportReasons) }),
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
    await expireDuels(env.DB, controller.scheduledTime);
    await remindPlayers(env, controller.scheduledTime);
    await deleteOldData(env.DB, controller.scheduledTime);
  },
} satisfies ExportedHandler<Env>;
