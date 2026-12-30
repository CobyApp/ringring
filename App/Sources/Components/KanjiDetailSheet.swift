import RingRingCore
import RingRingDesign
import RingRingSensei
import SwiftData
import SwiftUI

/// One kanji: what it means, how it is read, and the words it turns up in.
/// Everything here is bundled, so it works with no network.
struct KanjiDetailSheet: View {
    let gloss: KanjiGloss

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var words: [StudyWord] = []
    @State private var saved: Set<String> = []

    private var reading: KanjiReading? { KanjiReadings.shared.reading(for: gloss.character) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: JustTheme.Space.loose) {
                    HStack(alignment: .center, spacing: JustTheme.Space.loose) {
                        Text(gloss.character)
                            .justFont(84, weight: .medium, relativeTo: .largeTitle)
                            .foregroundStyle(JustTheme.Ink.primary)
                        VStack(alignment: .leading, spacing: JustTheme.Space.hairline) {
                            Text(gloss.label)
                                .font(JustTheme.Font.title)
                                .foregroundStyle(JustTheme.Ink.primary)
                            if let strokes = reading?.strokes {
                                Text("\(strokes)획")
                                    .font(JustTheme.Font.body)
                                    .foregroundStyle(JustTheme.Ink.secondary)
                            }
                        }
                    }
                    if let reading { readings(reading) }
                    if !words.isEmpty {
                        VStack(alignment: .leading, spacing: 0) {
                            Text("이 한자가 들어간 단어").justSectionHeader()
                            ForEach(words) { word in
                                DictionaryRow(word: word, isSaved: saved.contains(word.id)) { toggle(word) }
                                if word.id != words.last?.id { Divider().overlay(JustTheme.Ink.hairline) }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(JustTheme.Space.regular)
                .readableColumn()
            }
            .background(JustBrandBackground())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("닫기") { dismiss() } }
            }
        }
        .preferredColorScheme(.light)
        .presentationDetents([.medium, .large])
        .task {
            guard let character = gloss.character.first else { return }
            let dictionary = DictionarySensei()
            // The whole dictionary is walked; not on the main thread.
            words = await Task.detached { dictionary.words(containing: character) }.value
            let store = JustStore(context: context)
            saved = Set(words.filter { store.vocab(lemma: $0.dictionaryForm, reading: $0.reading) != nil }.map(\.id))
        }
    }

    private func readings(_ reading: KanjiReading) -> some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: JustTheme.Space.regular, verticalSpacing: JustTheme.Space.tight) {
            if !reading.on.isEmpty { line("음독", reading.on) }
            if !reading.kun.isEmpty { line("훈독", reading.kun) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .justCard()
    }

    private func line(_ title: LocalizedStringKey, _ readings: [String]) -> some View {
        GridRow {
            Text(title).font(JustTheme.Font.caption).foregroundStyle(JustTheme.Ink.secondary)
            Text(readings.joined(separator: "、"))
                .font(JustTheme.Font.japanese)
                .foregroundStyle(JustTheme.Ink.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func toggle(_ word: StudyWord) {
        saved = JustStore(context: context).toggle(word, in: saved)
        Haptics.tick()
    }
}

/// A dictionary word that can be kept: used under a kanji and in the word
/// list's search.
struct DictionaryRow: View {
    let word: StudyWord
    let isSaved: Bool
    let toggle: () -> Void

    var body: some View {
        HStack(spacing: JustTheme.Space.tight) {
            VStack(alignment: .leading, spacing: 3) {
                RubyText(
                    segments: Furigana.segments(surface: word.dictionaryForm, reading: word.reading),
                    font: JustTheme.Font.japanese,
                    color: JustTheme.Ink.primary
                )
                Text(word.meaningKo)
                    .font(JustTheme.Font.caption)
                    .foregroundStyle(JustTheme.Ink.secondary)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if word.jlpt != .beyond { JustChip(word.jlpt.label, tint: word.jlpt.tint) }
            SpeakButton(word: word.dictionaryForm, reading: word.reading)
            SaveWordButton(isSaved: isSaved, toggle: toggle)
        }
        .padding(.vertical, JustTheme.Space.hairline)
    }
}

/// + to keep a word, ✓ once it is kept.
struct SaveWordButton: View {
    let isSaved: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            Image(systemName: isSaved ? "checkmark" : "plus")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(isSaved ? JustTheme.Kawaii.onAccent : JustTheme.Ink.primary)
                // + turns into ✓ rather than being swapped for it.
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 34, height: 34)
                .background(isSaved ? AnyShapeStyle(.tint) : AnyShapeStyle(JustTheme.Surface.sunken), in: .circle)
        }
        .buttonStyle(.justIcon)
        .sensoryFeedback(.success, trigger: isSaved) { _, saved in saved }
        .accessibilityLabel(isSaved ? "단어장에서 빼기" : "단어장에 넣기")
    }
}

extension JustStore {
    /// Keeps the word or lets it go, and returns the updated set of kept ids.
    func toggle(_ word: StudyWord, in saved: Set<String>) -> Set<String> {
        var saved = saved
        if saved.remove(word.id) != nil {
            if let entry = vocab(lemma: word.dictionaryForm, reading: word.reading) { remove(entry) }
        } else {
            save(word)
            saved.insert(word.id)
        }
        return saved
    }
}
