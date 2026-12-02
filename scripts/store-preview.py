#!/usr/bin/env python3
"""Cut a raw screen recording into an App Store preview: one caption per scene, Apple's size, 30 fps, silent stereo.

    scripts/store-preview.py <ios|mac> <raw.mov> <marks.txt> <recording start, seconds since 1970> <out.mp4>

Run by scripts/store-preview.sh. Marks are `<scene> <seconds since 1970>` lines, written while the app was recorded;
each scene runs from its mark for at most its length below, so waits are cut, never sped up. Pillow and ffmpeg.
"""

from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

try:
    from PIL import Image, ImageDraw, ImageFont
except ImportError:
    sys.exit("Pillow is required:  python3 -m pip install --user Pillow")

FONT = "/System/Library/Fonts/SFNS.ttf"
PAPER = (251, 250, 248)
INK = (26, 23, 20)
LINE = (232, 227, 220)

# Scene, longest it runs in seconds, caption. The shot list: docs/how-it-works/store-preview.md.
SCENES = {
    "ios": [
        ("inbox", 4.0, "Every letter gets a name."),
        ("letter", 4.0, "What to pay, and by when."),
        ("file", 6.5, "One tap to file it."),
        ("upcoming", 4.0, "Due dates next to your calendar."),
        ("folder", 5.0, "Your car's papers, read for you."),
        ("end", 3.0, "Stays on your devices."),
    ],
    "mac": [
        ("inbox", 3.0, "Drop in a scan."),
        ("reading", 6.0, "Your Mac reads it. Nothing leaves it."),
        ("letter", 5.0, "What to do goes to Reminders."),
        ("upcoming", 5.0, "Deadlines next to your calendar."),
        ("folder", 5.0, "Every paper in its place."),
    ],
}
# The reading wait on the Mac is cut: its scene shows reading under way, then jumps to the moment the letter got its name.
# Each piece: the mark it starts from, seconds after that mark, length.
JUMPS = {"mac": {"reading": [("inbox", 3.0, 2.5), ("named", 0.0, 3.5)]}}
# The clocks of the recorder and the app don't start together, so the cuts line up on a moment you can see: the big
# change on screen, after it stood still this many seconds, nearest to where the app's own mark puts this scene.
ANCHOR = {"ios": ("letter", 6.0), "mac": ("letter", 3.5)}
SIZE = {"ios": (886, 1920), "mac": (1920, 1080)}
BAND = {"ios": 150, "mac": 110}


def caption_png(text: str, width: int, band: int, path: Path) -> None:
    image = Image.new("RGBA", (width, band), PAPER + (255,))
    draw = ImageDraw.Draw(image)
    face = ImageFont.truetype(FONT, int(band * 0.32))
    face.set_variation_by_name("Semibold")
    box = draw.textbbox((0, 0), text, font=face)
    x = (width - (box[2] - box[0])) / 2 - box[0]
    y = (band - (box[3] - box[1])) / 2 - box[1] + band * 0.04
    draw.text((x, y), text, font=face, fill=INK)
    draw.line([(0, band - 1), (width, band - 1)], fill=LINE, width=2)
    image.save(path)


def screen_changes(raw: str) -> list[float]:
    run = subprocess.run(
        ["ffmpeg", "-hide_banner", "-i", raw, "-vf", "scale=320:-2,select='gt(scene,0.01)',showinfo", "-f", "null", "-"],
        capture_output=True, text=True, check=True,
    )
    return [float(part.split(":")[1].split()[0]) for part in run.stderr.split() if part.startswith("pts_time:")]


def shift_to_screen(raw: str, marks: dict[str, float], platform: str) -> None:
    anchor, still = ANCHOR[platform]
    changes = screen_changes(raw)
    after_still = [b for a, b in zip([float("-inf")] + changes, changes) if b - a >= still]
    seen = min(after_still, key=lambda at: abs(at - marks[anchor]), default=None)
    if seen is None or abs(seen - marks[anchor]) > 10:
        sys.exit(f"❌ Couldn't find the '{anchor}' tap in the recording.")
    shift = seen - marks[anchor]
    for name in marks:
        marks[name] += shift


def main() -> None:
    platform, raw, marks_file, started, out = sys.argv[1:6]
    width, height = SIZE[platform]
    band = BAND[platform]
    marks = {}
    for line in Path(marks_file).read_text().split("\n"):
        if line.strip() and not line.startswith("window "):
            name, at = line.split()
            marks[name] = float(at) - float(started)

    shift_to_screen(raw, marks, platform)

    pieces = []  # (start in the recording, length, caption)
    for name, longest, text in SCENES[platform]:
        jump = JUMPS.get(platform, {}).get(name)
        if jump:
            pieces += [(marks[mark] + after, length, text) for mark, after, length in jump]
            continue
        names = list(marks)
        following = names[names.index(name) + 1]
        pieces.append((marks[name], min(longest, marks[following] - marks[name]), text))
    total = sum(length for _, length, _ in pieces)
    if not 15 <= total <= 30:
        sys.exit(f"❌ The cut is {total:.1f} s; Apple takes 15 to 30 s.")

    if platform == "ios":
        fit = f"scale={width}:-2:flags=lanczos,crop={width}:{height}:0:0"
    else:
        fit = f"scale={width}:{height}:force_original_aspect_ratio=decrease:flags=lanczos,pad={width}:{height}:(ow-iw)/2:(oh-ih)/2:color=0xFBFAF8"

    with tempfile.TemporaryDirectory() as work:
        inputs = ["-i", raw]
        chains, labels = [], []
        for index, (start, length, text) in enumerate(pieces):
            png = Path(work) / f"caption-{index}.png"
            caption_png(text, width, band, png)
            inputs += ["-i", str(png)]
            chains.append(
                # The recorders add frames only when the screen changes: fill in the still ones before cutting.
                f"[0:v]fps=30,trim=start={start:.3f}:duration={length:.3f},setpts=PTS-STARTPTS,{fit},setsar=1[v{index}];"
                f"[v{index}][{index + 1}:v]overlay=0:0[c{index}]"
            )
            labels.append(f"[c{index}]")
        graph = ";".join(chains) + f";{''.join(labels)}concat=n={len(pieces)}:v=1:a=0,format=yuv420p[out]"
        subprocess.run(
            ["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", *inputs,
             "-f", "lavfi", "-t", f"{total:.3f}", "-i", "anullsrc=channel_layout=stereo:sample_rate=48000",
             "-filter_complex", graph, "-map", "[out]", "-map", f"{len(pieces) + 1}:a",
             "-c:v", "libx264", "-profile:v", "high", "-level", "4.0", "-r", "30", "-b:v", "11M", "-maxrate", "12M",
             "-bufsize", "24M", "-c:a", "aac", "-b:a", "256k", "-ar", "48000", "-ac", "2", "-t", f"{total:.3f}",
             "-movflags", "+faststart", out],
            check=True,
        )
    print(f"✅ {out}: {width}x{height}, {total:.1f} s")


if __name__ == "__main__":
    main()
