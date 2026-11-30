#!/usr/bin/env python3
"""Merge researched club/venue data into Courtside/Resources/clubs.json.

Usage: python3 tools/merge_research.py research1.json [research2.json ...]

Each input is a JSON array as produced by the research step:
{"id", "isNew"?, "officialName", "shortName", "venue": {"name", "street", "postalCode", "city",
 "latitude", "longitude"}, "website", "ticketURL", "newsFeedURL", "sources", "confidence", "notes"}

Rules:
- Only values present in the research are written; nothing is guessed.
- Missing coordinates are geocoded with OpenStreetMap Nominatim from the full address
  (street, postal code, city). Only results with matching postal code are accepted.
- A venue is marked todo=false only if name, street, postal code, city and coordinates are set.
- A club is marked todo=false only if its website is set and its venue is complete.
- A report is written to docs/research/clubs-research-report.md.
"""
import json
import sys
import time
import urllib.parse
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CLUBS = ROOT / "Courtside/Resources/clubs.json"
REPORT = ROOT / "docs/research/clubs-research-report.md"
USER_AGENT = "Courtside-dev/0.1 (private, non-commercial test app)"


def geocode(venue):
    params = {
        "street": venue["street"],
        "postalcode": venue["postalCode"],
        "city": venue["city"],
        "country": "de",
        "format": "jsonv2",
        "addressdetails": 1,
        "limit": 1,
    }
    url = "https://nominatim.openstreetmap.org/search?" + urllib.parse.urlencode(params)
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    for attempt in range(3):
        time.sleep(1.1 + attempt * 5)  # Nominatim usage policy: max 1 request per second
        try:
            with urllib.request.urlopen(request, timeout=30) as response:
                results = json.load(response)
            break
        except urllib.error.HTTPError as error:
            if error.code < 500 or attempt == 2:
                raise
    if not results:
        return None, "kein Treffer"
    hit = results[0]
    postcode = hit.get("address", {}).get("postcode")
    if postcode != venue["postalCode"]:
        return None, f"PLZ passt nicht (OSM: {postcode})"
    return (round(float(hit["lat"]), 6), round(float(hit["lon"]), 6)), hit.get("display_name", "")


def blank(value):
    return value is None or (isinstance(value, str) and not value.strip())


def main(paths):
    data = json.loads(CLUBS.read_text())
    clubs = {c["id"]: c for c in data["clubs"]}
    venues = {v["id"]: v for v in data["venues"]}
    research = [entry for p in paths for entry in json.loads(Path(p).read_text())]
    lines = ["# Recherche Stammdaten – Bericht", "",
             "Automatisch erzeugt von `tools/merge_research.py`. Koordinaten aus OpenStreetMap Nominatim "
             "(© OpenStreetMap-Mitwirkende, ODbL), sofern nicht in der Quelle angegeben.", ""]

    for entry in research:
        cid = entry["id"]
        league = cid.split("-", 1)[0].replace("proa", "proA")
        if cid not in clubs:
            if not entry.get("isNew"):
                lines.append(f"- **{cid}**: unbekannte ID, übersprungen")
                continue
            clubs[cid] = {"id": cid, "name": entry.get("officialName") or cid, "shortName": None,
                          "league": league, "venueId": f"venue-{cid}", "website": None,
                          "ticketURL": None, "newsFeedURL": None, "logoAsset": None,
                          "primaryColorHex": None, "providerIds": {}, "todo": True}
            venues[f"venue-{cid}"] = {"id": f"venue-{cid}", "todo": True}
        club = clubs[cid]
        venue = venues[club["venueId"]]

        if not blank(entry.get("officialName")):
            club["name"] = entry["officialName"]
        if not blank(entry.get("shortName")):
            club["shortName"] = entry["shortName"]
        for key in ("website", "ticketURL", "newsFeedURL"):
            if not blank(entry.get(key)):
                club[key] = entry[key]

        rv = entry.get("venue") or {}
        for key in ("name", "street", "postalCode", "city", "latitude", "longitude"):
            if not blank(rv.get(key)):
                venue[key] = rv[key]

        geo_note = "Koordinaten aus Quelle"
        address_complete = all(not blank(venue.get(k)) for k in ("street", "postalCode", "city"))
        if blank(venue.get("latitude")) and address_complete:
            try:
                coords, info = geocode(venue)
            except Exception as error:  # network or parse error: leave coordinates empty
                coords, info = None, f"Fehler: {error}"
            if coords:
                venue["latitude"], venue["longitude"] = coords
                geo_note = f"OSM: {info}"
            else:
                geo_note = f"nicht geokodiert ({info})"
        elif blank(venue.get("latitude")):
            geo_note = "nicht geokodiert (Adresse unvollständig)"

        venue_complete = all(not blank(venue.get(k)) for k in
                             ("name", "street", "postalCode", "city", "latitude", "longitude"))
        venue["todo"] = not venue_complete
        club["todo"] = not (venue_complete and not blank(club.get("website")))

        lines.append(f"## {club['name']} (`{cid}`)")
        lines.append(f"- Halle: {venue.get('name')}, {venue.get('street')}, {venue.get('postalCode')} {venue.get('city')}")
        lines.append(f"- Koordinaten: {venue.get('latitude')}, {venue.get('longitude')} – {geo_note}")
        lines.append(f"- Website: {club.get('website')} · Tickets: {club.get('ticketURL')} · Feed: {club.get('newsFeedURL')}")
        lines.append(f"- Vertrauen: {entry.get('confidence')} · offen: {'ja' if club['todo'] else 'nein'}")
        if not blank(entry.get("notes")):
            lines.append(f"- Hinweise: {entry['notes']}")
        for source in entry.get("sources") or []:
            lines.append(f"  - Quelle: {source}")
        lines.append("")

    data["clubs"] = sorted(clubs.values(), key=lambda c: (["bbl", "proA", "proB", "dbbl1"].index(c["league"]), c["name"].lower()))
    used = {c["venueId"] for c in data["clubs"]}
    data["venues"] = [venues[c["venueId"]] for c in data["clubs"] if c["venueId"] in venues]
    for key in ("name", "street", "postalCode", "city", "latitude", "longitude"):
        for v in data["venues"]:
            v.setdefault(key, None)
    data["venues"] = [{k: v[k] for k in ("id", "name", "street", "postalCode", "city", "latitude", "longitude", "todo")}
                      for v in data["venues"] if v["id"] in used]
    CLUBS.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n")
    REPORT.parent.mkdir(parents=True, exist_ok=True)
    REPORT.write_text("\n".join(lines))
    open_clubs = sum(c["todo"] for c in data["clubs"])
    print(f"{len(research)} Einträge verarbeitet, {open_clubs} Clubs noch offen. Bericht: {REPORT}")


if __name__ == "__main__":
    main(sys.argv[1:])
