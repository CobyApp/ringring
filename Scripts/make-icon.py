#!/usr/bin/env python3
"""Draws the app icon and the launch mark.

링링 is two rings, so the mark is a pair of notes whose heads are rings: one
flat shape on one flat colour, like the posters inside the app. Pink on yellow
rather than white on pink, which is Apple Music's icon.

Usage: python3 Scripts/make-icon.py   (needs Pillow)
"""
import pathlib

from PIL import Image, ImageDraw

ASSETS = pathlib.Path(__file__).resolve().parent.parent / "App" / "Resources" / "Assets.xcassets"
SIZE = 1024
SCALE = 4  # drawn large and reduced, for smooth edges

YELLOW = (255, 221, 45)
PINK = (255, 45, 104)

RADIUS, WEIGHT = 160, 76       # the rings, and the thickness of every stroke
LEFT, RIGHT = (336, 678), (688, 610)
TOP, SLOPE, BEAM = 298, 68, 62


def shape():
    """The mark, as a mask."""
    mask = Image.new("L", (SIZE * SCALE,) * 2, 0)
    draw = ImageDraw.Draw(mask)

    def disc(centre, radius, value=255):
        x, y = centre
        draw.ellipse([(v * SCALE) for v in (x - radius, y - radius, x + radius, y + radius)], fill=value)

    def stroke(a, b):
        draw.line([v * SCALE for v in (*a, *b)], fill=255, width=WEIGHT * SCALE)
        disc(a, WEIGHT / 2)
        disc(b, WEIGHT / 2)

    stems = [centre[0] + RADIUS - WEIGHT / 2 for centre in (LEFT, RIGHT)]
    stroke((stems[0], LEFT[1]), (stems[0], TOP))
    stroke((stems[1], RIGHT[1]), (stems[1], TOP - SLOPE))
    for drop in range(0, BEAM + 1, 2):
        stroke((stems[0], TOP + drop), (stems[1], TOP - SLOPE + drop))
    for centre in (LEFT, RIGHT):
        disc(centre, RADIUS)
        disc(centre, RADIUS - WEIGHT, 0)
    return mask.resize((SIZE, SIZE), Image.Resampling.LANCZOS)


def main():
    mask = shape()

    def on(ground, ink):
        image = Image.new("RGB", (SIZE, SIZE), ground)
        image.paste(ink, mask=mask)
        return image

    def cut_out(ink):
        image = Image.new("RGBA", (SIZE, SIZE), ink + (0,))
        image.putalpha(mask)
        return image

    icons = ASSETS / "AppIcon.appiconset"
    on(YELLOW, PINK).save(icons / "icon-1024.png", optimize=True)
    # iOS puts its own dark ground behind this one, and its tint over the next.
    cut_out(YELLOW).save(icons / "icon-dark.png", optimize=True)
    on((0, 0, 0), (255, 255, 255)).convert("L").save(icons / "icon-tinted.png", optimize=True)

    mark = cut_out(PINK).crop(mask.getbbox())
    side = max(mark.size)
    square = Image.new("RGBA", (side, side), PINK + (0,))
    square.paste(mark, ((side - mark.width) // 2, (side - mark.height) // 2))
    for scale in (2, 3):
        square.resize((96 * scale,) * 2, Image.Resampling.LANCZOS).save(
            ASSETS / "LaunchMark.imageset" / f"launch@{scale}x.png", optimize=True)


if __name__ == "__main__":
    main()
