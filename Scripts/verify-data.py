#!/usr/bin/env python3
"""Checks the bundled dictionary and kanji files after a build.

Stops with a list when something is wrong: JSON that does not parse, a word
twice, an empty meaning, a reading that is not kana, a tag the app does not
know, a kanji with no row, or a row that was there at --base (a git revision)
and has since changed.

Usage:  python3 Scripts/verify-data.py [--base REVISION] [--sample N]
"""
import argparse
import json
import pathlib
import random
import re
import subprocess
import unicodedata

ROOT = pathlib.Path(__file__).resolve().parent.parent
FOLDER = "Modules/RingRingSensei/Resources"
PARTS = {"명사", "동사", "い형용사", "な형용사", "부사", "조사", "표현", "기타"}
LEVELS = {"N1", "N2", "N3", "N4", "N5"}
KANA = re.compile("[ぁ-ゖァ-ヺー・ゝゞ]+")
# Kanji the sources have no Korean reading for, and one (歷) they have no Japanese
# reading for.
UNKNOWN = set("秭鱝挘枠雫歷")


def is_kanji(c):
    return "\u3400" <= c <= "\u9fff" or c >= "\U00020000"


def main():
    options = argparse.ArgumentParser()
    options.add_argument("--base", default="HEAD")
    options.add_argument("--sample", type=int, default=0)
    args = options.parse_args()
    problems = []

    def load(name):
        return json.loads((ROOT / FOLDER / name).read_text())

    def before(name):
        shown = subprocess.run(["git", "-C", str(ROOT), "show", f"{args.base}:{FOLDER}/{name}"], capture_output=True)
        return json.loads(shown.stdout) if shown.returncode == 0 else None

    kanji = set()
    for name in ("seed-dictionary.json", "seed-dictionary-en.json"):
        rows, old = load(name), before(name) or []
        kanji |= {unicodedata.normalize("NFC", c) for r in rows for c in r["l"] if is_kanji(c)}
        if rows[:len(old)] != old:
            problems.append(f"{name}: a row of {args.base} changed or moved")
        keys = [(r["l"], r["r"]) for r in rows]
        if len(set(keys)) != len(keys):
            problems.append(f"{name}: repeated words")
        for r in rows:
            if not all(isinstance(r.get(k), str) and r[k].strip() for k in "lrk"):
                problems.append(f"{name}: empty field in {r}")
            if (r.get("p") or "명사") not in PARTS or (r.get("j") or "N1") not in LEVELS:
                problems.append(f"{name}: unknown tag in {r}")
        for r in rows[len(old):]:
            if not KANA.fullmatch(r["r"]):
                problems.append(f"{name}: reading is not kana: {r}")
            if name == "seed-dictionary.json" and not re.search("[가-힣]", r["k"]):
                problems.append(f"{name}: no Korean in {r}")
        if name == "seed-dictionary.json":
            korean_words = set(keys)
        else:
            missing = korean_words - set(keys)
            print(f"{name}: {len(missing)} Korean rows have no English one {sorted(missing)[:10]}")
        print(f"{name}: {len(rows)} rows, {len(old)} before, {len(rows[0])} fields")
        if args.sample:
            for r in random.sample(rows[len(old):], min(args.sample, len(rows) - len(old))):
                print("   ", r["l"], r["r"], r["k"], r.get("p"), r.get("j"))

    table = [line.split("\t") for line in (ROOT / "Scripts/data/kanji.tsv").read_text().splitlines()
             if not line.startswith("#")]
    wanted = kanji | {row[0] for row in table if row[7]}
    for name in ("kanji-ko.json", "kanji-en.json", "kanji-readings.json"):
        rows, old = load(name), before(name) or {}
        if any(rows.get(c) != value for c, value in old.items()):
            problems.append(f"{name}: a kanji of {args.base} changed")
        absent = wanted - set(rows)
        print(f"{name}: {len(rows)} kanji, {len(old)} before; without a row: {''.join(sorted(absent)) or 'none'}")
        if absent - UNKNOWN:
            problems.append(f"{name}: no row for {''.join(sorted(absent - UNKNOWN))}")
        for c, value in rows.items():
            if len(c) != 1 or unicodedata.normalize("NFC", c) != c:
                problems.append(f"{name}: bad key {c!r}")
            if name == "kanji-readings.json":
                if not (value["on"] or value["kun"]) or any(re.search("[^ぁ-ゖァ-ヺー.\\-]", x) for x in value["on"] + value["kun"]):
                    problems.append(f"{name}: bad readings for {c}: {value}")
            elif c not in old and not any(value):
                problems.append(f"{name}: empty row for {c}")

    print("\n".join(problems[:40]) if problems else "ok")
    raise SystemExit(bool(problems))


if __name__ == "__main__":
    main()
