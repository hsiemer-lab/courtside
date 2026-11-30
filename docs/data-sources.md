# Datenquellen – Phase 0

Stand: 30.11.2026. Getestet mit dem kostenlosen Test-Key von TheSportsDB (API v1) und einem Free-Key von API-Basketball. TheSportsDB Premium (v2) ist nicht getestet. Alles, was nicht selbst abgerufen wurde, ist als **ungeprüft** markiert.

## 1. Empfehlung pro Liga

| Liga | Provider | Liga-ID | Begründung |
|---|---|---|---|
| easyCredit BBL | **API-Basketball** | 40 | Saison 2026-2027 angelegt (18.09.2026–09.05.2027), Viertelergebnisse, Halle meist gefüllt, Tabelle |
| ProA | **API-Basketball** | 42 | Saison 2026-2027 angelegt (25.09.2026–01.05.2027), Viertelergebnisse, Tabelle |
| Toyota 1. DBBL | **API-Basketball** | 41 | Saison 2026-2027 angelegt, Spiele vom 29.11.2026 mit Endstand und Vierteln abgerufen |
| ProB | **Fallback: nur Termine** | (43) | Bei API-Basketball ist **keine Saison 2026-2027 angelegt** (letzte: 2025-2026). TheSportsDB führt die ProB gar nicht. |
| BBL-Pokal (später) | API-Basketball | 134 | Saison 2026-2027 angelegt, nicht weiter geprüft |

**Ersatzquelle:** TheSportsDB (BBL 4441, ProA 5132, DBBL 5787) für den Fall, dass API-Basketball ausfällt oder eine Liga verliert.

**Voraussetzung:** API-Basketball **Pro-Tarif**. Der Free-Plan reicht für die App nicht (§ 3).

**ProB:** Der Fallback gilt, bis API-Basketball die Saison 2026-2027 nachträgt. Nach dem Upgrade auf Pro noch einmal prüfen: `/leagues?id=43` und `/games?league=43&season=2026-2027`. Der Fallback „nur Termine“ (§ 5) braucht einen Spielplan aus offizieller Quelle, das klärt der Auftraggeber.

## 2. Offene Prüfpunkte (brauchen den Pro-Tarif)

1. **Live-Aktualisierung:** Wie schnell ändern sich Spielstand und Viertel während eines laufenden Spiels? Wird `status.timer` (Spieluhr) geliefert? Messen an einem echten Spieltag.
2. **Vollständigkeit 2026-2027:** Anzahl Spiele pro Liga gegen den offiziellen Spielplan prüfen, Anwurfzeiten stichprobenartig.
3. **ProB** erneut prüfen (siehe oben).

## 3. API-Basketball (api-sports.io)

### Getestet (Free-Key)

- `/status`: Free-Plan, 100 Abrufe/Tag. Header: `X-Ratelimit-Limit: 10` (Abrufe/Minute), `X-Ratelimit-Requests-Limit: 100` (pro Tag).
- `/leagues?country=Germany`: 40 BBL, 41 DBBL Women, 42 Pro A, 43 Pro B, 134 German Cup, 135 Super Cup. Beispiel ProB mit fehlender Saison: [`samples/apibasketball-league-prob.json`](samples/apibasketball-league-prob.json)
- **Grenzen des Free-Plans:** Saisonabfragen nur für 2022 bis 2024 („Free plans do not have access to this season“), Datumsabfragen nur für gestern bis morgen („try from 2026-11-29 to 2026-12-01“).
- Datenqualität geprüft an Saison **2023-2024**:

| Liga | Spiele | mit Viertelergebnissen | Halle gefüllt (Stichprobe) | Teams |
|---|---|---|---|---|
| BBL (40) | 336 | 336 | ja | 18 |
| DBBL (41) | 160 | 159 | nein | 12 |
| ProA (42) | 333 | 333 | nein | 18 |
| ProB (43) | 402 | 402 | teils | 28 |

- Aktuelle Saison über `/games?date=2026-11-29`: drei DBBL-Spiele (Freiburg–Osnabrück 69:65, Herne–Keltern 53:92, Saarlouis–halfit Lions 76:59) mit Endstand und Vierteln. BBL und ProA spielten an dem Tag nicht (vermutlich Länderspielfenster). Am 30.11. und 01.12. gab es keine deutschen Spiele.

Beispielantwort: [`samples/apibasketball-game-bbl.json`](samples/apibasketball-game-bbl.json)

### Felder (Game)

`id`, `date` (ISO 8601 mit Offset, mit `timezone=Europe/Berlin` direkt in Berliner Zeit), `timestamp` (Unix), `week` (Spieltag als String), `stage`, `venue` (oft leer), `status.short` (gesehen: `FT`, `AOT`; laut Doku auch `NS`, `Q1`–`Q4`, `OT`, `BT`, `HT`, `POST`, `CANC` – ungeprüft), `status.timer`, `league`, `teams.home/away` (`id`, `name`, `logo`), `scores.home/away` (`quarter_1`–`quarter_4`, `over_time`, `total`).

Mapping auf `GameStatus` und `PeriodScore` ist damit direkt möglich. Teamnamen sind kurz („Ulm“, „Chemnitz“, „Freiburg W“), der Abgleich läuft über die Team-ID in `clubs.json` (`providerIds.apiBasketball`).

### Kosten und Live-Polling (ungeprüft)

- Direkt bei api-sports: Free 100 Abrufe/Tag; Pro 7.500 Abrufe/Tag (Preis laut Drittquellen 10–15 $/Monat). Tageskontingent setzt sich um 00:00 UTC zurück.
- 30-Sekunden-Polling = 120 Abrufe pro Stunde. Ein Spieltag von 15 bis 22 Uhr kostet damit rund 850 Abrufe, wenn **ein** Abruf (`/games?date=…`) alle laufenden Spiele liefert. Das ist im Pro-Tarif gut machbar, im Free-Plan nicht.
- Das Minutenlimit (10/Minute im Free-Plan) muss der Live-Poller respektieren.

## 4. TheSportsDB

### Getestet (Test-Key `123`, API v1)

- `search_all_leagues.php?c=Germany&s=Basketball`: 4441 German BBL, 5786 German BBL Pokal, 5787 German DBBL, 5132 German ProA. **Keine ProB.**
- `eventsseason.php?id=…&s=2026-2027`: Spiele der Saison 2026-2027 vorhanden; der Test-Key liefert nur 15 Spiele.
- **Anwurfzeit nur aus `strTimestamp` (UTC) nehmen.** Bei der ProA steht in `strTimeLocal` bei allen Spielen „19:05:00“, das ist falsch.
- `strVenue` bei der BBL gefüllt, bei ProA und DBBL leer.
- Keine Viertelergebnisse im v1-Event.
- Die Liga-Datensätze verweisen über `idAPIfootball` auf die api-sports-IDs 40/41/42; das ist bestätigt.

Beispielantwort: [`samples/thesportsdb-v1-event-bbl.json`](samples/thesportsdb-v1-event-bbl.json)

### Kosten und Limits (ungeprüft)

Premium ca. 9 $/Monat mit API v2 und Livescores (laut Doku alle 2 Minuten aktualisiert). Rate-Limit laut einer Integrationsanleitung 100 Abrufe/Minute.

## 5. Fallback „nur Termine“ (ProB)

Ohne Live-Daten: Termine kommen einmal pro Saison aus dem offiziellen Spielplan der 2. Basketball Bundesliga in eine Datei im Bundle (z. B. `Resources/schedule-prob.json`), manuell gepflegt, kein Scraping (PLAN.md § 7). Ergebnisse und Live-Stände gibt es für die ProB dann nicht. Das Protokoll `GameDataProvider` bekommt dafür einen `StaticScheduleProvider`, sodass die ProB später ohne Umbau auf einen Live-Provider umgestellt werden kann.

## 6. Rechtelage DBBL

Mitte November 2026 wurde gemeldet, dass FeedConstruct mehrjährig die exklusiven weltweiten Daten- und Streamingrechte an allen DBBL-Spielen hält. Bei API-Basketball kamen DBBL-Ergebnisse vom 29.11.2026 trotzdem an. Ob das so bleibt, ist offen. Für die private Nutzung unkritisch, für eine Vermarktung wichtig (PLAN.md § 8).

Quellen: [NEXT.io](https://next.io/news/b2b-news/feedconstruct-acquires-exclusive-worldwide-rights-for-germanys-dbbl-in-major-new-partnership/), [EEGaming](https://eegaming.org/latest-news/2026/11/11/53608/feedconstruct-takes-exclusive-global-data-and-streaming-rights-for-germany-s-dbbl/)

## 7. Skript

[`tools/data-spike.sh`](../tools/data-spike.sh) wiederholt alle Abrufe. Ausgabe in `tools/spike-output/` (nicht eingecheckt).

## Quellen

- [API-Sports – Basketball](https://api-sports.io/sports/basketball)
- [API-Sports – Pläne (NBA-Seite)](https://api-sports.io/sports/nba)
- [RapidAPI – API-Basketball Pricing](https://rapidapi.com/it/api-sports/api/api-basketball/pricing)
- [TheSportsDB – API-Dokumentation](https://www.thesportsdb.com/docs/api)
- [TheSportsDB – German ProA](https://www.thesportsdb.com/league/5132-german-proa)
- [TheSportsDB – German BBL](https://thesportsdb.com/league/4441-German-BBL)
- [sportsapis.dev – TheSportsDB](https://sportsapis.dev/apis/thesportsdb)
