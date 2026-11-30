# Changelog

## Phase 1 – Grundgerüst, Stammdaten, Onboarding

- Xcode-Projekt `Courtside.xcodeproj` (iOS 17+, Swift 6, nur iPhone, Hochformat) mit Ordnern `App/`, `Features/`, `Data/Static/`, `Data/Persistence/`, `Resources/`. Xcode übernimmt neue Dateien in diesen Ordnern automatisch.
- Lokales Swift-Paket `Packages/CourtsideCore`: Modelle (`LeagueID`, `League`, `Venue`, `Club`, `UserPreferences`, `AreaAlertSettings`), `StaticDataStore`, `StaticDataValidator` und die Onboarding-Auswahllogik. Läuft ohne iOS-Frameworks und damit auch per `swift test`.
- `clubs.json`: Schema, alle vier Ligen, 46 Clubs (BBL, ProA, DBBL) mit TheSportsDB-IDs. Alle Hallen und URLs offen (`todo`). Pflegehinweise in `docs/clubs-json.md`.
- Validator-Test prüft die echte `clubs.json` (eindeutige IDs, Liga und Halle vorhanden, Koordinaten in Deutschland, gültige URLs, Farben, PLZ).
- Onboarding: Ligen wählen → Clubs wählen (gruppiert, Suche ohne Rücksicht auf Groß-/Kleinschreibung, Umlaute und ß, „Alle auswählen“) → Standortfreigabe erklären (optional).
- Auswahl wird in SwiftData gespeichert (als JSON, damit neue Felder keine Migration brauchen). Unter Einstellungen erneut bearbeitbar.
- Tabs „Meine Spiele“ (zeigt vorerst die Favoriten), „In der Nähe“, „Ligen“, „News“ (Platzhalter) und „Einstellungen“.
- SwiftUI-Previews für jeden Screen mit erfundenen Beispieldaten (nur in Debug-Builds).

Geprüft: `swift test` im Paket, 28 Tests grün, keine Compiler-Warnungen (Swift 6.4.3, Linux).

Nicht geprüft: Die App selbst ist nicht gebaut. Build ohne Warnungen und die Abnahme (frischer Start → Onboarding → Auswahl bleibt nach Neustart erhalten) müssen in Xcode auf dem Mac erfolgen.

Abweichungen vom Plan:
- Modelle liegen im Paket `CourtsideCore` statt in `Models/`, damit die Tests ohne Xcode laufen.
- `Venue`-Felder und `Club.shortName` sind optional, weil fehlende Stammdaten `null` bleiben müssen. Beide haben zusätzlich ein Feld `todo`.
- Ligakarten zeigen ein neutrales Kürzel statt Logos (Markenrechte, PLAN.md § 8).
- Bundle-ID vorläufig `de.courtside.app`.

Offen:
- `clubs.json` befüllen: offizielle Clubnamen, Hallen, Adressen, Koordinaten, Ticket- und Feed-URLs, fehlende DBBL-Clubs, ProB-Clubs.
- App-Icon fehlt.
- Ordner `Data/Providers/` kommt mit Phase 2.

## Phase 0 – Datenquellen-Spike (in Arbeit)

- `docs/data-sources.md`: erster Entwurf mit Abdeckung pro Liga, Feldern, Kosten und Rechtelage DBBL.
- TheSportsDB v1 getestet: BBL (4441), ProA (5132) und DBBL (5787) mit Saison 2026-2027 vorhanden, **ProB fehlt**.
- `tools/data-spike.sh`: Abrufskript für beide Anbieter, nutzt API-Keys aus Umgebungsvariablen.
- `Secrets.example.xcconfig` als Vorlage.

- API-Basketball mit Free-Key getestet: Liga-IDs 40 (BBL), 41 (DBBL), 42 (ProA), 43 (ProB) bestätigt; Viertelergebnisse vorhanden.
- **Empfehlung:** API-Basketball (Pro-Tarif) für BBL, ProA und DBBL; ProB vorerst „nur Termine“, weil dort keine Saison 2026-2027 angelegt ist. TheSportsDB als Ersatzquelle.

Offen:
- Upgrade auf API-Basketball Pro, dann Live-Aktualisierung an einem echten Spieltag messen und Vollständigkeit 2026-2027 prüfen.
- ProB nach dem Upgrade erneut prüfen.
- Offizielle Quelle für den ProB-Spielplan (Fallback) klären.
