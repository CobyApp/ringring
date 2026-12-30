#!/usr/bin/env python3
"""Builds the three kanji tables from data/kanji.tsv (see extract-kanji.py):

  kanji-ko.json        [sound, meaning]  夢 → 몽 · 꿈
  kanji-en.json        ["", meaning]     夢 → dream, vision
  kanji-readings.json  on, kun, strokes, and grade: 1–6 for the school years,
                       8 for the rest of the joyo kanji, 9 and 10 for names

A Korean learner already knows most of these characters from Sino-Korean
vocabulary: seeing that 夢 is 「몽」 links it to 몽상 and 악몽 at once, which is a
shortcut no amount of Japanese-side explanation provides.

Rows already in the first two files are kept as they are.

Usage:  python3 Scripts/build-kanji.py
"""
import json
import pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
TABLE = ROOT / "Scripts" / "data" / "kanji.tsv"
RESOURCES = ROOT / "Modules" / "RingRingSensei" / "Resources"


def write(name, table, separators=None):
    path = RESOURCES / name
    path.write_text(json.dumps(table, ensure_ascii=False, separators=separators) + ("\n" if separators else ""))
    print(f"{len(table)} kanji -> {path.relative_to(ROOT)} ({path.stat().st_size // 1024} KB)")


def main():
    korean = json.loads((RESOURCES / "kanji-ko.json").read_text())
    english = json.loads((RESOURCES / "kanji-en.json").read_text())
    readings = {}
    for line in TABLE.read_text().splitlines():
        if line.startswith("#"):
            continue
        kanji, sound, meaning, gloss, on, kun, strokes, grade = line.split("\t")
        if sound:
            korean.setdefault(kanji, [sound, meaning])
        if gloss:
            english.setdefault(kanji, ["", gloss])
        entry = {"on": on.split(), "kun": kun.split()}
        if strokes:
            entry["strokes"] = int(strokes)
        if grade:
            entry["grade"] = int(grade)
        if on or kun:
            readings[kanji] = entry
    write("kanji-ko.json", korean, (",", ":"))
    write("kanji-en.json", english)
    write("kanji-readings.json", readings, (",", ":"))


if __name__ == "__main__":
    main()
