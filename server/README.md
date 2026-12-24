# Quizkrake-Server

Cloudflare Worker mit D1-Datenbank: Anmeldung mit Apple oder E-Mail-Code, Profil, Konto löschen.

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

## Online stellen

Der Workflow `server-deploy.yml` läuft nur, wenn sich die Datei `server/DEPLOY` ändert, und das erst nach ausdrücklicher Freigabe. Er legt beim ersten Mal die Datenbank in der EU an, spielt die Migrationen ein und erzeugt `AUTH_SECRET`.

Nötige GitHub-Secrets: `CLOUDFLARE_API_TOKEN`, `RESEND_API_KEY`, `MAIL_FROM` (nur die Absenderadresse).

## Offen vor dem App Store

- Apple-Token beim Löschen des Kontos widerrufen. Apple verlangt das, dafür fehlt noch der Schlüssel aus dem Developer-Konto
- CPU-Zeit messen: Der Gratis-Tarif erlaubt 10 ms je Anfrage

Ändert sich `src/auth.ts`, zeigt `node scripts/schema.ts` das nötige Tabellenschema.
