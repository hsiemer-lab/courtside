# Courtside

Persönliche iPhone-App für den deutschen Profi-Basketball: easyCredit BBL, ProA, ProB und Toyota 1. DBBL an einem Ort. Mit Favoriten, Live-Spielständen, Hallen, Tickets und „Spiele in meiner Nähe“.

„Courtside“ ist ein Arbeitstitel.

- Plan und Phasen: [`PLAN.md`](PLAN.md)
- Datenquellen (Phase 0): [`docs/data-sources.md`](docs/data-sources.md)
- Stammdaten pflegen: [`docs/clubs-json.md`](docs/clubs-json.md), besondere Orte: [`docs/places-json.md`](docs/places-json.md)
- Änderungen pro Phase: [`CHANGELOG.md`](CHANGELOG.md)

## Status

Phase 3 – „In der Nähe“ mit Basketball-Orten.

## Aufbau

```
Courtside.xcodeproj           Xcode-Projekt (iOS 17+, Swift 6)
Config/Base.xcconfig          bindet Secrets.xcconfig ein
Courtside/
  App/                        App-Einstieg, Tab-Navigation, Preview-Daten
  Features/                   Onboarding, MyGames, Nearby, Leagues, News, Settings
  Data/                       GameRepository (Cache + Abruf)
  Data/Static/                Laden von clubs.json
  Data/Persistence/           SwiftData (Auswahl, Spiele, Tabellen, Abrufzeiten)
  Data/Providers/             API-Key und Anbieter pro Liga
  Shared/                     Wiederverwendbare Views (GameRow, Halle, Safari, Kalender)
  Resources/                  clubs.json, Assets
Packages/CourtsideCore/       Modelle, Validator, Onboarding-Logik (ohne UI, mit Tests)
tools/data-spike.sh           Abrufe bei den Datenanbietern (Phase 0)
```

## Starten

1. `Courtside.xcodeproj` in Xcode 16 oder neuer öffnen.
2. Unter *Signing & Capabilities* dein Team wählen (ein kostenloser Apple-Account reicht zum Testen).
3. iPhone oder Simulator wählen und starten.

## Tests

Die Logik-Tests (Modelle, `clubs.json`-Validator, Onboarding-Auswahl) laufen ohne Xcode-Projekt:

```bash
cd Packages/CourtsideCore && swift test
```

In Xcode: `Packages/CourtsideCore/Package.swift` öffnen und mit ⌘U testen.

## API-Key

1. `Secrets.example.xcconfig` nach `Secrets.xcconfig` kopieren (die Datei ist in `.gitignore`).
2. Hinter `API_BASKETBALL_KEY =` deinen Key von api-sports.io eintragen, ohne Anführungszeichen.
3. App neu bauen. In Einstellungen → Datenquelle steht dann „API-Key: hinterlegt“.

Der Free-Plan von API-Basketball liefert die laufende Saison nicht; dafür ist der Pro-Tarif nötig. Ohne Key oder für Tests gibt es in Debug-Builds unter Einstellungen den Schalter „Demo-Daten verwenden“ (erfundene Spiele, deutlich markiert).
