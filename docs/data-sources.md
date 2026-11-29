# Datenquellen – Phase 0 (Entwurf)

Stand: 29.11.2026. **Status: Entwurf.** Echte Abrufe gab es bisher nur über den kostenlosen Test-Key von TheSportsDB (v1). API-Basketball und TheSportsDB Premium (v2, Live) sind noch ungetestet, weil die API-Keys fehlen. Alles, was nicht selbst abgerufen wurde, ist als **ungeprüft** markiert.

## 1. Ergebnis auf einen Blick

| Liga | TheSportsDB | API-Basketball (api-sports.io) | Vorläufige Empfehlung |
|---|---|---|---|
| easyCredit BBL | ✅ Liga 4441, Saison 2026-2027 vorhanden, Hallen gefüllt (getestet) | laut Abdeckungsliste vorhanden (ungeprüft); Liga-ID vermutlich 40 | offen bis zum Live-Test |
| ProA | ✅ Liga 5132, Saison 2026-2027 vorhanden, Hallen leer (getestet) | laut Abdeckungsliste vorhanden (ungeprüft); Liga-ID vermutlich 42 | offen bis zum Live-Test |
| ProB | ❌ keine Liga gefunden (Suche „Germany/Basketball“ liefert nur BBL, BBL-Pokal, DBBL, ProA) | laut Abdeckungsliste vorhanden (ungeprüft) | **API-Basketball**, falls der Test die Abdeckung bestätigt; sonst Fallback „nur Termine“ |
| Toyota 1. DBBL | ✅ Liga 5787, Saison 2026-2027 vorhanden, Hallen leer (getestet) | laut Abdeckungsliste „DBBL Women“ vorhanden (ungeprüft); Liga-ID vermutlich 41 | offen bis zum Live-Test; Rechtelage beachten (§ 5) |
| BBL-Pokal (später) | Liga 5786 vorhanden (nicht weiter geprüft) | „German Cup“ gelistet (ungeprüft) | – |

**Tendenz:** API-Basketball als Hauptquelle, weil es vermutlich als einziger Anbieter alle vier Ligen abdeckt und das größere Tageskontingent hat. TheSportsDB als Zweitquelle bzw. für Logos. Die endgültige Empfehlung folgt erst nach den Abrufen mit echten Keys (§ 6).

## 2. TheSportsDB

### Getestete Abrufe (kostenloser Test-Key `123`, API v1)

- `lookupleague.php?id=…` liefert die Liga mit `strCurrentSeason = "2026-2027"`, Website und Geschlecht.
- `search_all_leagues.php?c=Germany&s=Basketball` liefert 4441 German BBL, 5786 German BBL Pokal, 5787 German DBBL und 5132 German ProA. **Keine ProB.**
- `eventsseason.php?id=…&s=2026-2027` liefert Spiele mit Ergebnis. Der Test-Key ist auf 15 Spiele begrenzt; für den vollen Spielplan braucht es Premium.

Beispielantwort: [`samples/thesportsdb-v1-event-bbl.json`](samples/thesportsdb-v1-event-bbl.json)

### Felder (Event)

`idEvent`, `idLeague`, `strSeason`, `intRound`, `idHomeTeam`/`idAwayTeam`, `strHomeTeam`/`strAwayTeam`, `intHomeScore`/`intAwayScore`, `strTimestamp` (UTC), `dateEvent`, `strTimeLocal`, `strVenue`, `strStatus` (gesehen: `FT`, `AOT` = nach Verlängerung), `strPostponed`, Team-Badges.

**Keine Viertelergebnisse** im v1-Event. Ob v2 sie liefert, muss der Premium-Test zeigen.

### Beobachtete Datenqualität

- **Anwurfzeit nur aus `strTimestamp` (UTC) nehmen.** Bei der ProA steht in `strTimeLocal` bei allen Spielen „19:05:00“, unabhängig vom echten Anwurf (z. B. 18:00 UTC und 16:30 UTC). Der Wert ist offensichtlich falsch. Bei BBL und DBBL stimmt `strTimeLocal` (UTC + 2 h im September/Oktober).
- `strVenue` ist bei der BBL gefüllt, bei ProA und DBBL leer. Das passt zum Plan: Hallen kommen ohnehin aus `clubs.json`.
- Die Liga-Datensätze enthalten Felder `idAPIfootball` mit den Werten 40 (BBL), 41 (DBBL) und 42 (ProA). Das sind **vermutlich** die Liga-IDs bei api-sports. Der Abgleich mit dem Endpunkt `/leagues` von API-Basketball steht noch aus.

### Kosten und Limits (ungeprüft, aus Drittquellen)

- Premium ca. 9 $/Monat (eine Quelle nennt 6 $); enthält API v2 und Livescores.
- Livescores laut Doku alle 2 Minuten aktualisiert; nicht basketballspezifisch belegt.
- v2-Authentifizierung per Header `X-API-KEY`.
- Rate-Limit laut einer Integrationsanleitung 30 Anfragen/Minute (frei) bzw. 100/Minute (Premium).

## 3. API-Basketball (api-sports.io)

Noch **nicht getestet** (kein Key).

- Die Abdeckungsliste nennt für Deutschland BBL, Pro A, Pro B, DBBL Women und German Cup. Achtung: Unter Frankreich gibt es ebenfalls eine „Pro B“, also beim Suchen immer nach dem Land filtern.
- Basis-URL `https://v1.basketball.api-sports.io`, Header `x-apisports-key` (bei direktem Konto) bzw. RapidAPI-Header.
- Kosten (ungeprüft): direkt Free mit 100 Anfragen/Tag; Pro mit 7.500 Anfragen/Tag. RapidAPI nennt für API-Basketball Pro 10 $/Monat (7.500/Tag), Ultra 15 $ (75.000/Tag), Mega 20 $ (150.000/Tag). Das Kontingent setzt sich täglich um 00:00 UTC zurück.
- Rate-Limit pro Minute steht in den Antwort-Headern (`X-RateLimit-Limit`).

### Rechnung Live-Polling

30-Sekunden-Polling bedeutet 120 Abrufe pro Stunde. Ein Spieltag mit Spielen von 15 bis 22 Uhr kostet damit rund 850 Abrufe, wenn ein einzelner Abruf alle laufenden Spiele liefert. Der Free-Tarif (100/Tag) reicht dafür nicht, Pro (7.500/Tag) reicht deutlich. Voraussetzung: ein Endpunkt liefert alle Live-Spiele auf einmal, nicht ein Abruf pro Spiel. Das prüft der Spike.

## 4. Fallback „nur Termine“

Gilt für jede Liga, die kein Anbieter live liefert (Kandidat: ProB). Die Ligen veröffentlichen Gesamtspielpläne, etwa die BBL als PDF. Diese würden einmal pro Saison manuell in eine Datei übernommen, ohne Scraping (PLAN.md § 7). Live-Stände und Ergebnisse gäbe es dann nicht.

## 5. Rechtelage DBBL

Mitte November 2026 wurde gemeldet, dass FeedConstruct mehrjährig die exklusiven weltweiten Daten- und Streamingrechte an allen DBBL-Spielen übernimmt. Die Angabe im Plan stimmt also. Folge: Daten zur DBBL bei Drittanbietern können künftig fehlen oder später kommen. Bei TheSportsDB sind die Spiele der Saison 2026/27 bisher vorhanden. Für die private Nutzung ändert das nichts, für eine Vermarktung ist es wichtig (PLAN.md § 8).

Quellen: [NEXT.io](https://next.io/news/b2b-news/feedconstruct-acquires-exclusive-worldwide-rights-for-germanys-dbbl-in-major-new-partnership/), [EEGaming](https://eegaming.org/latest-news/2026/11/11/53608/feedconstruct-takes-exclusive-global-data-and-streaming-rights-for-germany-s-dbbl/)

## 6. Nächste Schritte (brauchen API-Keys)

1. API-Basketball: `/leagues?country=Germany` abrufen, IDs für BBL, ProA, ProB und DBBL festhalten. Damit ist auch die Vermutung 40/41/42 geprüft.
2. Pro Liga den vollen Spielplan 2026-2027 abrufen und mit dem offiziellen Spielplan stichprobenartig vergleichen (Anzahl Spiele, Anwurfzeiten).
3. Während eines echten Spieltags messen, wie schnell sich Live-Stände ändern, und prüfen, ob Viertelergebnisse geliefert werden.
4. TheSportsDB v2 mit Premium-Key: Livescore-Endpunkt für Basketball und vollständiger Spielplan.
5. Danach diese Datei finalisieren: Provider pro Liga festlegen.

Hilfsskript dafür: [`tools/data-spike.sh`](../tools/data-spike.sh).

## Quellen

- [API-Sports – Basketball](https://api-sports.io/sports/basketball)
- [API-Sports – Pläne (NBA-Seite)](https://api-sports.io/sports/nba)
- [RapidAPI – API-Basketball Pricing](https://rapidapi.com/it/api-sports/api/api-basketball/pricing)
- [TheSportsDB – API-Dokumentation](https://www.thesportsdb.com/docs/api)
- [TheSportsDB – German ProA](https://www.thesportsdb.com/league/5132-german-proa)
- [TheSportsDB – German BBL](https://thesportsdb.com/league/4441-German-BBL)
- [sportsapis.dev – TheSportsDB](https://sportsapis.dev/apis/thesportsdb)
