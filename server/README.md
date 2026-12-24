# Quizkrake-Server

Cloudflare Worker mit D1-Datenbank: Anmeldung mit Apple oder E-Mail-Code, Profil, Konto löschen.

**Noch nirgends veröffentlicht.** Deployt wird erst nach ausdrücklicher Freigabe.

## Lokal testen

```sh
npm ci
npm test
npm run check
```

Zum Ausprobieren `.dev.vars` anlegen, dann `npx wrangler d1 migrations apply quizkrake --local` und `npm run dev`:

```
AUTH_SECRET=<mindestens 32 zufällige Zeichen>
LOG_LOGIN_CODES=1
```

## Vor dem ersten Deployment

- D1-Datenbank in der EU anlegen und ihre ID in `wrangler.jsonc` eintragen
- `BASE_URL` und `MAIL_FROM` auf die echte Domain setzen
- Geheimnisse `AUTH_SECRET` und `RESEND_API_KEY` per `wrangler secret put` setzen
- Apple-Token beim Löschen des Kontos widerrufen. Apple verlangt das, dafür fehlt noch der Schlüssel aus dem Developer-Konto
- CPU-Zeit messen: Der Gratis-Tarif erlaubt 10 ms je Anfrage

Ändert sich `src/auth.ts`, zeigt `node scripts/schema.ts` das nötige Tabellenschema.
