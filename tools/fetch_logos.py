#!/usr/bin/env python3
"""Download club and league logos and install them into the app's asset catalog.

Usage:
  python3 tools/fetch_logos.py download <workdir>   # fetch candidates + contact sheet
  python3 tools/fetch_logos.py install <workdir>    # copy chosen logos into Assets.xcassets

Sources per club/league (both providers' media servers):
  - TheSportsDB badge (URL from the 2026-27 season events in tools/spike-output)
  - API-Basketball logo: https://media.api-sports.io/basketball/{teams|leagues}/{id}.png
The larger image wins unless an override is listed in OVERRIDES.

Logos are trademarks of the clubs and leagues; only for the private build (PLAN.md § 8).
"""
import io
import json
import sys
import urllib.request
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
CLUBS = ROOT / "Courtside/Resources/clubs.json"
ASSETS = ROOT / "Courtside/Resources/Assets.xcassets/Logos"
SPIKE = ROOT / "tools/spike-output"
USER_AGENT = "Courtside-dev/0.1 (private, non-commercial test app)"

TSDB_LEAGUES = {"bbl": 4441, "proA": 5132, "dbbl1": 5787}
APIB_LEAGUES = {"bbl": 40, "dbbl1": 41, "proA": 42, "proB": 43}
# Manual choice after looking at the contact sheet (30.11.2026):
# key -> (file key, source) or None (no logo). TheSportsDB has the badges of Paderborn and
# RheinStars Köln swapped.
OVERRIDES: dict[str, tuple[str, str] | None] = {
    "club-proa-paderborn-baskets": ("club-proa-rheinstars-koeln", "tsdb"),
    "club-proa-rheinstars-koeln": ("club-proa-paderborn-baskets", "tsdb"),
}


def fetch(url):
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(request, timeout=30) as response:
        return response.read()


def tsdb_badges():
    badges = {}
    leagues = {}
    for league, tsdb_id in TSDB_LEAGUES.items():
        path = SPIKE / f"tsdb-v1-season-{tsdb_id}.json"
        events = json.loads(path.read_text())["events"]
        leagues[league] = events[0].get("strLeagueBadge")
        for event in events:
            badges[int(event["idHomeTeam"])] = event.get("strHomeTeamBadge")
            badges[int(event["idAwayTeam"])] = event.get("strAwayTeamBadge")
    return badges, leagues


def candidates():
    data = json.loads(CLUBS.read_text())
    badges, league_badges = tsdb_badges()
    items = []
    for league in data["leagues"]:
        lid = league["id"]
        items.append((f"league-{lid}", league["shortName"], {
            "tsdb": league_badges.get(lid),
            "apib": f"https://media.api-sports.io/basketball/leagues/{APIB_LEAGUES[lid]}.png",
        }))
    for club in data["clubs"]:
        ids = club.get("providerIds", {})
        items.append((f"club-{club['id']}", club["name"], {
            "tsdb": badges.get(ids.get("theSportsDB")),
            "apib": f"https://media.api-sports.io/basketball/teams/{ids['apiBasketball']}.png" if "apiBasketball" in ids else None,
        }))
    return items


def download(workdir):
    workdir.mkdir(parents=True, exist_ok=True)
    report = {}
    for key, name, sources in candidates():
        report[key] = {"name": name}
        for source, url in sources.items():
            if not url:
                continue
            try:
                raw = fetch(url)
                image = Image.open(io.BytesIO(raw))
                image.load()
            except Exception as error:
                report[key][source] = {"error": str(error)}
                continue
            out = workdir / f"{key}.{source}.png"
            image.save(out, "PNG")
            report[key][source] = {"size": image.size, "mode": image.mode, "url": url}
    (workdir / "report.json").write_text(json.dumps(report, indent=1, ensure_ascii=False))
    contact_sheet(workdir, report)
    print(f"{len(report)} Einträge, Übersicht: {workdir / 'sheet.png'}")


def contact_sheet(workdir, report):
    cell, label = 96, 14
    keys = list(report)
    cols = 6  # 3 entries per row, two sources each
    rows = (len(keys) + 2) // 3
    sheet = Image.new("RGB", (cols * cell, rows * (cell + label)), "white")
    draw = ImageDraw.Draw(sheet)
    for index, key in enumerate(keys):
        row, col = divmod(index, 3)
        for offset, source in enumerate(("tsdb", "apib")):
            x, y = (col * 2 + offset) * cell, row * (cell + label)
            path = workdir / f"{key}.{source}.png"
            draw.rectangle([x, y, x + cell - 1, y + cell - 1], outline=(220, 220, 220))
            if path.exists():
                image = Image.open(path).convert("RGBA")
                image.thumbnail((cell - 8, cell - 8))
                checker = Image.new("RGBA", (cell - 8, cell - 8), (235, 235, 235, 255))
                checker.alpha_composite(image, ((cell - 8 - image.width) // 2, (cell - 8 - image.height) // 2))
                sheet.paste(checker.convert("RGB"), (x + 4, y + 4))
            info = report[key].get(source, {})
            size = info.get("size")
            draw.text((x + 2, y + cell), f"{index}{source[0]} {size[0] if size else '-'}", fill=(0, 0, 0))
    sheet.save(workdir / "sheet.png")


def choose(key, report):
    """Returns (file key, source) of the logo to use, or None."""
    if key in OVERRIDES:
        return OVERRIDES[key]
    best, best_size = None, 0
    for source in ("tsdb", "apib"):
        size = report[key].get(source, {}).get("size")
        if size and min(size) > best_size:
            best, best_size = source, min(size)
    return (key, best) if best else None


def install(workdir):
    report = json.loads((workdir / "report.json").read_text())
    ASSETS.mkdir(parents=True, exist_ok=True)
    (ASSETS / "Contents.json").write_text(json.dumps({"info": {"author": "xcode", "version": 1}}, indent=2) + "\n")
    chosen = {}
    for key in report:
        choice = choose(key, report)
        imageset = ASSETS / f"{key}.imageset"
        if choice is None:
            continue
        file_key, source = choice
        image = Image.open(workdir / f"{file_key}.{source}.png").convert("RGBA")
        bbox = image.getbbox()  # trim transparent border
        if bbox:
            image = image.crop(bbox)
        image.thumbnail((512, 512))
        imageset.mkdir(exist_ok=True)
        image.save(imageset / f"{key}.png", "PNG", optimize=True)
        (imageset / "Contents.json").write_text(json.dumps({
            "images": [{"filename": f"{key}.png", "idiom": "universal"}],
            "info": {"author": "xcode", "version": 1},
            "properties": {"preserves-vector-representation": False},
        }, indent=2) + "\n")
        chosen[key] = source

    data = json.loads(CLUBS.read_text())
    for league in data["leagues"]:
        key = f"league-{league['id']}"
        league["logoAsset"] = key if key in chosen else None
    for club in data["clubs"]:
        key = f"club-{club['id']}"
        club["logoAsset"] = key if key in chosen else None
    CLUBS.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n")
    missing = [k for k in report if k not in chosen]
    print(f"{len(chosen)} Logos installiert ({sum(v == 'tsdb' for v in chosen.values())} TheSportsDB, "
          f"{sum(v == 'apib' for v in chosen.values())} API-Basketball). Ohne Logo: {missing}")


if __name__ == "__main__":
    command, workdir = sys.argv[1], Path(sys.argv[2])
    {"download": download, "install": install}[command](workdir)
