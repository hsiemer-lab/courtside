# `places.json` – besondere Basketball-Orte

Datei: [`Courtside/Resources/places.json`](../Courtside/Resources/places.json). Ergänzt die Freiplätze und Hallen aus OpenStreetMap um Orte, die dort fehlen oder ein besonderes Angebot haben (Court-Miete, Open Gym, Camps). Sie erscheinen in „In der Nähe“ mit lila Stern.

## Felder

| Feld | Pflicht | Bedeutung |
|---|---|---|
| `id` | ja | eindeutig, Präfix `curated-` |
| `name` | ja | Name laut Betreiber |
| `kind` | ja | `center` (Basketball-Center), `hall` oder `court` |
| `coordinate` | ja | `latitude`/`longitude`, aus der Adresse geokodiert |
| `address` | nein | Adresse laut Website/Impressum |
| `website`, `bookingURL` | nein | https-Links |
| `openingHours`, `notes` | nein | kurzer Text laut Website |
| `source` | ja | `Courtside` |

Keine Werte schätzen. Der Test `bundledPlacesAreValid` prüft Koordinaten (Deutschland) und Links.

## Einträge und Quellen

- **ORANGE DNA – Basketball Performance Center**, Mülheim an der Ruhr: Name, Adresse, Öffnungszeiten, Angebot und Buchungslink von https://www.orangedna.de/ und https://www.orangedna.de/impressum (abgerufen 30.11.2026). Koordinaten per OpenStreetMap Nominatim aus „Sandstraße 65, 45473 Mülheim an der Ruhr“.
