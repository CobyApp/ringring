import Foundation
import RingRingCore
import SwiftData
import Testing
@testable import RingRingSensei

@Suite("사전 검색")
struct DictionarySearchTests {
    private let dictionary = DictionarySensei(entries: [
        .init(l: "愛", r: "あい", k: "사랑, 애정", p: "명사", j: "N3"),
        .init(l: "恋", r: "こい", k: "사랑 (연애 감정)", p: "명사", j: "N3"),
        .init(l: "愛する", r: "あいする", k: "사랑하다", p: "동사", j: "N3"),
        .init(l: "夢", r: "ゆめ", k: "꿈", p: "명사", j: "N4"),
        .init(l: "夢中", r: "むちゅう", k: "열중함", p: "な형용사", j: "N3"),
        .init(l: "悪夢", r: "あくむ", k: "악몽", p: "명사", j: "N1"),
        .init(l: "夢", r: "ゆめ", k: "꿈 (중복)", p: "명사", j: nil),
        .init(l: "ギター", r: "ギター", k: "기타", p: "명사", j: "N4"),
    ])

    @Test("표기, 가나, 로마자, 뜻 어느 쪽으로도 찾는다", arguments: ["夢", "ゆめ", "ユメ", "yume", "꿈"])
    func everyWayIn(query: String) {
        #expect(dictionary.search(query).first?.dictionaryForm == "夢")
    }

    @Test("뜻이 정확히 같은 단어가 먼저 나온다")
    func exactSenseFirst() {
        #expect(dictionary.search("사랑").map(\.dictionaryForm).prefix(1) == ["愛"])
        #expect(Set(dictionary.search("사랑").map(\.dictionaryForm)) == ["愛", "恋", "愛する"])
    }

    @Test("같은 단어는 한 번만, 개수 제한 안에서 나온다")
    func distinctAndLimited() {
        #expect(dictionary.search("夢").map(\.dictionaryForm) == ["夢", "夢中", "悪夢"])
        #expect(dictionary.search("夢", limit: 2).count == 2)
    }

    @Test("가타카나 단어도 히라가나로 찾고, 빈 검색은 비어 있다")
    func kanaAndBlank() {
        #expect(dictionary.search("ぎた").first?.dictionaryForm == "ギター")
        #expect(dictionary.search("  ").isEmpty)
        #expect(dictionary.search("zzzz").isEmpty)
    }

    @Test("한자가 들어간 단어를 쉬운 순으로")
    func containingKanji() {
        #expect(dictionary.words(containing: "夢").map(\.dictionaryForm) == ["夢", "夢中", "悪夢"])
    }

    @Test("번들 사전에서도 찾는다")
    func bundled() {
        let dictionary = DictionarySensei()
        #expect(dictionary.search("ゆめ").contains { $0.dictionaryForm == "夢" })
        #expect(!dictionary.words(containing: "何").isEmpty)
    }
}

@Suite("그룹 검색과 색")
struct GroupSearchTests {
    @Test("모든 그룹을 이름과 한국어 발음으로 찾는다")
    func findsEveryGroup() {
        for group in IdolGroup.all {
            #expect(IdolGroup.search(group.name).contains(group), "\(group.name)")
            let spaceless = group.readingKo.filter { !$0.isWhitespace }
            #expect(IdolGroup.search(spaceless).contains(group), "\(group.readingKo)")
        }
    }

    @Test("대소문자를 가리지 않고, 빈 검색은 비어 있다")
    func looseMatching() {
        #expect(IdolGroup.search("candy").first?.name == "CANDY TUNE")
        #expect(IdolGroup.search(" ").isEmpty)
    }

    @Test("모든 그룹색 위에서 흰 글씨가 읽힌다")
    func contrast() {
        for group in IdolGroup.all {
            let ratio = MemberTone.contrastWithWhite(hue: group.hue, brightness: MemberTone.brightness(hue: group.hue))
            #expect(ratio >= MemberTone.minimumContrast, "\(group.name) \(ratio)")
        }
    }
}

@MainActor
@Suite("사전에서 단어 담기")
struct DictionarySaveTests {
    @Test("가사 없이 한 번만 저장되고 복습에 올라온다")
    func saveWithoutSong() throws {
        let store = JustStore(context: ModelContext(try JustSchema.container(inMemory: true)))
        let word = StudyWord(surface: "夢", dictionaryForm: "夢", reading: "ゆめ", meaningKo: "꿈", jlpt: .n4)
        store.save(word)
        let entry = store.save(word)
        #expect(entry.occurrences.isEmpty)
        #expect(store.dueCount() == 1)
        #expect(store.exportRows().map(\.lemma) == ["夢"])
    }
}

@Suite("가나로 쓴 개수")
struct KanaCounterTests {
    @Test("ひとつ는 人이 아니라 一つ로 읽는다", arguments: ["何ひとつ不自由などかけさせまいと", "ひとつだけ"])
    func oneIsNotAPerson(line: String) {
        let words = DictionarySensei().analyze(line: line, lineIndex: 0).words.map(\.dictionaryForm)
        #expect(words.contains("一つ"), "\(words)")
        #expect(!words.contains("人"), "\(words)")
    }

    @Test("사람을 뜻하는 ひと는 그대로 둔다")
    func personStays() {
        let surfaces = JapaneseTokenizer().tokenize("あのひとが好き").map(\.surface)
        #expect(surfaces.contains { $0.hasSuffix("ひと") }, "\(surfaces)")
    }
}

@Suite("번들 데이터")
struct BundledDataTests {
    /// Each file is read with `try?`, so a broken one would only show as an
    /// empty dictionary on someone's phone.
    @Test("사전과 한자 데이터가 모두 읽힌다")
    func everythingDecodes() {
        #expect(DictionarySensei().count > 15_000)
        #expect(KanjiKorean.shared.count > 3_000)
        #expect(KanjiReadings.shared.count > 3_000)
    }

    @Test("한자의 음독과 훈독이 나온다")
    func readings() throws {
        let dream = try #require(KanjiReadings.shared.reading(for: "夢"))
        #expect(dream.on.contains("ム"))
        #expect(dream.kun.contains("ゆめ"))
        #expect(dream.strokes == 13)
    }

    @Test("노래에 자주 나오는 다른 표기도 찾는다", arguments: ["逢う", "想い", "瞳", "煌めく"])
    func lyricSpellings(word: String) {
        #expect(DictionarySensei().entry(forSpelling: word) != nil)
    }
}
