import { Hono, type Context } from "hono";
import { createAuth } from "./auth.ts";
import type { Env } from "./env.ts";
import { loadProfile, profileSchema, saveProfile } from "./profile.ts";

type App = { Bindings: Env; Variables: { userId: string } };

const app = new Hono<App>();

// Die eigene Adresse kommt aus der Anfrage. Cloudflare stellt nur Anfragen an die eingerichteten Adressen zu.
const authFor = (c: Context<App>) =>
  createAuth(c.env, new URL(c.req.url).origin, (work) => c.executionCtx.waitUntil(work));

app.get("/health", (c) => c.json({ ok: true }));

app.on(["GET", "POST"], "/api/auth/*", (c) => authFor(c).handler(c.req.raw));

app.use("/api/profile", async (c, next) => {
  const session = await authFor(c).api.getSession({ headers: c.req.raw.headers });
  if (!session) return c.json({ error: "nicht-angemeldet" }, 401);
  c.set("userId", session.user.id);
  await next();
});

app.get("/api/profile", async (c) => c.json({ profile: await loadProfile(c.env.DB, c.get("userId")) }));

app.put("/api/profile", async (c) => {
  const parsed = profileSchema.safeParse(await c.req.json().catch(() => null));
  if (!parsed.success) {
    return c.json({ error: "ungueltig", fields: [...new Set(parsed.error.issues.map((issue) => issue.path.join(".")))] }, 400);
  }
  await saveProfile(c.env.DB, c.get("userId"), parsed.data);
  return c.json({ profile: parsed.data });
});

app.onError((error, c) => {
  console.error(error);
  return c.json({ error: "serverfehler" }, 500);
});

export default app;
