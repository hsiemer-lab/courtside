#!/usr/bin/env python3
"""Derive each club's primary colour from its official logo (Assets.xcassets/Logos).

The most frequent saturated colour of the logo wins (transparent, white, black and grey
pixels are ignored). Writes `primaryColorHex` into clubs.json and an optional preview sheet.

Usage: python3 tools/derive_club_colors.py [preview.png]
"""
import colorsys
import json
import sys
from collections import Counter
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
CLUBS = ROOT / "Courtside/Resources/clubs.json"
LOGOS = ROOT / "Courtside/Resources/Assets.xcassets/Logos"


def dominant_color(path):
    image = Image.open(path).convert("RGBA")
    image.thumbnail((96, 96))
    buckets = Counter()
    samples = {}
    for r, g, b, a in image.getdata():
        if a < 200:
            continue
        h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
        if s < 0.35 or v < 0.2:  # grey, white, black
            continue
        key = (round(h * 24) % 24, round(s * 4), round(v * 4))
        buckets[key] += 1
        samples.setdefault(key, []).append((r, g, b))
    if not buckets:
        return None
    key, _ = buckets.most_common(1)[0]
    pixels = samples[key]
    r, g, b = (sum(p[i] for p in pixels) // len(pixels) for i in range(3))
    return f"#{r:02X}{g:02X}{b:02X}"


def main(preview=None):
    data = json.loads(CLUBS.read_text())
    rows = []
    for club in data["clubs"]:
        asset = club.get("logoAsset")
        color = None
        if asset:
            color = dominant_color(LOGOS / f"{asset}.imageset" / f"{asset}.png")
        club["primaryColorHex"] = color
        rows.append((club, color))
    CLUBS.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n")
    print(f"{sum(1 for _, c in rows if c)} von {len(rows)} Clubs mit Farbe")
    if preview:
        sheet = Image.new("RGB", (6 * 160, ((len(rows) + 5) // 6) * 110), "white")
        draw = ImageDraw.Draw(sheet)
        for index, (club, color) in enumerate(rows):
            x, y = (index % 6) * 160, (index // 6) * 110
            logo = Image.open(LOGOS / f"{club['logoAsset']}.imageset" / f"{club['logoAsset']}.png").convert("RGBA")
            logo.thumbnail((70, 70))
            sheet.paste(logo, (x + 5, y + 5), logo)
            draw.rectangle([x + 85, y + 10, x + 150, y + 70], fill=color or "#FFFFFF", outline="#999999")
            draw.text((x + 5, y + 82), f"{index} {color or '-'}", fill="black")
        sheet.save(preview)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else None)
