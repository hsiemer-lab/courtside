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

- **BBL (18) und ProA (18):** Clubnamen und TheSportsDB-IDs aus den ersten Spielen der Saison 2026-2027 bei TheSportsDB. Die Namen sind Kurzformen des Anbieters („Bonn“, „Ulm“) und sollten durch die offiziellen Namen ersetzt werden.
- **DBBL (10):** wie oben, aber unvollständig. Bei API-Basketball tauchten weitere Teams auf (z. B. „halfit Lions“).
- **ProB:** noch keine Clubs. Kein Anbieter liefert die Saison 2026-2027.
- **Alle Hallen, Adressen, Koordinaten, Website-, Ticket- und Feed-URLs:** offen.
