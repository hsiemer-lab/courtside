# `clubs.json` pflegen

Datei: [`Courtside/Resources/clubs.json`](../Courtside/Resources/clubs.json). Sie enthält Ligen, Clubs und Hallen einer Saison und wird einmal pro Saison aktualisiert.

## Grundregel

Keine Werte schätzen oder erfinden. Was nicht belegt ist, bleibt `null`, und der Eintrag behält `"todo": true`. Die App blendet fehlende Angaben aus.

## Aufbau

```json
{
  "schemaVersion": 1,
  "season": "2026-2027",
  "notes": "freier Hinweistext, wird von der App ignoriert",
  "leagues": [
    { "id": "bbl", "name": "easyCredit BBL", "shortName": "BBL", "gender": "male", "season": "2026-2027" }
  ],
  "clubs": [
    {
      "id": "bbl-alba-berlin",
      "name": "ALBA Berlin",
      "shortName": null,
      "league": "bbl",
      "venueId": "venue-bbl-alba-berlin",
      "website": null,
      "ticketURL": null,
      "newsFeedURL": null,
      "logoAsset": null,
      "primaryColorHex": null,
      "providerIds": { "theSportsDB": 135416 },
      "todo": true
    }
  ],
  "venues": [
    {
      "id": "venue-bbl-alba-berlin",
      "name": null, "street": null, "postalCode": null, "city": null,
      "latitude": null, "longitude": null,
      "todo": true
    }
  ]
}
```

- `league`: `bbl`, `proA`, `proB` oder `dbbl1`.
- `providerIds`: Team-IDs beim jeweiligen Anbieter, z. B. `"apiBasketball": 533`, `"theSportsDB": 135430`.
- `primaryColorHex`: Format `#RRGGBB`.
- `logoAsset`: Name des Logos im Asset-Katalog (`Courtside/Resources/Assets.xcassets/Logos/<name>.imageset`), auch bei Ligen. Ohne Logo zeigt die App ein Kürzel. Logos neu laden: `python3 tools/fetch_logos.py download <ordner>`, Übersicht `sheet.png` prüfen, dann `python3 tools/fetch_logos.py install <ordner>`.
- Teilen sich zwei Clubs eine Halle, zeigen beide `venueId` auf dieselbe Halle; die doppelte Halle kann dann gelöscht werden.

## Was der Validator prüft

`cd Packages/CourtsideCore && swift test` prüft die echte Datei:

- IDs von Ligen, Clubs und Hallen sind eindeutig.
- Jeder Club gehört zu einer definierten Liga und verweist auf eine vorhandene Halle.
- Alle Ligen haben die Saison der Datei.
- Vorhandene URLs sind gültige http(s)-Adressen, Farben haben das Format `#RRGGBB`, PLZ sind fünfstellig.
- Vorhandene Koordinaten liegen in Deutschland, und es sind immer beide gesetzt.
- Ohne `todo` müssen vollständig sein: bei Hallen Name, Straße, PLZ, Ort und Koordinaten; bei Clubs die Website.

## Aktueller Stand (30.11.2026)

Recherchiert und eingetragen, Details und Quellen pro Club: [`research/clubs-research-report.md`](research/clubs-research-report.md). Rohdaten der Recherche: `research/*.json`. Erneut einspielen mit `python3 tools/merge_research.py docs/research/*.json` (auf einer frischen `clubs.json`).

- **Offizielle Namen 2026/27** für alle 46 Clubs (z. B. „Fitness First Würzburg Baskets“, „halfit Lions“, „MLP Academics Heidelberg“).
- **DBBL hat 10 Teams** (Liga-Spielplan 2026/27), die Liste ist also vollständig. „halfit Lions“ ist der neue Name von SYNTAINICS MBC (Halle).
- **Hallen mit Adresse und Koordinaten:** 43 von 46. Koordinaten aus Wikipedia oder per OpenStreetMap aus der Adresse.
- **Noch offen (todo):** Hallenadressen für Eigner Angels Nördlingen (Hermann-Keßler-Halle), BC Marburg (Georg-Gaßmann-Halle) und halfit Lions (SWH.arena, Koordinaten vorhanden).
- **ProB:** noch keine Clubs.

### Bitte prüfen
- Haupthalle bei mehreren Spielstätten: ALBA (Uber Arena statt Max-Schmeling-Halle), Bayern (BMW Park statt SAP Garden), MBC (Weißenfels statt Leipzig), Hamburg, Bonn, Rostock.
- Ungewöhnliche Spielorte: Paderborn spielt 2026/27 in Lemgo, SBB Börde Baskets in Magdeburg, Crailsheim in Ilshofen, ratiopharm ulm in Neu-Ulm.
- Widersprüchliche Quellen: Gießen (Karl-Reuter-Weg 3 laut Club, Otto-Behagel-Straße laut Liga), Bayreuth (PLZ 95448 statt 95444), Herne (KISEC-Arena laut Club, H2K-Arena laut Liga), Oldenburg (Europaplatz 12 ist die Adresse des Hallenbetreibers).
- Ungenaue Koordinaten: RheinStars Köln (OSM-Treffer im Motorworld-Komplex), BG Göttingen (nur Straße „Schützenplatz“, keine Hausnummer).
- Kein Ticket-Link: Herner TC.
- Logos mit veraltetem Stand: Kirchheim Knights (noch „Bozic Estriche“), halfit Lions (Logo von SYNTAINICS MBC), Paderborn Baskets (noch „Uni Baskets“). Bessere Logos gab es bei keinem der beiden Anbieter; bei Bedarf die PNG im jeweiligen `.imageset` ersetzen.
- News-Feeds: 22 Clubs haben einen geprüften RSS-Feed (MBC und halfit Lions teilen sich einen); der Rest bekommt in Phase 5 den Link „News auf der Club-Website“.
