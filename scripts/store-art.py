#!/usr/bin/env python3
"""The App Store header and search results pictures (iOS 27 and iPadOS 27), from the raw iPhone screenshots.

    scripts/store-art.py

Input:  build/screenshots/iphone-6.9/light/01-inbox.png  (scripts/screenshots.sh)
Output: fastlane/store-art/header.png   3840x1646 (21:9)
        fastlane/store-art/search.png   3840x2560 (3:2)
        build/store-art/*-safe.png: the same with Apple's art safe area outlined, for checking only.

Everything that must be seen sits in Apple's art safe area (centred; the store crops the rest per device and
orientation): header 1646x661 at (1097, 493), search 2168x1030 at (836, 765). Outside it, only background.
Pillow only; type is the system's SF Pro.
"""

from __future__ import annotations

import sys
from pathlib import Path

try:
    from PIL import Image, ImageDraw, ImageFilter, ImageFont
except ImportError:
    sys.exit("Pillow is required:  python3 -m pip install --user Pillow")

REPO_ROOT = Path(__file__).resolve().parent.parent
RAW = REPO_ROOT / "build" / "screenshots" / "iphone-6.9" / "light" / "01-inbox.png"
OUT = REPO_ROOT / "fastlane" / "store-art"
FONT = "/System/Library/Fonts/SFNS.ttf"
PAPER = (251, 250, 248)
INK = (26, 23, 20)
MUTED = (113, 106, 99)
SAFE_LINE = (0, 102, 204)

# Cards on the raw 1320x2868 Inbox: (left, top, right, bottom).
CARDS = {
    "linden": (60, 914, 1260, 1362),
    "bramblewood": (60, 1400, 1260, 1946),
    "tallow": (60, 1983, 1260, 2612),
}
SAFE = {"header": (1097, 493, 1646, 661), "search": (836, 765, 2168, 1030)}


def font(px: int, weight: str) -> ImageFont.FreeTypeFont:
    face = ImageFont.truetype(FONT, px)
    face.set_variation_by_name(weight)
    return face


def rounded(image: Image.Image, radius: int) -> Image.Image:
    mask = Image.new("L", image.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, image.width - 1, image.height - 1], radius, fill=255)
    out = image.convert("RGBA")
    out.putalpha(mask)
    return out


def paste_with_shadow(canvas: Image.Image, piece: Image.Image, x: int, y: int, blur: int, alpha: int) -> None:
    shadow = Image.new("RGBA", (piece.width + blur * 4, piece.height + blur * 4), (0, 0, 0, 0))
    silhouette = Image.new("RGBA", piece.size, (0, 0, 0, alpha))
    shadow.paste(silhouette, (blur * 2, blur * 2 + blur // 2), piece)
    shadow = shadow.filter(ImageFilter.GaussianBlur(blur))
    canvas.alpha_composite(shadow, (x - blur * 2, y - blur * 2))
    canvas.alpha_composite(piece, (x, y))


def card(raw: Image.Image, name: str, width: int) -> Image.Image:
    piece = raw.crop(CARDS[name])
    scale = width / piece.width
    piece = piece.resize((width, round(piece.height * scale)), Image.LANCZOS)
    return rounded(piece, round(56 * scale))


def header(raw: Image.Image) -> Image.Image:
    canvas = Image.new("RGBA", (3840, 1646), PAPER + (255,))
    sx, sy, sw, sh = SAFE["header"]
    # Background only, outside the safe area: the letters before and after, smaller, fading off both sides.
    for name, x in (("linden", 180), ("tallow", 2800)):
        side = card(raw, name, 860)
        faded = side.copy()
        faded.putalpha(side.getchannel("A").point(lambda a: a * 45 // 100))
        paste_with_shadow(canvas, faded, x, (1646 - side.height) // 2, 30, 30)
    # Key art: one letter, named, filed and with its to-do, filling the safe area.
    hero = card(raw, "bramblewood", 1200)
    hero = hero.resize((round(hero.width * sh / hero.height * 0.96), round(sh * 0.96)), Image.LANCZOS)
    paste_with_shadow(canvas, hero, sx + (sw - hero.width) // 2, sy + (sh - hero.height) // 2, 40, 46)
    return canvas


def search(raw: Image.Image) -> Image.Image:
    canvas = Image.new("RGBA", (3840, 2560), PAPER + (255,))
    sx, sy, sw, sh = SAFE["search"]
    draw = ImageDraw.Draw(canvas)
    # Words: inside the safe area's left half.
    title = font(132, "Semibold")
    body = font(64, "Regular")
    lines = ["Paperwork, bills", "& deadlines."]
    y = sy + 150
    for line in lines:
        draw.text((sx + 40, y), line, font=title, fill=INK)
        y += 150
    y += 50
    for line in ["Scan a letter. Dom names it,", "files it and reminds you."]:
        draw.text((sx + 44, y), line, font=body, fill=MUTED)
        y += 86
    # The phone: Inbox's title and first cards inside the safe area's right half; its top and bottom may be cropped.
    scale = 0.62
    screen = raw.resize((round(raw.width * scale), round(raw.height * scale)), Image.LANCZOS)
    bezel = 24
    phone = Image.new("RGBA", (screen.width + bezel * 2, screen.height + bezel * 2), INK + (255,))
    phone = rounded(phone, 150)
    phone.alpha_composite(rounded(screen, 126), (bezel, bezel))
    x = sx + sw - phone.width - 40
    paste_with_shadow(canvas, phone, x, sy - 360, 50, 40)
    return canvas


def outlined(image: Image.Image, name: str) -> Image.Image:
    out = image.copy()
    sx, sy, sw, sh = SAFE[name]
    ImageDraw.Draw(out).rectangle([sx, sy, sx + sw, sy + sh], outline=SAFE_LINE, width=8)
    return out


def main() -> None:
    if not RAW.exists():
        sys.exit(f"❌ No {RAW.relative_to(REPO_ROOT)}: run scripts/screenshots.sh first.")
    raw = Image.open(RAW).convert("RGBA")
    OUT.mkdir(parents=True, exist_ok=True)
    for name, image in (("header", header(raw)), ("search", search(raw))):
        image.convert("RGB").save(OUT / f"{name}.png")
        (REPO_ROOT / "build" / "store-art").mkdir(parents=True, exist_ok=True)
        outlined(image, name).convert("RGB").save(REPO_ROOT / "build" / "store-art" / f"{name}-safe.png")
        print(f"✅ fastlane/store-art/{name}.png {image.width}x{image.height}")


if __name__ == "__main__":
    main()
