# Courtside

Persönliche iPhone-App für den deutschen Profi-Basketball: easyCredit BBL, ProA, ProB und Toyota 1. DBBL an einem Ort. Mit Favoriten, Live-Spielständen, Hallen, Tickets und „Spiele in meiner Nähe“.

„Courtside“ ist ein Arbeitstitel.

- Plan und Phasen: [`PLAN.md`](PLAN.md)
- Datenquellen (Phase 0): [`docs/data-sources.md`](docs/data-sources.md)
- Stammdaten pflegen: [`docs/clubs-json.md`](docs/clubs-json.md)
- Änderungen pro Phase: [`CHANGELOG.md`](CHANGELOG.md)

## Status

Phase 1 – Grundgerüst, Stammdaten, Onboarding.

## Aufbau

```
Courtside.xcodeproj           Xcode-Projekt (iOS 17+, Swift 6)
Courtside/
  App/                        App-Einstieg, Tab-Navigation, Preview-Daten
  Features/                   Onboarding, MyGames, Nearby, Leagues, News, Settings
  Data/Static/                Laden von clubs.json
  Data/Persistence/           SwiftData (gespeicherte Auswahl)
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

## Secrets

API-Keys gehören in `Secrets.xcconfig` (nicht eingecheckt, siehe `.gitignore`). Vorlage: `Secrets.example.xcconfig`. Ab Phase 2 relevant.
