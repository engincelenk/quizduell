# Quizkrake-Server

Cloudflare Worker mit D1-Datenbank: Anmeldung mit Apple oder E-Mail-Code, Profil, Duelle, Chat, Moderation, Kaufprüfung und die Pflichtseiten `/datenschutz`, `/regeln`, `/hilfe` und `/impressum`.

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
TEST_DUELS=1
```

## Online stellen

Der Workflow `server-deploy.yml` läuft nur, wenn sich die Datei `server/DEPLOY` ändert, und das erst nach ausdrücklicher Freigabe. Er legt beim ersten Mal die Datenbank in der EU an, spielt die Migrationen ein und erzeugt `AUTH_SECRET`.

Nötige GitHub-Secrets: `CLOUDFLARE_API_TOKEN`, `RESEND_API_KEY`, `MAIL_FROM` (nur die Absenderadresse).

Freiwillig, aber vor dem App Store nötig:

- `CONTACT_EMAIL`: öffentliche Kontaktadresse, bekommt auch die Meldungen aus dem Chat
- `OPERATOR`: Name und Anschrift für Impressum und Datenschutz
- `REVIEW_CODE`: fester Code mit 6 Ziffern für das Prüfkonto `pruefung@quizkrake.invalid`
- `APPLE_TEAM_ID`, `APPLE_KEY_ID`, `APPLE_PRIVATE_KEY`: Schlüssel für „Sign in with Apple“, widerruft die Anmeldung beim Löschen des Kontos

## Offen vor dem App Store

- `TEST_DUELS` in `server-deploy.yml` entfernen. Es erlaubt allen ein Duell gegen den Testgegner.
- CPU-Zeit messen: Der Gratis-Tarif erlaubt 10 ms je Anfrage

Ändert sich `src/auth.ts`, zeigt `node scripts/schema.ts` das nötige Tabellenschema.
