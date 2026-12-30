#!/usr/bin/env python3
"""Writes data/kanji.tsv: Korean sound and meaning, English meaning, readings
and strokes for every kanji the app may be asked about — joyo, jinmeiyo, and
every kanji in the two dictionaries. Run it after they are built.

Nothing here is made up. The Korean label is looked for in this order, first
under the character's old form (広 is 廣, 넓을 광) and then under its own:

  1. English Wiktionary's eumhun for the Korean reading of the character
  2. libhangul's hanja.txt
  3. the sound alone, from KANJIDIC2 or Unihan

Characters none of them know are printed and left out. Below are the choices a
reader has to make: characters whose Korean meaning is another thing altogether
in Japanese (鮎 is a catfish in Korean and a sweetfish in Japanese) keep only
the sound, and where a source lists several meanings, the plain one is picked.
A picked meaning must be in the sources, or the script stops.

  --kanjidic  kanjidic2-en-*.json      github.com/scriptin/jmdict-simplified  CC BY-SA 4.0
  --unihan    the Unihan directory     unicode.org                            Unicode License
  --hanja     hanja.txt                github.com/libhangul/libhangul         BSD 3-Clause
  --enwikt    English Wiktionary, Korean   kaikki.org (JSONL)                 CC BY-SA, GFDL

Usage:  python3 -I Scripts/extract-kanji.py --kanjidic … --unihan … --hanja … --enwikt …
"""
import argparse
import collections
import json
import pathlib
import re
import sys
import unicodedata

ROOT = pathlib.Path(__file__).resolve().parent.parent
RESOURCES = ROOT / "Modules" / "RingRingSensei" / "Resources"
OUTPUT = ROOT / "Scripts" / "data" / "kanji.tsv"

SOUND_ONLY = set("鮎鮪椿萩柊咬串偲茸蛸沖嵐萱鮭蕪拵掟沓狸繰脇葱襖誂這麿椅蜻蛉距跪鮑翳熔鋏薯藷鷂")

# JIS's simplified forms, which Unihan does not all tie to the full one.
OLD_FORMS = dict(zip("唇亘尭萠聡姫穣倶冨巌毀滝祢篭繋蝋蝿醤頬駈鴬鹸薗徳",
                     "脣亙堯萌聰姬穰俱富巖毁瀧禰籠繫蠟蠅醬頰驅鶯鹼園德"))

PICKED = dict(pair.split("=") for pair in """
也=어조사 亥=돼지 僑=붙어살 卯=토끼 吾=나 哉=어조사 喧=지껄일 喩=비유할 墾=개간할 壺=항아리 宕=방탕할 寅=범 寓=붙어살
尤=더욱 巳=뱀 庸=떳떳할 弊=폐단 弾=탄알 彷=방황할 徨=방황할 忽=홀연 惟=생각할 憚=꺼릴 懇=간절할 抹=바를 搭=탈 摂=끌
斎=재계할 昭=밝을 暢=화창할 机=책상 梧=오동나무 梳=머리빗을 楯=방패 楷=본뜰 樽=술단지 櫂=노 汝=너 港=항구 漸=점점
猶=오히려 畑=밭 碑=비석 磐=반석 秦=진나라 粛=엄숙할 粟=조 粋=순수할 紐=단추 緻=빽빽할 縦=세로 翠=푸를 耶=어조사
胡=오랑캐 脩=닦을 航=배질할 蒐=모을 蒔=모종낼 蔭=그늘 蘇=깨어날 衛=지킬 詔=조서 詢=물을 詩=글귀 諧=고를 謂=이를 蹟=자취
輔=도울 逮=잡아가둘 醇=순수할 釘=못 銃=총 鍼=침 閥=가문 闊=넓을 陪=모실 需=찾을 靖=편안할 須=모름지기 頌=칭송할 頗=자못
翻=번역할 騒=흔들릴
""".split())


def is_kanji(c):
    return "\u3400" <= c <= "\u9fff" or c >= "\U00020000"


def code(text):
    return chr(int(re.match(r"U\+(\w+)", text)[1], 16))


def eumhun(text):
    """「넓을 광」 → (광, 넓을). A gloss of a compound (「무엇의」) is not one."""
    words = text.rsplit(" ", 1)
    if (len(words) != 2 or not re.fullmatch("[가-힣]", words[1]) or not re.fullmatch("[가-힣 ]+", words[0])
            or words[0].endswith("의") or len(words[0].replace(" ", "")) > 6):
        return None
    return words[1], words[0]


class Sources:
    def __init__(self, args):
        self.dic = {c["literal"]: c for c in json.load(open(args.kanjidic))["characters"]}
        self.wiktionary = collections.defaultdict(list)
        for line in open(args.enwikt, encoding="utf8"):
            if '"eumhun"' in line:
                x = json.loads(line)
                for form in x.get("forms", []):
                    if "eumhun" in form.get("tags", []) and (label := eumhun(form["form"])):
                        if label not in self.wiktionary[x["word"]]:
                            self.wiktionary[x["word"]].append(label)
        self.hanja = collections.defaultdict(list)
        for line in open(args.hanja, encoding="utf8"):
            if m := re.match(r"^([가-힣]):(.):(.*)$", line.rstrip("\n")):
                self.hanja[m[2]] += [
                    (m[1], label[1]) for g in m[3].split(",") if (label := eumhun(g.strip()))]
        unihan = pathlib.Path(args.unihan)
        self.variants = collections.defaultdict(dict)
        for cells in self.rows(unihan / "Unihan_Variants.txt"):
            self.variants[code(cells[0])][cells[1]] = [code(x) for x in cells[2].split()]
        self.hangul = {
            code(cells[0]): [x.split(":")[0] for x in cells[2].split()]
            for cells in self.rows(unihan / "Unihan_Readings.txt") if cells[1] == "kHangul"}

    @staticmethod
    def rows(path):
        for line in open(path, encoding="utf8"):
            cells = line.rstrip("\n").split("\t")
            if len(cells) == 3:
                yield cells

    def groups(self, c):
        return (self.dic.get(c, {}).get("readingMeaning") or {"groups": []})["groups"]

    def readings(self, c, kind):
        return list(dict.fromkeys(r["value"] for g in self.groups(c) for r in g["readings"] if r["type"] == kind))

    def english(self, c):
        found = [m["value"].strip() for g in self.groups(c) for m in g["meanings"] if m.get("lang", "en") == "en"]
        return ", ".join(list(dict.fromkeys(filter(None, found)))[:3])

    def sounds(self, c):
        return self.readings(c, "korean_h") + self.hangul.get(c, [])

    def korean(self, c):
        """(sound, meanings) or None."""
        tables = self.variants[c]
        old = [OLD_FORMS[c]] if c in OLD_FORMS else tables.get("kJapaneseOldVariant", [])
        near = [x for key in ("kTraditionalVariant", "kZVariant", "kSemanticVariant") for x in tables.get(key, [])]
        forms = list(dict.fromkeys([*old, c, *near]))
        for form in forms:
            order = {s: i for i, s in reversed(list(enumerate(self.sounds(form))))}
            for source in (self.wiktionary, self.hanja):
                if labels := sorted(source.get(form, []), key=lambda x: order.get(x[0], 99)):
                    sound = labels[0][0]
                    everything = [m for table in (self.wiktionary, self.hanja) for s, m in table.get(form, []) if s == sound]
                    return sound, [m for s, m in labels if s == sound] + everything
        for form in forms:
            if self.sounds(form):
                return self.sounds(form)[0], []
        return None


def main():
    options = argparse.ArgumentParser()
    for name in ("kanjidic", "unihan", "hanja", "enwikt"):
        options.add_argument(f"--{name}", required=True)
    sources = Sources(options.parse_args())

    # KANJIDIC lists compatibility forms (U+FA..) beside the plain ones. Swift
    # compares by canonical equivalence, so they would be the same key twice.
    wanted = {unicodedata.normalize("NFC", c) for c, x in sources.dic.items() if x["misc"].get("grade")}
    for name in ("seed-dictionary.json", "seed-dictionary-en.json"):
        for row in json.loads((RESOURCES / name).read_text()):
            wanted |= {unicodedata.normalize("NFC", c) for c in row["l"] if is_kanji(c)}
    wanted |= set(json.loads((RESOURCES / "kanji-ko.json").read_text()))
    wanted = {c for c in wanted if is_kanji(c)}

    lines, silent = [], []
    for c in sorted(wanted):
        sound, meanings = sources.korean(c) or ("", [])
        if c in PICKED:
            if PICKED[c] not in meanings:
                sys.exit(f"{c}: 「{PICKED[c]}」 is not in the sources: {sound} {meanings}")
            meanings = [PICKED[c]]
        if c in SOUND_ONLY:
            meanings = []
        if not sound:
            silent.append(c)
        misc = sources.dic.get(c, {}).get("misc", {})
        kana = lambda kind: " ".join(sources.readings(c, kind))
        lines.append("\t".join([
            c, sound, meanings[0] if meanings else "", sources.english(c), kana("ja_on"), kana("ja_kun"),
            str((misc.get("strokeCounts") or [""])[0]), str(misc.get("grade") or "")]))
    OUTPUT.write_text(
        "# Kanji. Generated by Scripts/extract-kanji.py from KANJIDIC2 (EDRDG, CC BY-SA 4.0), Wiktionary\n"
        "# (CC BY-SA), Unihan (Unicode License) and libhangul's hanja.txt (BSD, notice in data/LICENSE-hanja.txt).\n"
        "# Columns: kanji, Korean sound, Korean meaning, English, on, kun, strokes, grade.\n"
        + "\n".join(lines) + "\n")
    print(f"{len(lines)} kanji -> {OUTPUT.relative_to(ROOT)}; no Korean for {''.join(silent) or 'none'}")


if __name__ == "__main__":
    main()
