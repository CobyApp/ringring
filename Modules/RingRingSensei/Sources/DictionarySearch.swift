import Foundation
import RingRingCore

/// Looking a word up by hand, rather than from a lyric. Works with no network.
public extension DictionarySensei {
    /// Rows matching what was typed: Japanese, kana, romaji or a meaning.
    ///
    /// Exact words come first, then words that start with it, then the rest;
    /// within each, the easier level first. Walks the whole dictionary, so
    /// call it off the main thread.
    func search(_ query: String, limit: Int = 30) -> [StudyWord] {
        let typed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !typed.isEmpty else { return [] }
        let isLatin = typed.allSatisfy(\.isASCII)
        let kana = Self.hiragana(isLatin ? typed.romajiToHiragana() : typed)
        // 「n」 half-typed leaves letters behind; those match no reading.
        let searchesReading = !kana.isEmpty && !kana.contains(where: \.isASCII)

        var hits: [(rank: Int, level: Int, length: Int, offset: Int)] = []
        let rows = allEntries
        for (offset, entry) in rows.enumerated() {
            guard let rank = Self.rank(entry, typed: typed, kana: searchesReading ? kana : nil) else { continue }
            hits.append((rank, entry.jlpt?.order ?? 99, entry.l.count, offset))
        }
        hits.sort { ($0.rank, $0.level, $0.length, $0.offset) < ($1.rank, $1.level, $1.length, $1.offset) }
        return Self.distinct(hits.lazy.map { rows[$0.offset] }, limit: limit)
    }

    /// Words written with `character`, the common ones first.
    func words(containing character: Character, limit: Int = 12) -> [StudyWord] {
        let matches = allEntries
            .filter { $0.l.contains(character) && $0.jlpt != nil }
            .sorted { ($0.jlpt?.order ?? 99, $0.l.count) < ($1.jlpt?.order ?? 99, $1.l.count) }
        return Self.distinct(matches, limit: limit)
    }

    /// The first `limit` rows, each spelling and reading once.
    ///
    /// A plain loop: as a lazy `filter` the 「seen」 set was filled while the
    /// end was being found, and the second pass then rejected everything.
    private static func distinct(_ rows: some Sequence<Entry>, limit: Int) -> [StudyWord] {
        var seen = Set<String>()
        var words: [StudyWord] = []
        for row in rows where seen.insert("\(row.l)|\(row.r)").inserted {
            words.append(word(row))
            if words.count == limit { break }
        }
        return words
    }

    private static func rank(_ entry: Entry, typed: String, kana: String?) -> Int? {
        if entry.l == typed { return 0 }
        let reading = kana == nil ? "" : hiragana(entry.r)
        if let kana, reading == kana { return 0 }
        let meaning = entry.k.lowercased()
        let hasMeaning = meaning.contains(typed)
        if hasMeaning, senses(of: meaning).contains(typed) { return 1 }
        if entry.l.hasPrefix(typed) { return 2 }
        if let kana, reading.hasPrefix(kana) { return 2 }
        if hasMeaning || entry.l.contains(typed) { return 3 }
        return nil
    }

    /// 「사랑, 애정」 is two meanings; typing either is an exact match.
    private static func senses(of meaning: String) -> [String] {
        meaning
            .split { ",;/·()".contains($0) }
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static func hiragana(_ text: String) -> String {
        text.applyingTransform(.hiraganaToKatakana, reverse: true) ?? text
    }

    private static func word(_ entry: Entry) -> StudyWord {
        StudyWord(
            surface: entry.l,
            dictionaryForm: entry.l,
            reading: entry.r,
            meaningKo: entry.k,
            partOfSpeech: entry.partOfSpeech ?? .other,
            jlpt: entry.jlpt ?? .beyond
        )
    }
}
