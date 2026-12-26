# Quizkrake

Quiz-App für das iPhone: 5 Runden mit je 3 Fragen aus 8 Kategorien.

**Stand:** Spiel gegen den Computer. Dazu Duelle gegen Menschen mit Chat, Moderation und einmaligem Kauf. Server: `server/README.md`.

## Aufbau

- `QuizCore/`: Spielregeln, Computergegner und Testfragen, ohne Oberfläche
- `Quizkrake/`: die App in SwiftUI, ab iOS 18
- `QuizkrakeUITests/`: spielt die App im Simulator durch und macht Screenshots

## Bauen und testen

`Quizkrake.xcodeproj` mit Xcode 16 oder neuer öffnen. Die Regeln allein testet
`swift test --package-path QuizCore`.

Bei jedem Pull Request baut und testet GitHub Actions die App auf einem Mac.
Die Screenshots liegen dort als Artefakt `screenshots`.

Die Fragen in `testfragen.json` sind Entwürfe zum Ausprobieren und noch nicht redaktionell geprüft.
