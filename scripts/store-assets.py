#!/usr/bin/env python3
"""Frame the raw store screenshots in Warm Studio: paper, ink, one word in Dom blue.

    scripts/store-assets.py [iphone-6.9 | iphone-duo | mac ...]   (all three when none is named)

Input:  build/screenshots/iphone-6.9/light/NN-<name>.png  (scripts/screenshots.sh)
        build/screenshots/iphone-duo/light/NN-<name>.png  (scripts/screenshots.sh duo)
        build/screenshots/mac/light/NN-<name>.png         (scripts/mac-screenshots.sh)
Output: fastlane/screenshots/ios/en-US/NN-<name>.png      1320x2868, the iPhone 6.9" set (committed)
        fastlane/screenshots/ios-duo/en-US/NN-<name>.png  2853x2007, the iPhone Duo's inner screen (committed)
        fastlane/screenshots/mac/en-US/NN-<name>.png      2880x1800 (committed)

Reads PNGs off disk, never a device. Pillow only (python3 -m pip install --user Pillow); type is the system's
SF Pro (/System/Library/Fonts/SFNS.ttf). Layout numbers are fractions of the canvas width, after Rather's frames.
"""

from __future__ import annotations

import itertools
import sys
from pathlib import Path

try:
    from PIL import Image, ImageDraw, ImageFilter, ImageFont
except ImportError:
    sys.exit("Pillow is required:  python3 -m pip install --user Pillow")

REPO_ROOT = Path(__file__).resolve().parent.parent
RAW = REPO_ROOT / "build" / "screenshots"
OUT = REPO_ROOT / "fastlane" / "screenshots"
FONT = "/System/Library/Fonts/SFNS.ttf"

# Kicker and caption per screenshot; `*word*` is in Dom blue. The shot list: docs/how-it-works/store-screenshots.md.
CAPTIONS = {
    "iphone-6.9": {
        "01-inbox": ("Inbox", "Every letter gets a name and a *place*."),
        "02-letter": ("Bills", "What to pay, and *by when*."),
        "03-folder": ("Folders", "Your car's papers, read for *you*."),
        "04-upcoming": ("Upcoming", "Due dates next to your *calendar*."),
        "05-rules": ("Sorting rules", "Say it once. Dom *remembers*."),
    },
    "mac": {
        "01-letter": ("On your Mac", "The letter and what it *asks* of you."),
        "02-upcoming": ("Plan the week", "Bills, dates and *birthdays* together."),
        "03-folder": ("Folders", "Plate, policy, notice. *At a glance*."),
    },
}

PAPER = "#FBFAF8"
INK = "#1A1714"
MUTED = "#716A63"
BLUE = "#0066CC"
LINE = "#E8E3DC"


CAPTIONS["iphone-duo"] = CAPTIONS["iphone-6.9"]


class Layout:
    def __init__(self, canvas, inset, top, kicker, caption, min_caption, screen_inset, screen_top, radius, ring, drop, blur):
        self.canvas = canvas
        self.inset = inset
        self.top = top
        self.kicker = kicker
        self.caption = caption
        self.min_caption = min_caption
        self.screen_inset = screen_inset
        self.screen_top = screen_top
        self.radius = radius  # of the screen's width
        self.ring = ring
        self.drop = drop
        self.blur = blur


LAYOUTS = {
    "iphone-6.9": Layout((1320, 2868), 0.08, 0.09, 0.044, 0.088, 0.064, 0.09, 0.47, 0.125, 0.006, 0.04, 0.12),
    "iphone-duo": Layout((2853, 2007), 0.11, 0.045, 0.018, 0.038, 0.03, 0.11, 0.25, 0.03, 0.002, 0.012, 0.04),
    "mac": Layout((2880, 1800), 0.11, 0.045, 0.018, 0.038, 0.03, 0.11, 0.27, 0.012, 0.002, 0.012, 0.04),
}
KICKER_TRACKING = 0.08
CAPTION_TRACKING = -0.02
CAPTION_LEADING = 1.06
SHADOW_ALPHA = 46


def font(px: int, weight: str) -> ImageFont.FreeTypeFont:
    face = ImageFont.truetype(FONT, px)
    face.set_variation_by_name(weight)
    return face


def parse(text: str) -> list[tuple[str, bool]]:
    words, marked = [], False
    for word in text.split():
        starts, ends = word.startswith("*"), word.rstrip(".,?!").endswith("*")
        marked = marked or starts
        words.append((word.replace("*", ""), marked))
        marked = marked and not ends
    return words


def tracked_width(text: str, face: ImageFont.FreeTypeFont, tracking: float) -> float:
    return face.getlength(text) + tracking * face.size * max(len(text) - 1, 0)


def draw_tracked(draw, x, baseline, text, face, tracking, fill) -> float:
    for i, char in enumerate(text):
        offset = face.getlength(text[:i]) + tracking * face.size * i
        draw.text((x + offset, baseline), char, font=face, fill=fill, anchor="ls")
    return x + tracked_width(text, face, tracking)


def balance(words, face, max_width):
    """Fewest lines that fit, then the most even ones (CSS text-wrap: balance)."""

    def width(line):
        return tracked_width(" ".join(w for w, _ in line), face, CAPTION_TRACKING)

    for count in range(1, len(words) + 1):
        best = None
        for cuts in itertools.combinations(range(1, len(words)), count - 1):
            bounds = (0, *cuts, len(words))
            lines = [words[a:b] for a, b in zip(bounds, bounds[1:])]
            widest = max(width(line) for line in lines)
            if widest <= max_width and (best is None or widest < best[0]):
                best = (widest, lines)
        if best:
            return best[1]
    return None


def draw_caption(canvas: Image.Image, layout: Layout, kicker: str, caption: str) -> None:
    width = canvas.size[0]
    draw = ImageDraw.Draw(canvas)
    left = width * layout.inset
    max_width = width - 2 * left
    kicker_face = font(round(width * layout.kicker), "Bold")
    ascent, descent = kicker_face.getmetrics()
    line = kicker_face.size * 1.2
    draw_tracked(draw, left, width * layout.top + ascent, kicker.upper(), kicker_face, KICKER_TRACKING, MUTED)
    y = width * layout.top + line + width * 0.02

    words = parse(caption)
    for px in range(round(width * layout.caption), round(width * layout.min_caption) - 1, -2):
        face = font(px, "Semibold")
        lines = balance(words, face, max_width)
        if lines and len(lines) <= 2:
            break
    else:
        sys.exit(f"❌ Caption too long: {caption!r}")
    ascent, descent = face.getmetrics()
    line = face.size * CAPTION_LEADING
    space = face.getlength(" ") + CAPTION_TRACKING * face.size
    for row in lines:
        baseline = y + (line - ascent - descent) / 2 + ascent
        x = left
        for word, marked in row:
            x = draw_tracked(draw, x, baseline, word, face, CAPTION_TRACKING, BLUE if marked else INK) + space
        y += line


def draw_screen(canvas: Image.Image, layout: Layout, shot: Image.Image) -> None:
    """The screen with a soft shadow and a line ring, bleeding off the bottom."""
    width, height = canvas.size
    inset = round(width * layout.screen_inset)
    top = round(width * layout.screen_top) if layout.canvas[0] < layout.canvas[1] else round(height * layout.screen_top)
    target = width - 2 * inset
    screen = shot.resize((target, round(shot.size[1] * target / shot.size[0])), Image.Resampling.LANCZOS)
    radius = round(target * layout.radius)
    visible = min(screen.size[1], height - top)
    mask = Image.new("L", screen.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([(0, 0), (screen.size[0] - 1, visible + radius)], radius=radius, fill=255)
    screen.putalpha(mask)
    screen = screen.crop((0, 0, screen.size[0], visible))

    shadow = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    drop = round(width * layout.drop)
    ImageDraw.Draw(shadow).rounded_rectangle(
        [(inset, top + drop), (inset + target, height + radius + drop)], radius=radius, fill=(0, 0, 0, SHADOW_ALPHA)
    )
    canvas.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(width * layout.blur / 2)))
    ring = max(2, round(width * layout.ring))
    halo = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    ImageDraw.Draw(halo).rounded_rectangle(
        [(inset - ring, top - ring), (inset + target + ring, height + radius)], radius=radius + ring, fill=LINE
    )
    canvas.alpha_composite(halo)
    canvas.alpha_composite(screen, (inset, top))


def without_sidebar(shot: Image.Image) -> Image.Image:
    """The Mac window's sidebar glass draws black when the app pictures its own window: start where the list starts."""
    y = shot.size[1] // 2
    x = next((x for x in range(shot.size[0] // 2) if shot.getpixel((x, y)) != (0, 0, 0)), 0)
    return shot.crop((x, 0, shot.size[0], shot.size[1]))


def compose(device: str, source: Path) -> Image.Image:
    layout = LAYOUTS[device]
    kicker, caption = CAPTIONS[device][source.stem]
    canvas = Image.new("RGBA", layout.canvas, PAPER)
    shot = Image.open(source).convert("RGB")
    if device == "iphone-duo" and shot.size[0] < shot.size[1]:
        # The Duo's inner screen is landscape, but its capture comes as the panel's portrait pixels.
        shot = shot.rotate(-90, expand=True)
    draw_screen(canvas, layout, without_sidebar(shot) if device == "mac" else shot)
    draw_caption(canvas, layout, kicker, caption)
    return canvas.convert("RGB")


def main() -> int:
    missing = []
    folders = {"iphone-6.9": "ios", "iphone-duo": "ios-duo", "mac": "mac"}
    for device in sys.argv[1:] or folders:
        folder = folders[device]
        out = OUT / folder / "en-US"
        out.mkdir(parents=True, exist_ok=True)
        for name in CAPTIONS[device]:
            source = RAW / device / "light" / f"{name}.png"
            if not source.is_file():
                missing.append(f"{device}/{name}")
                continue
            image = compose(device, source)
            dest = out / f"{name}.png"
            image.save(dest, "PNG", optimize=True)
            print(f"🎨 {dest.relative_to(REPO_ROOT)}  {image.size[0]}x{image.size[1]}")
    if missing:
        print("⚠️  No capture, not framed: " + ", ".join(missing))
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
