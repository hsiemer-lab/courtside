#!/usr/bin/env python3
"""Render the Courtside app icon and in-app logo.

Usage: python3 tools/make_brand.py [preview-dir]

Writes:
  Courtside/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png  (1024 px, no alpha)
  Courtside/Resources/Assets.xcassets/AppLogo.imageset/AppLogo.png    (512 px, transparent ball)
  <preview-dir>/brand-preview.png (optional)
"""
import json
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "Courtside/Resources/Assets.xcassets"
SCALE = 4  # supersampling

ARENA_TOP = (14, 21, 37)
ARENA_BOTTOM = (31, 45, 74)
ORANGE_LIGHT = (255, 150, 72)
ORANGE = (238, 98, 24)
ORANGE_DARK = (190, 66, 10)
SEAM = (28, 20, 16)
LINE = (255, 255, 255)


def gradient(size, top, bottom):
    image = Image.new("RGB", (size, size), top)
    draw = ImageDraw.Draw(image)
    for y in range(size):
        t = y / (size - 1)
        color = tuple(round(top[i] + (bottom[i] - top[i]) * t) for i in range(3))
        draw.line([(0, y), (size, y)], fill=color)
    return image


def ball(size, rotation=-24):
    """Basketball with seams on a transparent canvas of `size`, slightly rotated."""
    s = size * SCALE
    r = s / 2
    w = round(s * 0.024)
    inset = w // 2
    canvas = Image.new("RGBA", (s, s), (0, 0, 0, 0))

    # Radial shading: light top-left, dark bottom-right.
    shade = Image.new("RGBA", (s, s))
    pixels = shade.load()
    cx, cy = s * 0.36, s * 0.30
    max_d = math.hypot(s, s) * 0.72
    for y in range(0, s, 2):
        for x in range(0, s, 2):
            t = min(math.hypot(x - cx, y - cy) / max_d, 1)
            if t < 0.5:
                u = t / 0.5
                c = tuple(round(ORANGE_LIGHT[i] + (ORANGE[i] - ORANGE_LIGHT[i]) * u) for i in range(3))
            else:
                u = (t - 0.5) / 0.5
                c = tuple(round(ORANGE[i] + (ORANGE_DARK[i] - ORANGE[i]) * u) for i in range(3))
            for dx in (0, 1):
                for dy in (0, 1):
                    if x + dx < s and y + dy < s:
                        pixels[x + dx, y + dy] = c + (255,)
    mask = Image.new("L", (s, s), 0)
    ImageDraw.Draw(mask).ellipse([inset, inset, s - 1 - inset, s - 1 - inset], fill=255)
    canvas.paste(shade, (0, 0), mask)

    # Seams on a larger canvas so rotation does not cut them, then clipped to the ball.
    big = s * 2
    seams = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    d = ImageDraw.Draw(seams)
    c = big / 2
    d.line([(c, 0), (c, big)], fill=SEAM, width=w)
    d.line([(0, c), (big, c)], fill=SEAM, width=w)
    offset = s * 0.80
    radius = s * 0.58
    d.ellipse([c - offset - radius, c - radius, c - offset + radius, c + radius], outline=SEAM, width=w)
    d.ellipse([c + offset - radius, c - radius, c + offset + radius, c + radius], outline=SEAM, width=w)
    seams = seams.rotate(rotation, resample=Image.BICUBIC).crop((s // 2, s // 2, s // 2 + s, s // 2 + s))
    clipped = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    clipped.paste(seams, (0, 0), Image.composite(seams, Image.new("RGBA", (s, s)), mask).split()[3])
    canvas.alpha_composite(clipped)

    # Rim exactly on the edge of the ball.
    ImageDraw.Draw(canvas).ellipse([inset, inset, s - 1 - inset, s - 1 - inset], outline=SEAM, width=w)
    return canvas.resize((size, size), Image.LANCZOS)


def app_icon(size=1024):
    s = size * SCALE
    icon = gradient(s, ARENA_TOP, ARENA_BOTTOM).convert("RGBA")
    lines = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(lines)
    lw = round(s * 0.014)
    # Three-point arc and free-throw circle seen from the sideline.
    arc_r = s * 0.62
    d.ellipse([s / 2 - arc_r, s * 1.12 - arc_r, s / 2 + arc_r, s * 1.12 + arc_r], outline=LINE + (70,), width=lw)
    key_w = s * 0.34
    d.rectangle([s / 2 - key_w / 2, s * 0.86, s / 2 + key_w / 2, s * 1.2], outline=LINE + (45,), width=lw)
    ft_r = key_w / 2
    d.ellipse([s / 2 - ft_r, s * 0.86 - ft_r, s / 2 + ft_r, s * 0.86 + ft_r], outline=LINE + (45,), width=lw)
    icon.alpha_composite(lines)

    # Soft glow under the ball.
    glow = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse([s * 0.22, s * 0.6, s * 0.78, s * 0.74], fill=ORANGE + (120,))
    icon.alpha_composite(glow.filter(ImageFilter.GaussianBlur(s * 0.05)))

    b = ball(round(size * 0.54)).resize((round(s * 0.54), round(s * 0.54)), Image.LANCZOS)
    icon.alpha_composite(b, (round(s * 0.23), round(s * 0.15)))
    return icon.resize((size, size), Image.LANCZOS).convert("RGB")


def write_imageset(name, image, folder):
    imageset = ASSETS / folder
    imageset.mkdir(parents=True, exist_ok=True)
    image.save(imageset / f"{name}.png", "PNG", optimize=True)
    return imageset


def main(preview_dir=None):
    icon = app_icon()
    iconset = write_imageset("AppIcon", icon, "AppIcon.appiconset")
    (iconset / "Contents.json").write_text(json.dumps({
        "images": [{"filename": "AppIcon.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}],
        "info": {"author": "xcode", "version": 1},
    }, indent=2) + "\n")

    logo = ball(512)
    logoset = write_imageset("AppLogo", logo, "AppLogo.imageset")
    (logoset / "Contents.json").write_text(json.dumps({
        "images": [{"filename": "AppLogo.png", "idiom": "universal"}],
        "info": {"author": "xcode", "version": 1},
    }, indent=2) + "\n")

    if preview_dir:
        out = Path(preview_dir)
        out.mkdir(parents=True, exist_ok=True)
        board = Image.new("RGB", (1500, 560), (245, 245, 245))
        board.paste(icon.resize((512, 512), Image.LANCZOS), (24, 24))
        # Rounded icon mask as iOS shows it.
        mask = Image.new("L", (300, 300), 0)
        ImageDraw.Draw(mask).rounded_rectangle([0, 0, 299, 299], radius=68, fill=255)
        board.paste(icon.resize((300, 300), Image.LANCZOS), (570, 24), mask)
        small = Image.new("L", (120, 120), 0)
        ImageDraw.Draw(small).rounded_rectangle([0, 0, 119, 119], radius=27, fill=255)
        board.paste(icon.resize((120, 120), Image.LANCZOS), (570, 360), small)
        dark = Image.new("RGB", (560, 512), ARENA_TOP)
        dark.paste(logo.resize((200, 200), Image.LANCZOS), (40, 40), logo.resize((200, 200), Image.LANCZOS))
        board.paste(dark, (910, 24))
        board.save(out / "brand-preview.png")
        print(out / "brand-preview.png")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else None)
