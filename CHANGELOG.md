# Changelog

## Phase 6 – Komfort

- **Widget** (neues Ziel `CourtsideWidgetExtension`, App Group `group.de.courtside.app`): klein (laufendes bzw. nächstes Spiel mit Logos, Live-Stand), mittel (die nächsten drei Spiele), Sperrbildschirm rechteckig und als Zeile. Die App schreibt nach jedem Laden einen kleinen Schnappschuss und die Logos in die App Group (`WidgetBridge`); das Widget geht nicht ins Netz. Aktualisierung zum nächsten Anwurf bzw. alle 30 Minuten. Antippen öffnet das Spiel (`courtside://game/<id>`).
- **Live Activity** für ein Spiel: im Spieldetail „Live verfolgen (Sperrbildschirm)“. Sperrbildschirm und Dynamic Island mit Logos, Spielstand und Status. Wird bei jeder Aktualisierung der App lokal nachgeführt; ohne eigenen Server nicht im Hintergrund. Endet 15 Minuten nach Spielende.
- **Vereinsfarben:** aus den offiziellen Logos abgeleitet (`tools/derive_club_colors.py`, 45 von 46 Clubs; Hamburg Towers ohne, da Logo schwarz-weiß). Als Akzent im Club-Kopf, in der Anzeigetafel des Spieldetails, im Widget.
- **Dynamic Type:** die Anzeigetafel-Schrift wächst jetzt mit der Systemschriftgröße mit.
- Modelle für Widget und Live Activity in `CourtsideCore` (`WidgetSnapshot`, `WidgetGame`, `GameActivityAttributes`) mit Tests.

Geprüft: `swift test`, 122 Tests grün.

Nicht geprüft: Build des neuen Widget-Ziels und der App Group auf dem Mac; Widget und Live Activity im Simulator; Accessibility-Audit in Xcode.

## Phase 5 – News/Berichte

- **Feed-Parser** (`FeedParser` in `CourtsideCore`, `XMLParser`): RSS 2.0 und Atom, Titel, Link, Teaser, Bild (Enclosure, `media:content`/`media:thumbnail` oder erstes `<img>`), Datum (RFC 822 und ISO 8601).
- **Teaser** höchstens 200 Zeichen aus dem Feed, ohne HTML und ohne WordPress-Zusatz „Der Beitrag … erschien zuerst auf …“. **Keine Volltexte**: Artikeltext (`content:encoded`) wird nur für die Bildadresse gelesen und nicht übernommen; gespeichert wird nichts dauerhaft.
- **Aufbereitung** (`NewsAggregator`): Duplikate per URL entfernt (geteilte Feeds wie MBC/halfit Lions werden zusammengeführt), höchstens 30 Tage alt, neueste zuerst. Feeds werden parallel geladen, höchstens alle 30 Minuten pro Club; Fehler je Feed sichtbar („Nicht geladen“).
- **News-Tab:** „Meine Clubs“ oder „Meine Ligen“ (alle Clubs der gewählten Ligen), mit Club-Logo, Quelle, relativer Zeit, Titel, Teaser und Bild. Antippen öffnet den Originalartikel in `SFSafariViewController`. Clubs ohne Feed: „News auf der Club-Website“.
- **Spieldetail und Clubseite:** Abschnitt „News“ mit den Meldungen der beteiligten Clubs (max. 5) bzw. Link zur Club-Website.

Geprüft: `swift test`, 117 Tests grün (RSS/Atom, Entities, Teaser-Kürzung, Duplikate, Altersgrenze, Fehler je Feed). Testfeeds sind synthetisch; echte Club-Feeds waren aus der Entwicklungsumgebung nicht erreichbar.

Abnahme (01.12.2026, Simulator): Build ohne Fehler und Warnungen; News-Tab, Spieldetail und Clubseite zeigen aktuelle Meldungen der echten Club-Feeds; Artikel öffnen im Original. Area-Alarm (Phase 4b) mit vollständigem Stand erneut getestet. Bestätigt durch den Auftraggeber.

Offen:
- Liga-Feeds: keine geprüften Feed-Adressen der Ligen vorhanden (nicht erfunden).

## Phase 4b – Area-Alarm „Heute in deiner Nähe“

- **Opt-in** unter Einstellungen → Benachrichtigungen → Area-Alarm. Beim Einschalten erklärt ein Bildschirm, warum der Standort „Immer“ nötig ist; ohne „Immer“ gibt es statt Mitteilungen nur die Karte in „Meine Spiele“.
- **Auswahl:** Ligen (Standard ProA und ProB), „Favoriten immer melden“, Umkreis 25/50/75/100 km, Uhrzeit für den täglichen Hinweis.
- **Auslöser:** täglicher Check per Hintergrund-Aktualisierung ab der gewählten Uhrzeit (mit dem letzten bekannten Standort) und Ortswechsel über `startMonitoringSignificantLocationChanges` (stromsparend, weckt die App). Die Hintergrund-Anfrage wird mit der für Endergebnisse zusammengeführt (`BackgroundScheduler`, frühester Termin gewinnt).
- **Regeln** (`AreaAlertPlanner` in `CourtsideCore`): Spiele von heute, Anwurf frühestens in 60 min, Halle im Umkreis, Liga gewählt oder Favorit. Jedes Spiel höchstens einmal pro Tag (gemeldete Spiele in SwiftData, `AreaAlertReport`, eine Woche aufbewahrt). Mehrere Treffer in einer Mitteilung („3 Spiele heute in deiner Nähe“).
- **Mitteilung** „Heute in deiner Nähe 🏀“ mit „ProA: Heim – Gast, 19:30 Uhr, Halle, 23 km“ und den Buttons **Tickets** (öffnet den Ticket-Shop; ohne Shop **Club-Website**), **Route** (Apple Karten) und **Details** (öffnet das Spiel in der App). Antippen öffnet ebenfalls das Spiel.
- **Karte „Heute in deiner Nähe“** oben in „Meine Spiele“, solange heute ein Spiel im Umkreis ansteht, mit Ticket-Button.
- **Alarm aus** → keine Standortüberwachung im Hintergrund (Status „Hintergrund-Überwachung: aus“ im Area-Alarm-Bildschirm).
- Zum Testen: „Jetzt prüfen“ und (Debug) „Heutige Meldungen zurücksetzen“.

Geprüft: `swift test`, 108 Tests grün (Radius, Liga, Favoriten, schon gemeldet, Spiel schon begonnen/zu bald, Folgetag, Sammelmitteilung, Website statt Tickets, täglicher Termin).

Abnahme (01.12.2026, Simulator mit Demo-Daten und simuliertem Standort): Build ohne Fehler und Warnungen; genau eine Mitteilung mit funktionierendem Ticket-Button; erneute Prüfung am selben Tag ohne zweite Mitteilung; Karte in „Meine Spiele“; Alarm aus beendet die Hintergrund-Überwachung. Bestätigt durch den Auftraggeber.

Offen:
- Test mit echten Spielen (API-Basketball Pro) und echtem Ortswechsel auf dem iPhone.
- „Am Wohnort nicht melden“ (`quietOnHomeLocation`) ist im Modell vorhanden, aber noch ohne Oberfläche (bräuchte einen gespeicherten Wohnort).

## Phase 4 – Live

- **Live-Abfrage** (`LiveUpdater`, Regeln in `LivePollingPolicy`): nur im Vordergrund und nur, wenn ein Spiel läuft oder in ≤ 15 min beginnt (auch wenn der Anbieter den Status verspätet setzt, bis 4 h nach Anwurf). Eine Anfrage für alle Spiele des Tages, alle 30 s; bei Fehlern 60/120/240/300 s. Ohne aktives Spiel keine Anfrage. Status, nächste Abfrage und Anzahl in Einstellungen → Live; jede Abfrage im Abrufprotokoll.
- **Anzeige:** LIVE-Badge, animierte Spielstände (Liste, Spieldetail, Boxscore), Viertelstände.
- **Boxscore** im Spieldetail (BBL): Teamvergleich (Würfe, Dreier, Freiwürfe, Rebounds, Assists, Steals, Ballverluste, Teamfouls) und Spielerstatistik je Team (Punkte, Rebounds, Assists, Minuten, Startformation). Live jede Minute, beendete Spiele einmal. Fouls pro Spieler und Spielverlauf liefert der Anbieter nicht.
- **Kader** auf der Clubseite (BBL, ProA): Trikotnummer, Name, Position, Alter, Land; höchstens einmal am Tag geladen.
- **Benachrichtigungen** (Einstellungen): „Spielbeginn meiner Clubs“ als zeitgesteuerte lokale Mitteilung zur Anwurfzeit (zuverlässig, max. 50 geplant); „Endergebnis meiner Clubs“ beim Wechsel auf Endstand, im Hintergrund über `BGAppRefreshTask` (Best Effort, im UI erklärt). Keine Mitteilungen für Ergebnisse, die schon beim ersten Laden fertig waren; jedes Spiel höchstens einmal.
- **Demo-Modus:** Das Demo-Livespiel zählt mit der Zeit hoch (alle 20 s ein Korb, nach 15 min Endstand), Demo-Kader und -Boxscore.

Nachtrag:
- **Mini-Spiel mit drei Stufen:** Leicht (großer Korb, starke Wurfhilfe, Korb steht still), Mittel (Wurfhilfe, Korb wandert ab 5 Treffern), Schwer (wie bisher). Bestwert je Stufe. Treffer bei 42 ungenauen Testwürfen: Leicht ~90 %, Mittel ~45 %, Schwer ~25 % (Test `hitRatesFollowDifficulty`).
- **Clubseite neu sortiert:** Nächste Spiele (3, aufklappbar), Kader, letzte Ergebnisse (5, aufklappbar), Saisonstatistik (Bilanz, Platz, Siegquote, Punkte/Gegenpunkte pro Spiel, Ø Differenz, Form der letzten 5, Heim/Auswärts, Serie – aus den vorhandenen Spielen, ohne zusätzliche Abrufe), danach Halle und Links.
- **Demo-Werbeflächen** (nur im Demo-Modus): Platzhalter im Stil der jeweiligen Liga im Feed, auf Liga-, Club- und Spielseite, gekennzeichnet als „Anzeige · Demo“. Bewusst ohne erfundene Werbetexte echter Sponsoren.

Geprüft: `swift test`, 101 Tests grün; vorher 94 Tests grün (Boxscore und Kader mit echten API-Antworten, Live-Regeln inkl. Backoff, Benachrichtigungsplanung, Demo-Livespiel).

Nicht geprüft: App-Build auf dem Mac; Abnahme „Score aktualisiert sich ohne Neuladen“ an einem echten Spieltag braucht API-Basketball Pro; Hintergrund-Aktualisierung lässt sich im Simulator nur eingeschränkt testen.

## Phase 3 – „In der Nähe“

- **Standort:** aktueller Standort (When-In-Use, Genauigkeit ~1 km) oder frei gesuchter Ort über Apple-Karten-Suche („Hamburg“, „München“).
- **Spiele aller Ligen** im Umkreis, nicht nur Favoriten; Favoriten farbig hervorgehoben. Distanz als Luftlinie. Filter: Umkreis 25/50/75/100/150 km (Standard aus den Einstellungen), Zeitraum Heute / Dieses Wochenende (Fr–So) / 7 Tage / eigener Zeitraum, Ligen. Liste (nach Tagen) und Karte (Hallen-Pins mit Club-Logo, nächstes Spiel beim Antippen) teilen denselben Filter.
- **Basketball-Orte:** Freiplätze und Hallen aus OpenStreetMap (Overpass-API, bis 10 km um den Mittelpunkt), plus eigene Liste besonderer Orte (`places.json`, erster Eintrag ORANGE DNA in Mülheim mit Buchungslink und Open Gym). Ein- und ausblendbar, Detailansicht mit Route, Website, Buchung, Körben, Belag und Beleuchtung.
- **Tabs** neu sortiert: Meine Spiele, News, Ligen, In der Nähe, Einstellungen.
- Logik in `CourtsideCore` (`NearbyFinder`, `NearbyPeriod`, `PlaceFinder`, `OverpassParser`) mit Tests.

Geprüft: `swift test` im Paket, 73 Tests grün, u. a. Abnahme mit echten Stammdaten: Viersen/75 km findet Köln, Essen, Bochum und Herne (Bonn und Hagen liegen mit ~77 km knapp außerhalb, bei 100 km dabei); „München“ wechselt die Liste auf FC Bayern.

Nicht geprüft: App-Build auf dem Mac steht aus. Die Overpass-API war aus der Entwicklungsumgebung nicht erreichbar; der Parser ist mit einer Beispielantwort im dokumentierten Format getestet, echte Plätze erst auf dem Gerät.

Nachtrag:
- **Basketball-Orte:** Overpass-Abfrage per POST mit Fallback auf weitere Server (overpass-api.de → overpass.private.coffee → maps.mail.ru), weil der Hauptserver Anfragen ablehnte. Getestet mit einer echten Antwort für Mülheim (13 Freiplätze).
- **Design „Arena“:** App-Icon und Logo (Basketball über Dreierlinie, `tools/make_brand.py`), dunkle Arena-Flächen mit Spielfeldlinien, Anzeigetafel-Schrift (schmal, fett) für Spielstände und Titel, Anzeigetafel-Kopf im Spieldetail, große Karte „Nächstes Spiel / Jetzt live“ in Meine Spiele, Club-Kopf auf Arena-Hintergrund, Begrüßung mit Wortmarke im Onboarding, gefüllte Tab-Symbole.

- **Basketball-Orte:** Unter jedem Platz steht Straße und Stadtteil (Apple-Geocoder auf dem Gerät, zwischengespeichert). Server-Kette jetzt overpass-api.de → overpass.kumi.systems → overpass.private.coffee (maps.mail.ru entfernt); bei Fehlern zeigt die App den Grund je Server.
- **Basketball-Orte jetzt aus Apple Karten (MapKit)** statt OpenStreetMap, weil die Overpass-Server auf dem Gerät nicht erreichbar waren: ab iOS 18 Kategorie „Basketball“, zusätzlich Textsuche „Basketball“/„Basketballplatz“ (auf iOS 17 nur Treffer mit „basket“ im Namen). Kein fremder Server, Adresse kommt mit. Der Overpass-Code bleibt im Paket (getestet), wird von der App aber nicht mehr genutzt.
- **Mini-Spiel mit Perspektive:** Der Ball fliegt in die Tiefe, wird kleiner und erreicht die Korbebene erst kurz vor dem höchsten Punkt; vorher fliegt er vor dem Korb, danach fällt er hinter Ring und Netz. Zu flache Würfe prallen von unten am Ring ab.
- **Mini-Spiel „Courtside Shootout“:** Tipp auf den Ball oben links in „Meine Spiele“. Ball in 30 Sekunden per Wischgeste in den Korb werfen, ab dem dritten Treffer wandert der Korb, Bestwert wird gespeichert, Haptik bei Treffer und Ringberührung. Physik in `CourtsideCore` (`HoopGame`) mit Tests.

Offen:
- Echte Spiele erst mit API-Basketball Pro; bis dahin Demo-Daten zum Testen.

## Phase 2 – Spielplan, Feed, Spieldetail

- **Datenmodell:** `Game`, `GameStatus`, `PeriodScore`, `StandingRow` in `CourtsideCore`.
- **Provider:** `GameDataProvider` mit Adapter `APIBasketballProvider` (Spielplan, Spiele eines Tages, Einzelspiel, Tabelle; Status-Codes inkl. Viertel, Halbzeit, Verlängerung). Anbieter-Typen bleiben im Adapter. `RoutedGameDataProvider` ordnet jeder Liga einen Anbieter zu. `MockGameDataProvider` für Previews, Tests und den Demo-Modus (nur Debug-Builds).
- **Zuordnung Clubs ↔ Anbieter:** API-Basketball-Team-IDs für alle 46 Clubs in `clubs.json` (`docs/research/api-basketball-ids.json`). Unbekannte Teams werden mit dem Anbieternamen angezeigt.
- **Caching in SwiftData:** Spiele, Tabellen und Abrufzeiten. Spielplan höchstens alle 12 Stunden, beendete Spiele werden nie erneut abgerufen; begonnene Spiele ohne Endstand mit einer Anfrage pro Tag (`RefreshPlanner`). Pull-to-refresh lädt zusätzlich die Spiele von heute.
- **Screens:**
  - „Meine Spiele“: Live, Heute, Nächste Spiele, Letzte Ergebnisse, mit „Stand: …“ und Fehlerhinweis samt „Erneut versuchen“.
  - „Ligen“: Spieltag (blätterbar, startet beim aktuellen), Tabelle, alle Clubs.
  - Spieldetail: Score, Viertel, Teams, Halle mit Adresse und Karte, Buttons Tickets / Route / In Kalender / Teilen. Abweichende Halle laut Anbieter wird markiert.
  - Clubseite: Halle, Tickets, Website, nächste Spiele, Ergebnisse, Favorit an/aus.
  - Einstellungen: Datenquelle mit API-Key-Status, letztem Abruf, letztem Fehler und Abrufprotokoll.
- **Tickets** öffnen `ticketURL`, sonst die Club-Website, sonst kein Button (`SFSafariViewController`). **Route** über Apple Karten. **Kalender:** Systemdialog mit „Heim – Gast“, Ort = Halle, 2 h 15 min, Erinnerung 2 h vorher.
- **Zeiten** immer in Europe/Berlin.
- **API-Key:** `Secrets.xcconfig` → `Config/Base.xcconfig` → Info.plist. Ohne Datei baut die App und meldet „Kein API-Key hinterlegt“.

Nachtrag Logos:
- Logos aller 46 Clubs und der vier Ligen im Asset-Katalog (`Assets.xcassets/Logos`), aus TheSportsDB (512 px) bzw. für die ProB von API-Basketball. Bei TheSportsDB waren die Logos von Paderborn und RheinStars Köln vertauscht; korrigiert. Werkzeug: `tools/fetch_logos.py`.
- Angezeigt im Onboarding (Ligen und Clubs), in Spielzeilen, Spieldetail, Clubseite, Ligenliste, Clubliste und Tabelle. Ohne Logo: Kürzel-Abzeichen.
- Abweichung vom Plan: Logos statt neutraler Kürzel. Für die private Version und Präsentationen; vor einer Veröffentlichung Erlaubnis der Clubs und Ligen einholen (PLAN.md § 8).
- Test: jedes `logoAsset` in `clubs.json` hat eine Bilddatei.

Geprüft: `swift test` im Paket, 57 Tests grün (u. a. Adapter mit echten API-Antworten, Status-Mapping, 12-h-Regel, Feed, Spieltage, Kalender, Halle), keine Compiler-Warnungen.

Nicht geprüft: Die App ist nicht gebaut (kein Xcode hier). Die Abnahme „alle Spiele der Favoriten 2026/27 mit Halle“ braucht den Pro-Tarif von API-Basketball; der Free-Plan liefert die laufende Saison nicht. Offline-Start mit „Stand: …“ ist umgesetzt, aber nur auf dem Gerät prüfbar.

Offen:
- Upgrade auf API-Basketball Pro, dann Team-IDs mit `/teams?league=…&season=2026-2027` gegenprüfen (unsicher: RheinStars Köln, ETB Miners).
- News im Spieldetail folgen mit Phase 5.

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

Nachtrag Stammdaten:
- `clubs.json` mit recherchierten offiziellen Namen, Hallen, Adressen, Websites, Ticket-Links und geprüften RSS-Feeds befüllt (Quellen in `docs/research/clubs-research-report.md`). 43 von 46 Clubs vollständig.
- `tools/merge_research.py` spielt Recherche-Ergebnisse ein und geokodiert fehlende Koordinaten über OpenStreetMap Nominatim.

Offen:
- `clubs.json`: drei Hallenadressen (Nördlingen, Marburg, Halle), ProB-Clubs, Prüfpunkte in `docs/clubs-json.md`.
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
