#!/usr/bin/env python3
"""Writes the word data that comes from outside sources, so that the builds need
none of them:

  data/jmdict-common.tsv             English rows: every common JMdict word the
                                     dictionary lacks, and the English of every
                                     new Korean row. Read by build-en-dictionary.py.
  additions/words-2-wiktionary.json  Korean rows, filtered as described below.
  additions/words-3-variants.json    other spellings (逢う, 想う) of words the
                                     dictionary already has, with their gloss.

additions/words-1-lyrics.json is written by hand and only read here.

A Korean gloss from Wiktionary is taken only when something else agrees with it:

  pivot      an English Wiktionary entry for a Korean word whose hanja is the
             Japanese headword in its traditional form (Unihan), and whose
             English gloss shares a content word with JMdict's first sense; or
  kowikt     a Korean Wiktionary gloss of the Japanese word whose own English
             Wiktionary gloss shares a content word with JMdict's first sense.

What passed was then read in full; data/wiktionary-review.json holds the rows
thrown out ("drop"), the glosses replaced ("fix"), spellings never to add from any
source ("never"), and other spellings that need their own gloss ("variants").

A kana spelling is added only when it can not take over ordinary kana: three
letters or more, no other common word with that reading, and not a form some
verb or adjective bends into (かった is 買った before it is anything else).
The same goes for kanji spellings that are a form of a verb (取り, 笑え).

The sources are not in the repository:

  --jmdict  JMdict_e.gz                ftp.edrdg.org/pub/Nihongo  CC BY-SA 4.0
  --unihan  Unihan_Variants.txt        unicode.org                Unicode License
  --enwikt  English Wiktionary, Korean     kaikki.org (JSONL)     CC BY-SA, GFDL
  --kowikt  Korean Wiktionary, Japanese    kaikki.org (JSONL)     CC BY-SA, GFDL

Usage:  python3 -I Scripts/extract-words.py --jmdict … --unihan … --enwikt … --kowikt …
"""
import argparse
import collections
import gzip
import importlib.util
import itertools
import json
import pathlib
import re
import xml.etree.ElementTree as ET

ROOT = pathlib.Path(__file__).resolve().parent.parent
SCRIPTS = ROOT / "Scripts"
DATA = SCRIPTS / "data"
ADDITIONS = SCRIPTS / "additions"
RESOURCES = ROOT / "Modules" / "RingRingSensei" / "Resources"
LYRICS = ADDITIONS / "words-1-lyrics.json"
WIKTIONARY = ADDITIONS / "words-2-wiktionary.json"
VARIANTS = ADDITIONS / "words-3-variants.json"
COMMON = DATA / "jmdict-common.tsv"

spec = importlib.util.spec_from_file_location("extract_jmdict", SCRIPTS / "extract-jmdict.py")
jmdict_pos = importlib.util.module_from_spec(spec)
spec.loader.exec_module(jmdict_pos)
part, hira = jmdict_pos.part, jmdict_pos.hira

PRIORITY = {"news1", "ichi1", "spec1", "spec2", "gai1"}
RARE_FORM = {"rK", "sK", "iK", "oK", "io"}
RARE_READING = {"rk", "sk", "ik", "ok"}
UNWANTED = {"vulg", "X", "derog", "arch", "obs", "rare"}
AFFIXES = {"suf", "pref", "ctr", "n-suf", "n-pref", "aux", "aux-v", "aux-adj", "prt", "cop"}
KANJI = re.compile("[\u3400-\u9fff々]")

Entry = collections.namedtuple("Entry", "seq kanji kana senses")


def load_jmdict(path):
    raw = gzip.open(path, "rt", encoding="utf8").read()
    raw = re.sub(r"&(?!amp;|lt;|gt;|quot;|apos;)([\w-]+);", r"\1", raw[raw.index("<JMdict>"):])
    entries = []
    for e in ET.fromstring(raw):
        texts = lambda node, tag: [x.text for x in node.findall(tag)]
        kanji = [(k.findtext("keb"), set(texts(k, "ke_pri")), set(texts(k, "ke_inf"))) for k in e.findall("k_ele")]
        kana = [
            (r.findtext("reb"), set(texts(r, "re_pri")), set(texts(r, "re_inf")),
             texts(r, "re_restr"), r.find("re_nokanji") is not None)
            for r in e.findall("r_ele")
        ]
        senses, tags = [], []
        for s in e.findall("sense"):
            tags = texts(s, "pos") or tags
            senses.append((tags, set(texts(s, "misc")), texts(s, "gloss")))
        entries.append(Entry(int(e.findtext("ent_seq")), kanji, kana, senses))
    return entries


def priorities(entry):
    return set().union(*(k[1] for k in entry.kanji), *(r[1] for r in entry.kana))


def rank(tags):
    bands = [int(t[2:]) for t in tags if t.startswith("nf")]
    return (min(bands) if bands else 60) - 12 * ("ichi1" in tags) - 8 * ("spec1" in tags)


def usually_kana(entry):
    return "uk" in entry.senses[0][1]


def word_part(entry):
    tags = entry.senses[0][0]
    return part(tags) or ("부사" if any(t.startswith("adv") for t in tags) else "명사")


def readings_of(entry, spelling):
    return [r for r in entry.kana if not r[2] & RARE_READING and not r[4] and (not r[3] or spelling in r[3])]


# How a verb or adjective is written in the middle of a line. A headword equal to
# one of these would answer for the verb.
ROWS = {"う": "いわえおっ", "く": "きかけこい", "ぐ": "ぎがげごい", "す": "しさせそし", "つ": "ちたてとっ",
        "ぬ": "になねのん", "ぶ": "びばべぼん", "む": "みまめもん", "る": "りられろっ"}


def bent_forms(text, tags):
    forms = set()
    for tag in tags:
        if tag.startswith("v1"):
            stem = text[:-1]
            forms |= {stem + end for end in ("", "た", "て", "よう", "ろ", "れば", "ない", "たい", "ます")}
        elif tag.startswith("v5") and text[-1] in ROWS:
            stem, row = text[:-1], ROWS[text[-1]]
            voiced = text[-1] in "ぐぬぶむ"
            forms |= {stem + kana for kana in row}
            forms |= {stem + row[4] + end for end in (("だ", "で") if voiced else ("た", "て"))}
            forms |= {stem + row[1] + "ない", stem + row[0] + "たい", stem + row[0] + "ます",
                      stem + row[2] + "ば", stem + row[2] + "る", stem + row[3] + "う"}
        elif tag.startswith("adj-i"):
            stem = text[:-1]
            forms |= {stem + end for end in ("", "く", "くて", "かった", "ければ", "さ", "くない", "そう")}
    return forms


class Lexicon:
    """JMdict beside what the dictionary already holds."""

    # Spellings that must not become headwords, from the review file.
    unwanted = frozenset()

    def __init__(self, entries, held):
        self.entries = entries
        self.held = {(r["l"], hira(r["r"])) for r in held}
        self.lemmas = {r["l"] for r in held}
        self.by_text = collections.defaultdict(list)
        self.kana_words = collections.defaultdict(set)
        self.bent = set()
        for e in entries:
            for k in e.kanji:
                self.by_text[k[0]].append(e)
            for r in e.kana:
                self.by_text[r[0]].append(e)
            common = priorities(e) & PRIORITY
            known = any(k[0] in self.lemmas for k in e.kanji)
            if common or known:
                for r in e.kana:
                    self.kana_words[hira(r[0])].add(e.seq)
                for text in [k[0] for k in e.kanji if not k[2] & RARE_FORM] + [r[0] for r in e.kana]:
                    self.bent |= bent_forms(text, e.senses[0][0])

    def kana_is_safe(self, kana):
        if re.fullmatch("[ァ-ヶー・]+", kana):
            return len(kana) > 1
        return len(kana) > 2 and len(self.kana_words[hira(kana)]) <= 1 and hira(kana) not in self.bent

    def shadows(self, spelling):
        """当る beside 当てる: the reader strips 〜てた to る, so 当てた would
        become the shorter verb."""
        return spelling.endswith("る") and any(
            tag.startswith("v1") for e in self.by_text.get(spelling[:-1] + "てる", ()) for tag in e.senses[0][0])

    def headwords(self, entry, common_only):
        """(headword, reading) for each spelling of the entry worth a row."""
        result = []
        readings = [r for r in entry.kana if not r[2] & RARE_READING]
        kanji = [k for k in entry.kanji if not k[2] & RARE_FORM and KANJI.search(k[0])]
        chosen = [k for k in kanji if k[1] & PRIORITY] or kanji[:1] if common_only else kanji
        for k in chosen:
            for r in readings_of(entry, k[0])[:1]:
                if k[0] not in self.bent:
                    result.append((k[0], r[0]))
        if (not entry.kanji or usually_kana(entry)) and readings:
            text = readings[0][0]
            if self.kana_is_safe(text):
                result.append((text, text))
        return [
            (l, r) for l, r in dict.fromkeys(result)
            if (l, hira(r)) not in self.held and l not in self.unwanted and not self.shadows(l) and not re.search("[0-9０-９A-Za-zＡ-Ｚａ-ｚ〇]", l)
        ]

    def matching(self, headword, reading):
        """Entries for a row, the likeliest first."""
        found = []
        for e in dict.fromkeys(e.seq for e in self.by_text[headword]):
            entry = self.by_seq[e]
            readings = [r for r in entry.kana if hira(r[0]) == hira(reading)]
            if not readings:
                continue
            spelled = [k for k in entry.kanji if k[0] == headword]
            marks = readings[0][2] | (spelled[0][2] if spelled else set())
            tags = readings[0][1] | (spelled[0][1] if spelled else set())
            kana_word = bool(spelled) or not entry.kanji or usually_kana(entry)
            found.append(((not kana_word, bool(marks & (RARE_FORM | RARE_READING)), not tags & PRIORITY,
                           rank(tags), entry.seq), entry))
        found.sort(key=lambda x: x[0])
        return [e for key, e in found if key[:3] == found[0][0][:3]]

    def stands_for(self, spelling, entry, held_readings):
        """Whether a reader meeting this spelling means this entry. 強気 is つよき
        long before it is ごうぎ, and 数 is not しばしば: without the usual word
        beside it, the unusual one would answer for both."""
        if not KANJI.search(spelling):
            return True
        form = next(k for k in entry.kanji if k[0] == spelling)
        if len(spelling) == 1 and not form[1] & PRIORITY:
            return False
        def order(e):
            tags = next((k[1] for k in e.kanji if k[0] == spelling), set())
            return (not tags & PRIORITY, not priorities(e) & PRIORITY, rank(tags), e.seq)
        first = min((e for e in self.by_text[spelling]), key=order)
        return first.seq == entry.seq or any(hira(r[0]) in held_readings.get(spelling, ()) for r in first.kana)

    @property
    def by_seq(self):
        if not hasattr(self, "_by_seq"):
            self._by_seq = {e.seq: e for e in self.entries}
        return self._by_seq

    def english(self, headword, reading):
        """Up to three glosses. A loanword that is several words (マスト is a
        mast and a must) gives one of each rather than three of the first."""
        entries = self.matching(headword, reading)
        if not entries:
            return None
        if len(entries) > 1 and not KANJI.search(headword):
            glosses = [e.senses[0][2][0] for e in entries[:3]]
        else:
            glosses = []
            for tags, misc, sense in entries[0].senses:
                if misc & {"vulg", "X", "derog"} and glosses:
                    continue
                glosses += [g for g in sense if g not in glosses]
                if len(glosses) >= 3:
                    break
        # Some of JMdict's glosses are whole sentences; a card has one line.
        kept = glosses[:1]
        for gloss in dict.fromkeys(glosses[1:3]):
            if gloss not in kept and len(", ".join(kept + [gloss])) <= 90:
                kept.append(gloss)
        return ", ".join(kept)


# --- Korean glosses from Wiktionary ---------------------------------------

STOP = set(
    "a an the of to be in on or and for with by at from as is it that one ones something someone etc e g i who "
    "which not being used use having have make made do state act person people thing kind type into up out off over "
    "esp especially way certain any particular very also more less than when".split())
SKIP_TAGS = {"North-Korea", "obsolete", "archaic", "dated", "historical", "alt-of", "form-of", "rare", "dialectal",
             "uncommon", "no-gloss", "misspelling"}


def stem(word):
    for end in ("ing", "edly", "ed", "ies", "es", "s", "ly", "ment", "ness", "ion", "al"):
        if word.endswith(end) and len(word) - len(end) >= 4:
            word = word[:-len(end)]
            break
    return word.rstrip("e")


def content(text):
    return {stem(w) for w in re.findall("[a-z]+", re.sub("[“”]", "", text.lower())) if w not in STOP and len(w) > 2}


def load_variants(path):
    table = collections.defaultdict(set)
    code = lambda s: chr(int(re.match(r"U\+(\w+)", s)[1], 16))
    for line in open(path, encoding="utf8"):
        cells = line.rstrip("\n").split("\t")
        if len(cells) == 3 and cells[1] in ("kJapaneseOldVariant", "kTraditionalVariant", "kZVariant"):
            table[code(cells[0])] |= {code(x) for x in cells[2].split()}
    return table


def traditional(word, table):
    options = [[c, *sorted(table[c] - {c})][:4] for c in word]
    size = 1
    for option in options:
        size *= len(option)
    return ["".join(t) for t in itertools.product(*options)] if size <= 300 else []


def load_korean(path):
    words, by_hanja = collections.defaultdict(list), collections.defaultdict(list)
    for line in open(path, encoding="utf8"):
        x = json.loads(line)
        if x.get("pos") in ("character", "syllable", "romanization", "name") or not re.fullmatch("[가-힣 ]+", x["word"]):
            continue
        glosses = [g for s in x["senses"] if not set(s.get("tags", [])) & SKIP_TAGS for g in s.get("glosses", [])[-1:]]
        if not glosses:
            continue
        tokens = set().union(*map(content, glosses))
        words[x["word"]].append(tokens)
        for form in x.get("forms", []):
            if "hanja" in form.get("tags", []):
                by_hanja[form["form"].replace("하다", "")].append((x["word"], x["pos"], tokens))
    return words, by_hanja


def wiktionary_rows(lexicon, args, review):
    table = load_variants(args.unihan)
    words, by_hanja = load_korean(args.enwikt)
    japanese = collections.defaultdict(list)
    for line in open(args.kowikt, encoding="utf8"):
        x = json.loads(line)
        japanese[x["word"]] += [g for s in x["senses"] for g in (s.get("glosses") or [])[:1]]

    rows = []
    for e in lexicon.entries:
        tags = priorities(e)
        forms = [k[0] for k in e.kanji] + [r[0] for r in e.kana]
        if not tags & PRIORITY or any(f in lexicon.lemmas for f in forms):
            continue
        # The spelling the review was made against.
        plain = [k[0] for k in e.kanji if not re.search("[0-9０-９]", k[0])]
        name = plain[0] if plain and not usually_kana(e) else e.kana[0][0]
        if name in review["drop"]:
            continue
        first = set().union(*map(content, e.senses[0][2]))
        pivot = []
        for k in e.kanji[:3]:
            for t in traditional(k[0], table):
                for word, pos, tokens in by_hanja.get(t, []):
                    if tokens & first:
                        bare = pos in ("verb", "adj") and not k[0].endswith("る")
                        pivot.append((len(tokens & first), re.sub("하다$", "", word) if bare else word))
        direct = []
        for form in forms[:4]:
            for gloss in japanese.get(form, []):
                for term in re.split(r"[,.;·/]| 또는 ", re.sub(r"\([^)]*\)", "", gloss).strip(" .。")):
                    term = term.strip()
                    if re.fullmatch("[가-힣 ]{1,12}", term) and any(t & first for t in words.get(term, [])):
                        direct.append(term)
        # North Korean spellings (련패) sit beside the southern ones.
        pivot = [w for _, w in sorted(set(pivot), reverse=True)[:2]
                 if not (re.match("[라-맇]|녀|뇨|뉴|니", w) and len(w) > 1)][:1]
        glosses = list(dict.fromkeys(pivot + list(dict.fromkeys(direct))[:3]))[:2]
        if not glosses and name not in review["fix"]:
            continue
        kind = word_part(e)
        if e.senses[0][0][0] == "adj-na" and pivot and not pivot[0].endswith(("적", "함")):
            glosses[0] += "함"
        gloss = review["fix"].get(name) or ", ".join(dict.fromkeys(glosses))
        if e.senses[0][1] & UNWANTED:
            continue
        for headword, reading in lexicon.headwords(e, common_only=True):
            rows.append((rank(tags), e.seq, {"l": headword, "r": reading, "k": gloss, "p": kind}))
    rows.sort(key=lambda x: x[:2])
    return [r for _, _, r in rows]


def variant_rows(lexicon, held, reviewed):
    """The other spellings of a word the dictionary has, with its gloss.

    The word lent from has to be this JMdict entry and no other: 基 and 本 are
    both もと, and a gloss passed by sound alone would cross between them. Where
    the spelling picks a sense the lent gloss does not name (録る is to record,
    not to photograph), `reviewed` has its own gloss, or "" to leave it out."""
    by_lemma = collections.defaultdict(list)
    for row in held:
        by_lemma[row["l"]].append(row)
    held_readings = {lemma: {hira(r["r"]) for r in rows} for lemma, rows in by_lemma.items()}
    rows = []
    for e in lexicon.entries:
        if e.senses[0][1] & UNWANTED:
            continue
        lenders = []
        for text in [k[0] for k in e.kanji] + [r[0] for r in e.kana]:
            for row in by_lemma.get(text, []):
                if not any(hira(r[0]) == hira(row["r"]) for r in e.kana):
                    continue
                likely = lexicon.matching(row["l"], row["r"])
                if not likely or likely[0].seq != e.seq:
                    continue
                if not KANJI.search(text) and (len(likely) > 1 or not lexicon.kana_is_safe(text)):
                    continue
                lenders.append(row)
        if not lenders:
            continue
        lender = lenders[0]
        for headword, reading in lexicon.headwords(e, common_only=False):
            if hira(reading) != hira(lender["r"]) or not lexicon.stands_for(headword, e, held_readings):
                continue
            gloss = reviewed.get(headword, lender["k"])
            if not gloss:
                continue
            same_kanji = set(KANJI.findall(headword)) == set(KANJI.findall(lender["l"]))
            row = {"l": headword, "r": reading, "k": gloss, "p": lender.get("p") or word_part(e)}
            if same_kanji and lender.get("j"):
                row["j"] = lender["j"]
            rows.append((e.seq, row))
    return [r for _, r in sorted(rows, key=lambda x: x[0])]


# --------------------------------------------------------------------------

def write_rows(path, rows):
    path.write_text("[\n" + ",\n".join(json.dumps(r, ensure_ascii=False) for r in rows) + "\n]\n")
    print(f"{len(rows)} rows -> {path.relative_to(ROOT)}")


def main():
    options = argparse.ArgumentParser()
    for name in ("jmdict", "unihan", "enwikt", "kowikt"):
        options.add_argument(f"--{name}", required=True)
    args = options.parse_args()

    entries = load_jmdict(args.jmdict)
    review = json.loads((DATA / "wiktionary-review.json").read_text())
    Lexicon.unwanted = frozenset(review["never"])
    levels = {}
    for line in (DATA / "jlpt-levels.tsv").read_text().splitlines():
        if line and not line.startswith("#"):
            word, reading, level = line.split("\t")
            levels.setdefault((word, hira(reading)), level)

    # What was there before these files: the shipped rows, less the ones that
    # came out of here last time.
    own = set()
    for path in (LYRICS, WIKTIONARY, VARIANTS):
        if path.exists():
            own |= {(r["l"], r["r"]) for r in json.loads(path.read_text())}
    seed = json.loads((RESOURCES / "seed-dictionary.json").read_text())
    base = [r for r in seed if (r["l"], r["r"]) not in own]
    lyrics = json.loads(LYRICS.read_text())
    held = base + lyrics

    def finish(rows, lexicon):
        """Drops repeats; `j` is always written, null when the lists have no
        level for this very reading, so the build does not guess one."""
        kept = []
        for row in rows:
            key = (row["l"], hira(row["r"]))
            if key in lexicon.held:
                continue
            lexicon.held.add(key)
            kept.append({**row, "j": row.get("j") or levels.get(key)})
        return kept

    found = finish(wiktionary_rows(Lexicon(entries, held), args, review), Lexicon(entries, held))
    write_rows(WIKTIONARY, found)
    held += found
    lexicon = Lexicon(entries, held)
    variants = finish(variant_rows(lexicon, held, review["variants"]), lexicon)
    write_rows(VARIANTS, variants)

    english, seen = [], {(r["l"], hira(r["r"])) for r in base}
    before = Lexicon(entries, base)

    def add(order, headword, reading, kind):
        key = (headword, hira(reading))
        gloss = before.english(headword, reading)
        if gloss and key not in seen:
            seen.add(key)
            english.append((order, headword, reading, kind, levels.get(key) or "", gloss))

    for index, row in enumerate(lyrics + found + variants):
        add((0, index), row["l"], row["r"], row["p"])
    for e in entries:
        tags = priorities(e)
        if not tags & PRIORITY or e.senses[0][1] & UNWANTED or set(e.senses[0][0]) <= AFFIXES:
            continue
        for headword, reading in before.headwords(e, common_only=True):
            # ながら, ように, でしょう: how a sentence is put together, which the
            # grammar patterns explain. Greetings (int) are words.
            grammar = any(t in AFFIXES | {"exp", "conj"} or t.startswith("aux") for t in e.senses[0][0])
            if grammar and "int" not in e.senses[0][0] and not re.search("[\u3400-\u9fffァ-ヶ]", headword):
                continue
            add((1, rank(tags), e.seq), headword, reading, word_part(e))
    english.sort(key=lambda x: x[0])
    COMMON.write_text(
        "# Common words from JMdict (EDRDG, CC BY-SA 4.0). Generated by Scripts/extract-words.py.\n"
        "# Columns: headword, reading, part of speech, JLPT level, English.\n"
        + "".join("\t".join(x[1:]) + "\n" for x in english))
    print(f"{len(english)} rows -> {COMMON.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
