# PLAN.md – „Courtside“: Deutsche Basketball-App (persönliche Version)

> **Für Codex:** Dieses Dokument ist die verbindliche Arbeitsgrundlage. Arbeite die Phasen in Reihenfolge ab. Erledige pro Durchlauf genau eine Phase, prüfe sie gegen die Abnahmekriterien und stoppe dann für ein Review. Code, Bezeichner und Kommentare auf Englisch, UI-Texte auf Deutsch.
> Arbeitstitel „Courtside“ ist ein Platzhalter und darf später ersetzt werden.

---

## 1. Ziel

Eine iPhone-App, die den deutschen Profi-Basketball (Männer und Frauen) an einem Ort bündelt:

- **Ligen:** easyCredit BBL, BARMER 2. Basketball Bundesliga ProA und ProB, Toyota 1. DBBL (Frauen). Weitere Ligen (2. DBBL, BBL-Pokal) sollen später ohne Umbau ergänzt werden können.
- **Personalisierung:** Beim ersten Start wählt der Nutzer Ligen und Clubs aus (wie „Mein kicker“).
- **Pro Spiel:** Termin, Halle mit Adresse und Karte, Ticket-Link, Live-Spielstand, Endergebnis, Berichte/News.
- **„Spiele in meiner Nähe“:** Der Nutzer reist viel. Die App zeigt alle Spiele aller Ligen im Umkreis des aktuellen Standorts oder eines frei gewählten Reiseziels, in einem wählbaren Zeitraum, unabhängig von den Favoriten.
- **Area-Alarm (optional):** Push-Hinweis „Heute in deiner Nähe: ProA-Spiel X gegen Y, 19:30 Uhr, 23 km. Spontan Tickets holen?“ mit direktem Ticket-Button. Gefiltert nach den Ligen und Favoriten, die der Nutzer für den Alarm auswählt.

**Phase-1-Zielgruppe ist genau ein Nutzer (der Auftraggeber).** Kein App-Store-Release, kein Login, keine Nutzerverwaltung. Architektur aber so sauber, dass eine spätere Vermarktung möglich bleibt (Datenquellen austauschbar, keine harten Abhängigkeiten).

## 2. Technische Eckpunkte

| Thema | Entscheidung |
|---|---|
| Plattform | iOS 17+, iPhone, SwiftUI, Swift 6 (strict concurrency) |
| Architektur | MVVM mit `@Observable`, Feature-Ordner, Protokolle für alle Datenquellen |
| Persistenz | SwiftData (Favoriten, Einstellungen, Cache von Spielen und News) |
| Standort | CoreLocation (When-In-Use), MapKit für Karte und Distanz |
| Kalender | EventKit („Spiel in Kalender eintragen“) |
| Web | `SFSafariViewController` für Tickets und Berichte |
| Benachrichtigungen | Phase 4: lokale Notifications + Background App Refresh. Echte Push-Nachrichten erst mit Backend (Phase 7) |
| Abhängigkeiten | Möglichst keine Third-Party-Pakete. Falls nötig, via Swift Package Manager mit Begründung im PR |
| Secrets | API-Keys in `Secrets.xcconfig`, in `.gitignore`, Vorlage `Secrets.example.xcconfig` einchecken |
| Tests | XCTest bzw. Swift Testing für Parser, Mapper, Distanz- und Filterlogik. Netzwerk wird über Mock-Provider getestet |

## 3. Datenstrategie (wichtigster Punkt)

Es gibt **keine offizielle, frei nutzbare API** der Ligen. Die DBBL hat ihre Daten- und Streamingrechte im November 2026 exklusiv an FeedConstruct vergeben, die BBL betreibt eine eigene Datenplattform. Für die **private** Nutzung bauen wir deshalb auf einem kommerziellen Sportdaten-Anbieter mit günstigem Einstiegstarif auf und kapseln ihn hinter einem Protokoll, damit er später gegen eine lizenzierte Quelle getauscht werden kann.

### 3.1 Drei Datenarten, drei Quellen

1. **Dynamische Spieldaten** (Spielplan, Live-Stand, Viertel, Endergebnis, Tabelle) → externer Provider über `GameDataProvider`.
2. **Stammdaten** (Clubs, Hallen, Adressen, Koordinaten, Ticket-URLs, News-Feeds, Vereinsfarben) → kuratierte Datei `Resources/clubs.json` im Bundle. Sie wird manuell gepflegt und ändert sich nur einmal pro Saison.
3. **Berichte/News** → RSS-/Atom-Feeds der Ligen und Clubs über `NewsProvider`. Es werden **nur Überschrift, Teaser, Bild und Link** angezeigt, der Artikel öffnet im `SFSafariViewController`. Keine Volltexte kopieren (Urheberrecht).

### 3.2 Provider-Kandidaten (Phase 0 prüfen)

| Kandidat | Warum | Zu prüfen |
|---|---|---|
| **API-Basketball (api-sports.io)** | Günstiger Pro-Tarif (ca. 10 $/Monat), Livescore, viele europäische Ligen | Sind BBL, ProA **und** DBBL abgedeckt? Wie schnell kommen Live-Daten? |
| **TheSportsDB** (Premium, ca. 9 $/Monat) | ProA ist gelistet, Livescores alle ~2 Minuten in v2 | BBL- und DBBL-Abdeckung, Vollständigkeit der Spielpläne |
| Fallback: Stammdaten-Spielplan | Ligen veröffentlichen Gesamtspielpläne (z. B. BBL als PDF) | Nur Termine, keine Live-Daten |

Der Provider wird **nicht** fest verdrahtet. Mapping auf eigene Modelle passiert in einer `ProviderAdapter`-Schicht. Pro Liga darf ein anderer Provider genutzt werden (`[LeagueID: GameDataProvider]`).

### 3.3 Abgleich Provider ↔ Stammdaten

Provider-Team-IDs werden in `clubs.json` pro Club hinterlegt (`providerIds: { "apiBasketball": 1234 }`). Halle und Ticket-URL kommen immer aus `clubs.json`, auch wenn der Provider eigene Venue-Daten liefert. Ausnahme: Spiel findet laut Provider in einer anderen Halle statt, dann Provider-Halle anzeigen und markieren.

## 4. Datenmodell

```swift
enum LeagueID: String, Codable, CaseIterable { case bbl, proA, proB, dbbl1 }   // erweiterbar

struct League: Identifiable, Codable { id: LeagueID; name: String; shortName: String; gender: Gender; season: String }

struct Venue: Identifiable, Codable {
    id: String; name: String; street: String; postalCode: String; city: String
    latitude: Double; longitude: Double
}

struct Club: Identifiable, Codable {
    id: String; name: String; shortName: String; league: LeagueID
    venueId: String; website: URL?; ticketURL: URL?; newsFeedURL: URL?
    logoAsset: String?; primaryColorHex: String?
    providerIds: [String: Int]
}

enum GameStatus: Codable { case scheduled, live(period: Int, clock: String?), halftime, finished, postponed, cancelled }

struct Game: Identifiable, Codable {
    id: String; league: LeagueID; season: String; round: Int?
    homeClubId: String; awayClubId: String; tipOff: Date
    venueId: String?; status: GameStatus
    homeScore: Int?; awayScore: Int?; periodScores: [PeriodScore]
    lastUpdated: Date
}

struct NewsItem: Identifiable, Codable { id: String; clubId: String?; league: LeagueID?; title: String; teaser: String?; imageURL: URL?; url: URL; published: Date; source: String }

struct UserPreferences { selectedLeagues: Set<LeagueID>; favoriteClubIds: Set<String>; nearbyRadiusKm: Int /* Standard 75 */; notifyOnTipOff: Bool; notifyOnFinal: Bool; areaAlert: AreaAlertSettings }

struct AreaAlertSettings: Codable {
    var isEnabled: Bool = false                 // standardmäßig aus, explizit einschalten
    var radiusKm: Int = 50
    var leagues: Set<LeagueID> = [.proA, .proB] // Ligen, bei denen jedes Spiel im Radius meldet
    var includeFavoritesAlways: Bool = true     // Favoriten melden immer, egal welche Liga
    var notifyHour: Int = 10                    // Uhrzeit für den Tageshinweis
    var quietOnHomeLocation: Bool = false       // optional: am Wohnort nicht melden
}
```

Protokolle:

```swift
protocol GameDataProvider: Sendable {
    func schedule(league: LeagueID, season: String) async throws -> [Game]
    func liveGames(leagues: Set<LeagueID>) async throws -> [Game]
    func game(id: String) async throws -> Game
    func standings(league: LeagueID, season: String) async throws -> [StandingRow]
}
protocol NewsProvider: Sendable { func news(for clubs: [Club]) async throws -> [NewsItem] }
protocol StaticDataStore { var leagues: [League] { get }; var clubs: [Club] { get }; var venues: [Venue] { get } }
```

## 5. Screens

1. **Onboarding** (nur beim ersten Start, später unter Einstellungen erneut aufrufbar)
   - Schritt 1: Ligen wählen (Mehrfachauswahl, Karten mit Logo).
   - Schritt 2: Clubs der gewählten Ligen wählen, gruppiert nach Liga, mit Suche und „Alle auswählen“.
   - Schritt 3: Standortfreigabe erklären („für Spiele in deiner Nähe“), Freigabe ist optional.
2. **Tab „Meine Spiele“** – Feed der Favoriten: oben Live-Spiele, dann „Heute“, „Nächste Spiele“, „Letzte Ergebnisse“. Pull-to-refresh.
3. **Tab „In der Nähe“** – Umschalter Liste/Karte. Standort = aktuelles GPS **oder** frei gesuchter Ort (MKLocalSearch, z. B. „Hamburg“ für eine geplante Reise). Filter: Radius (25/50/75/100/150 km), Zeitraum (heute, dieses Wochenende, 7 Tage, eigener Zeitraum), Ligen. Liste sortiert nach Datum, mit Distanz in km.
4. **Tab „Ligen“** – Pro Liga: Spieltag-Ansicht, Tabelle, alle Clubs.
5. **Spieldetail** – Teams mit Logo, Status und Score (live aktualisiert), Viertelergebnisse, Halle mit Adresse und Mini-Karte, Buttons: „Tickets“, „Route“ (Apple Karten), „In Kalender“, „Teilen“. Darunter passende News beider Clubs.
6. **Clubseite** – Spielplan des Clubs, Halle, Website, Tickets, News, Favorit an/aus.
7. **Tab „News“** – Feed aller Favoriten-Clubs und gewählten Ligen.
8. **Einstellungen** – Favoriten ändern, Standard-Radius, Benachrichtigungen, **Area-Alarm** (siehe Phase 4b), Datenquelle/Diagnose (letzter Abruf, Fehler), Hinweis auf Datenquellen.

## 6. Phasen mit Abnahmekriterien

### Phase 0 – Datenquellen-Spike (vor jeglichem UI)
- Kleines Swift-Kommandozeilen-Target oder Playground `DataSpike`, der für jeden Kandidaten aus 3.2 Ligen sucht und Spielplan, Live-Endpunkt und ein Spiel der aktuellen Saison 2026/27 abruft.
- Ergebnis als `docs/data-sources.md`: Abdeckung pro Liga (BBL/ProA/DBBL), Felder, Aktualisierungsrate live, Rate-Limits, Kosten, Beispiel-JSON.
- ProB ausdrücklich mitprüfen. Sie wird bei vielen Anbietern schwächer abgedeckt als BBL und ProA.
- **Abnahme:** Klare Empfehlung, welcher Provider pro Liga genutzt wird. Wenn eine Liga nirgends live abgedeckt ist, dokumentieren und Fallback nennen (nur Termine).
- *Benötigt vom Auftraggeber:* API-Key(s) für die Testkonten.

### Phase 1 – Grundgerüst, Stammdaten, Onboarding
- Xcode-Projekt, Ordnerstruktur (`App/`, `Features/…`, `Data/Providers/`, `Data/Static/`, `Models/`, `Resources/`), SwiftData-Container, Tab-Navigation mit Platzhaltern.
- `clubs.json`-Schema plus Validator-Test (jeder Club hat Liga und Halle, Koordinaten in Deutschland, URLs gültig).
- **Wichtig:** Codex erfindet **keine** Adressen, Koordinaten oder URLs. Fehlende Werte als `null` mit `"todo": true` eintragen. Die Datei wird vom Auftraggeber befüllt bzw. geprüft.
- Onboarding vollständig, Auswahl wird gespeichert.
- **Abnahme:** Frischer Start → Onboarding → Auswahl bleibt nach App-Neustart erhalten. Validator-Test läuft.

### Phase 2 – Spielplan, Feed, Spieldetail
- Provider-Adapter laut Phase-0-Empfehlung, Mock-Provider für Previews und Tests.
- Caching in SwiftData. Spielplan max. 1× pro 12 h neu laden, Ergebnisse vergangener Spiele nicht erneut abrufen.
- „Meine Spiele“, „Ligen“ (Spieltag + Tabelle), Spieldetail, Clubseite.
- Tickets-Button öffnet `ticketURL`, sonst Website, sonst ausgeblendet. Route über Apple Karten, Kalendereintrag über EventKit (Titel „Heim – Gast“, Ort = Halle, Dauer 2 h 15 min, Erinnerung 2 h vorher).
- Zeiten immer in `Europe/Berlin` anzeigen.
- **Abnahme:** Alle Spiele der Favoriten der Saison 2026/27 werden korrekt mit Halle angezeigt. Offline-Start zeigt gecachte Daten mit Hinweis „Stand: …“.

### Phase 3 – „In der Nähe“
- Standort per CoreLocation oder Ortssuche, Distanz per Luftlinie (`CLLocation.distance`), optional Fahrzeit über `MKDirections` nur im Spieldetail.
- Zeigt Spiele **aller** Ligen im Radius, nicht nur Favoriten. Favoriten werden hervorgehoben.
- Karte mit Hallen-Pins, Pin zeigt nächstes Spiel. Liste und Karte teilen denselben Filterzustand.
- Tests: Filterlogik (Radius, Zeitraum, Liga) mit festen Testdaten.
- **Abnahme:** Mit Standort Viersen und Radius 75 km erscheinen u. a. Spiele in Köln, Düsseldorf/Leverkusen-Umfeld, sofern im Zeitraum angesetzt. Manuell gesuchter Ort „München“ wechselt die Liste korrekt.

### Phase 4 – Live
- Live-Polling nur, wenn ein Spiel der sichtbaren Liste läuft oder in den nächsten 15 Minuten beginnt. Intervall je nach Provider (Standard 30 s im Vordergrund), Backoff bei Fehlern, Rate-Limit respektieren.
- Live-Badge, animierter Score-Wechsel, Viertelstände.
- Lokale Benachrichtigungen: „Spielbeginn“ (zeitgesteuert, zuverlässig) und „Endergebnis“ (über `BGAppRefreshTask`, Best Effort). Im UI klar kennzeichnen, dass Endergebnis-Pushes ohne Backend verspätet kommen können.
- **Abnahme:** Während eines echten Spieltags aktualisiert sich der Score ohne manuelles Neuladen. Keine Abrufe, wenn kein Spiel läuft (im Diagnose-Screen sichtbar).

### Phase 4b – Area-Alarm („Heute in deiner Nähe“)
- **Opt-in** unter Einstellungen → „Area-Alarm“. Beim Einschalten erklärt ein Screen, warum dafür die Standortfreigabe „Immer“ nötig ist. Ohne „Immer“ funktioniert der Alarm nur beim Öffnen der App (Banner im Feed statt Push).
- **Auswahl, was meldet:** Ligen-Schalter (Standard ProA + ProB), Schalter „Favoriten immer melden“, Radius (25/50/75/100 km), Uhrzeit für den Tageshinweis.
- **Auslöser:**
  1. Täglicher Check zur gewählten Uhrzeit per `BGAppRefreshTask` mit letztem bekannten Standort.
  2. Ortswechsel per `CLLocationManager.startMonitoringSignificantLocationChanges()` (akkuschonend, weckt die App bei Ortswechsel von einigen Kilometern). So wird auch gemeldet, wenn der Nutzer mittags in eine andere Stadt fährt.
- **Logik:** Spiele von heute mit Tip-off in der Zukunft (mind. 60 Min.), Halle im Radius, Liga in `leagues` **oder** Club in Favoriten (wenn `includeFavoritesAlways`). Jedes Spiel wird pro Tag höchstens einmal gemeldet (gemeldete Spiel-IDs in SwiftData speichern). Mehrere Treffer werden zu einer Benachrichtigung zusammengefasst („3 Spiele heute in deiner Nähe“).
- **Benachrichtigung:** Titel „Heute in deiner Nähe 🏀“, Text „ProA: Gladiators Trier – Gießen 46ers, 19:30 Uhr, Arena Trier, 23 km“. Notification-Actions: **„Tickets“** (öffnet `ticketURL` direkt), **„Route“** (Apple Karten), **„Details“** (Spieldetail in der App). Fehlt die Ticket-URL, Action „Club-Website“.
- Zusätzlich im Tab „Meine Spiele“ oben eine Karte „Heute in deiner Nähe“, solange ein solches Spiel ansteht.
- Tests: Filterlogik (Radius, Liga, Favoriten, bereits gemeldet, Spiel schon begonnen) mit festen Testdaten und simuliertem Datum/Standort.
- **Abnahme:** Mit simuliertem Standort (Xcode Location Simulation) und einem Testspiel heute im Radius kommt genau eine Benachrichtigung mit funktionierendem Ticket-Button. Erneuter Ortswechsel am selben Tag löst für dasselbe Spiel keine zweite Meldung aus. Alarm aus → keine Standortabfragen im Hintergrund.

### Phase 5 – News/Berichte
- RSS-/Atom-Parser (`XMLParser`), Feeds aus `clubs.json` und Liga-Feeds. Duplikate per URL entfernen, max. 30 Tage.
- Anzeige: Titel, Teaser (max. 200 Zeichen, aus dem Feed), Bild, Quelle, Datum. Tap öffnet Original.
- Wenn ein Club keinen Feed hat: Link „News auf der Club-Website“.
- **Abnahme:** News-Tab und Spieldetail zeigen aktuelle Meldungen der beteiligten Clubs. Keine Volltexte in der App gespeichert.

### Phase 6 – Komfort
- Home-Screen-Widget (WidgetKit): nächstes Favoritenspiel bzw. Live-Stand.
- Live Activity für ein ausgewähltes Spiel (lokal aktualisiert, solange App aktiv ist).
- Dark Mode, Dynamic Type, VoiceOver-Labels, Vereinsfarben als Akzente.
- **Abnahme:** Widget zeigt korrekte Daten. Accessibility-Audit in Xcode ohne kritische Fehler.

### Phase 7 – Optional: kleines Backend (Vorbereitung Vermarktung)
- Serverless-Dienst (z. B. Cloudflare Workers oder Vapor), der Provider-Daten abruft, cached und echte APNs-Pushes sowie Live-Activity-Updates verschickt. API-Key liegt dann nicht mehr in der App.
- Erst angehen, wenn Phasen 1–5 im Alltag funktionieren.

## 7. Qualitätsregeln für Codex

- Kein Force-Unwrap außerhalb von Tests und Previews. Fehler sichtbar im UI („Daten konnten nicht geladen werden“ + Erneut-Button), nie stilles Scheitern.
- Jede Netzwerkantwort wird in eigene Modelle gemappt, Provider-Typen verlassen nie die Adapter-Schicht.
- Keine Daten erfinden. Fehlende Stammdaten bleiben `null` und werden im UI ausgeblendet.
- SwiftUI-Previews für jeden Screen mit Mock-Daten.
- Jede Phase endet mit: Build ohne Warnungen, alle Tests grün, kurze Zusammenfassung in `CHANGELOG.md`, Liste offener Punkte.
- Keine Scraping-Lösungen gegen Websites der Ligen oder Clubs ohne Rückfrage beim Auftraggeber.

## 8. Rechtliches (vor einer Vermarktung klären, nicht Teil der Umsetzung)

- Nutzung der Provider-Daten ist in Einstiegstarifen meist nur für private oder nicht-kommerzielle Nutzung erlaubt. Für den App Store wird eine kommerzielle Lizenz oder eine Partnerschaft mit BBL / 2. Basketball Bundesliga / DBBL nötig.
- Vereinslogos und Ligamarken sind geschützt. In der privaten Version ok, für die Veröffentlichung Erlaubnis einholen oder neutrale Darstellung (Kürzel + Vereinsfarbe).
- News: nur verlinken, Teaser aus offiziellen Feeds.

## 9. Offene Punkte für den Auftraggeber

1. Testkonto bei API-Basketball und/oder TheSportsDB anlegen und Key bereitstellen (Phase 0).
2. `clubs.json` befüllen bzw. von Claude vorbereiten lassen: Hallen, Adressen, Koordinaten, Ticket-Shops, News-Feeds aller Clubs der Saison 2026/27.
3. Apple-Developer-Account (kostenlos reicht zum Testen auf dem eigenen iPhone, 7-Tage-Signatur; 99 €/Jahr für dauerhafte Installation, Widgets im Alltag und späteres TestFlight).
4. App-Name final festlegen.
