#!/usr/bin/env python3
"""Builds seed-dictionary-en.json, the dictionary an English reader gets.

Two layers, the later never undoing the earlier:

  the rows already shipped     one per Korean row of the first 12,095, with
                               JMdict's gloss. They are kept as they are.

  data/jmdict-common.tsv       every other common word in JMdict, and the
                               English of the Korean rows added since. Written
                               by extract-words.py, so JMdict itself is not
                               needed here.

JMdict is © the Electronic Dictionary Research and Development Group,
CC BY-SA 4.0; the derived table and this file carry the same licence.

Usage: python3 Scripts/build-en-dictionary.py
"""
import json
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
COMMON = ROOT / "Scripts" / "data" / "jmdict-common.tsv"
OUTPUT = ROOT / "Modules" / "RingRingSensei" / "Resources" / "seed-dictionary-en.json"


def main():
    common = []
    for line in COMMON.read_text().splitlines():
        if line and not line.startswith("#"):
            word, reading, part, level, english = line.split("\t")
            common.append({"l": word, "r": reading, "k": english, "p": part, "j": level or None})
    table = {(r["l"], r["r"]) for r in common}

    # What came from the table last time is taken from the table again, so an
    # edit there reaches the output.
    shipped = [r for r in json.loads(OUTPUT.read_text()) if (r["l"], r["r"]) not in table]
    if len(shipped) < 12_000:
        sys.exit(f"refusing to write: only {len(shipped)} of the original rows are left.")

    rows = shipped + common
    if len({(r["l"], r["r"]) for r in rows}) != len(rows):
        sys.exit("refusing to write: a word appears twice.")
    # The separators of the shipped file, so that its rows stay as they were.
    OUTPUT.write_text(json.dumps(rows, ensure_ascii=False))
    print(f"{len(rows)} entries ({len(shipped)} kept, {len(common)} from JMdict)"
          f" -> {OUTPUT.relative_to(ROOT)} ({OUTPUT.stat().st_size // 1024} KB)")


if __name__ == "__main__":
    main()
