import CoreTransferable
import RingRingCore
import RingRingDesign
import RingRingSensei
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct LibraryScreen: View {
    @Environment(\.modelContext) private var context

    @Query(sort: \VocabEntry.createdAt, order: .reverse) private var words: [VocabEntry]

    @State private var levelFilter: JLPTLevel?
    @State private var showsGrammar = false
    @State private var search = ""
    @State private var order: WordOrder = .added

    @Environment(AppModel.self) private var app

    @State private var stats: StudyStats = .empty
    /// What the bundled dictionary has for the search, and which of it is kept.
    @State private var lookups: [StudyWord] = []
    @State private var savedLookups: Set<String> = []

    private var store: JustStore { JustStore(context: context) }
    private var query: String { search.trimmingCharacters(in: .whitespaces) }

    private var filteredWords: [VocabEntry] {
        let matches = words.filter { entry in
            if let levelFilter, entry.jlpt != levelFilter { return false }
            guard !query.isEmpty else { return true }
            return entry.lemma.localizedStandardContains(query)
                || entry.reading.localizedStandardContains(query)
                || entry.meaningKo.localizedStandardContains(query)
        }
        return order.sort(matches)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                JustBrandBackground()
                wordList
            }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            // The title and the sort control are drawn in the content; a bar
            // for nothing was a blank strip. Pushed screens keep their own.
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: VocabEntry.self) { VocabDetailView(entry: $0) }
            .navigationDestination(isPresented: $showsGrammar) { GrammarScreen() }
            // Recomputed on appear rather than observed: the counts change
            // only when the user grades or saves something, both of which
            // leave and return to this screen. On the root content, not on the
            // NavigationStack — the stack's own onAppear does not fire again
            // when a pushed review screen is popped, which left the counts
            // from before the review on screen.
            .onAppear(perform: refresh)
        }
        // A list screen, so bright. The player it opens stays dark.
        .environment(\.colorScheme, .light)
        .task(id: query) { await lookUp(query) }
        .task(id: words.count) {
            refresh()
            // Adding and grading publish on their own; deleting a word here
            // does not, and the widget would go on counting it.
            store.publishActivity(stats: stats)
        }
    }

    private func refresh() {
        stats = store.stats()
    }

    /// Searches the bundled dictionary, off the main thread and once typing
    /// has paused.
    private func lookUp(_ query: String) async {
        guard !query.isEmpty else { lookups = []; return }
        try? await Task.sleep(for: .milliseconds(200))
        guard !Task.isCancelled else { return }
        let dictionary = self.dictionary
        let found = await Task.detached { dictionary.search(query) }.value
        guard !Task.isCancelled else { return }
        lookups = found
        savedLookups = Set(found.filter {
            store.vocab(lemma: $0.dictionaryForm, reading: $0.reading) != nil
        }.map(\.id))
    }

    private let dictionary = DictionarySensei()

    private var emptyState: some View {
        JustEmptyState(
            icon: "character.book.closed",
            title: "아직 저장한 단어가 없습니다",
            message: "가사 줄을 누르거나 위에서 사전을 검색해 단어를 담아 보세요.",
            actionTitle: "노래에서 단어 담기",
            action: { app.tab = .groups }
        )
        .frame(maxWidth: .infinity)
    }

    private var wordList: some View {
        let shown = filteredWords
        return List {
            VStack(alignment: .leading, spacing: JustTheme.Space.tight) {
                JustScreenHeader("단어장") { if !words.isEmpty { moreMenu } }
                JustSearchField("내 단어와 사전 검색", text: $search)
                if query.isEmpty, !words.isEmpty { summary }
            }
            .plainRow(insets: EdgeInsets(top: 8, leading: 16, bottom: 4, trailing: 16))

            if !words.isEmpty, query.isEmpty {
                levelFilterBar.plainRow(insets: EdgeInsets())
            }

            if words.isEmpty, query.isEmpty {
                emptyState.plainRow()
            } else if query.isEmpty {
                savedRows(shown)
                // A filter that matches nothing left the list blank under the
                // chips, which reads as the words having gone.
                if shown.isEmpty { noMatches.plainRow() }
            } else {
                if !shown.isEmpty {
                    Section { savedRows(shown) } header: { Text("내 단어").justSectionHeader() }
                }
                if !lookups.isEmpty {
                    Section {
                        ForEach(lookups) { word in
                            DictionaryRow(word: word, isSaved: savedLookups.contains(word.id)) {
                                savedLookups = store.toggle(word, in: savedLookups)
                            }
                            .listRowBackground(Color.clear)
                            .wordRowSeparator()
                        }
                    } header: { Text("사전").justSectionHeader() }
                }
                if shown.isEmpty, lookups.isEmpty { noMatches.plainRow() }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .readableColumn()
    }

    private func savedRows(_ entries: [VocabEntry]) -> some View {
        ForEach(entries) { entry in
            NavigationLink(value: entry) { VocabRow(entry: entry) }
                .listRowBackground(Color.clear)
                .wordRowSeparator()
        }
        .onDelete { offsets in
            // The entries first: deleting one changes the list the next
            // offset would have been read from.
            let doomed = offsets.map { entries[$0] }
            for entry in doomed { store.remove(entry) }
        }
    }

    private var summary: some View {
        HStack(spacing: JustTheme.Space.regular) {
            Text("모은 단어 \(words.count)개")
            if stats.streak > 0 { Text("\(stats.streak)일 연속 공부") }
        }
        .font(JustTheme.Font.caption)
        .foregroundStyle(JustTheme.Ink.secondary)
    }

    /// Order, grammar and export: each used once in a while, so one button
    /// between them.
    private var moreMenu: some View {
        Menu {
            Picker("정렬", selection: $order) {
                ForEach(WordOrder.allCases) { Text($0.title).tag($0) }
            }
            Divider()
            Button { showsGrammar = true } label: {
                Label("모은 문법", systemImage: "text.book.closed")
            }
            ShareLink(
                item: VocabularyCSV(container: context.container),
                preview: SharePreview("단어장 CSV", image: Image(systemName: "tablecells"))
            ) {
                Label("CSV로 내보내기", systemImage: "square.and.arrow.up")
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(JustTheme.Ink.primary)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .accessibilityLabel("정렬과 내보내기")
    }

    private var noMatches: some View {
        VStack(spacing: JustTheme.Space.tight) {
            Text(noMatchesTitle)
                .font(JustTheme.Font.body.weight(.bold))
                .foregroundStyle(JustTheme.Ink.secondary)
            Button("모든 단어 보기") {
                levelFilter = nil
                search = ""
            }
            .buttonStyle(.justSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, JustTheme.Space.loose)
    }

    private var noMatchesTitle: String {
        if !search.isEmpty { return String(localized: "「\(search)」에 맞는 단어가 없어요") }
        if let levelFilter { return String(localized: "\(levelFilter.label) 단어는 아직 없어요") }
        return String(localized: "단어가 없어요")
    }

    /// The levels there are words for, each with how many.
    private var levelFilterBar: some View {
        let counts = Dictionary(grouping: words, by: \.jlpt).mapValues(\.count)
        return ScrollView(.horizontal) {
            HStack(spacing: JustTheme.Space.tight) {
                JustFilterChip(Text("전체"), isSelected: levelFilter == nil) { levelFilter = nil }
                ForEach(JLPTLevel.allCases.filter { counts[$0] != nil || $0 == levelFilter }, id: \.self) { level in
                    JustFilterChip(
                        Text(verbatim: "\(level.label)  \(counts[level] ?? 0)"),
                        isSelected: levelFilter == level
                    ) {
                        levelFilter = levelFilter == level ? nil : level
                    }
                }
            }
            .padding(.horizontal, JustTheme.Space.regular)
        }
        .scrollIndicators(.hidden)
    }
}

private extension View {
    /// A hairline from the row's own edge. Left to itself it starts at the
    /// text, and furigana wider than its kanji pushes that outwards.
    func wordRowSeparator() -> some View {
        listRowSeparatorTint(JustTheme.Ink.hairline)
            .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
    }

    /// A list row that is part of the page rather than an item in it.
    func plainRow(insets: EdgeInsets = EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16)) -> some View {
        listRowInsets(insets)
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
}

struct VocabRow: View {
    let entry: VocabEntry

    var body: some View {
        HStack(spacing: JustTheme.Space.snug) {
            VStack(alignment: .leading, spacing: 3) {
                RubyText(
                    segments: Furigana.segments(surface: entry.lemma, reading: entry.reading),
                    font: JustTheme.Font.japanese,
                    color: JustTheme.Ink.primary
                )
                Text(entry.meaningKo)
                    .font(JustTheme.Font.caption)
                    .foregroundStyle(JustTheme.Ink.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: JustTheme.Space.tight)

            VStack(alignment: .trailing, spacing: 4) {
                JustChip(entry.jlpt.label, tint: entry.jlpt.tint)
                // The whole point of keying vocabulary globally: a word that
                // recurs across songs is a word worth knowing.
                if entry.occurrences.count > 1 {
                    Text("\(entry.occurrences.count)곳")
                        .font(JustTheme.Font.caption)
                        .foregroundStyle(JustTheme.Ink.secondary)
                }
            }

        }
        .padding(.vertical, JustTheme.Space.hairline)
    }
}

struct VocabDetailView: View {
    let entry: VocabEntry
    @Environment(AppModel.self) private var app

    var body: some View {
        ZStack {
            JustBrandBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: JustTheme.Space.loose) {
                    VStack(alignment: .leading, spacing: JustTheme.Space.tight) {
                        RubyText(
                            segments: Furigana.segments(
                                surface: entry.lemma,
                                reading: entry.reading
                            ),
                            font: .just(34, weight: .semibold, relativeTo: .largeTitle),
                            rubyFont: .just(13, weight: .medium, relativeTo: .caption2),
                            color: JustTheme.Ink.primary
                        )
                        Text(entry.meaningKo)
                            .justFont(18, relativeTo: .body)
                            .foregroundStyle(JustTheme.Ink.primary)
                        HStack(spacing: 6) {
                            JustChip(entry.jlpt.label, tint: entry.jlpt.tint)
                            JustChip(entry.partOfSpeech.displayName)
                            Spacer()
                            SpeakButton(word: entry.lemma, reading: entry.reading)
                        }
                        KanjiGlossStrip(word: entry.lemma)
                        if !entry.note.isEmpty {
                            Text(entry.note)
                                .font(JustTheme.Font.body)
                                .foregroundStyle(JustTheme.Ink.secondary)
                        }
                    }

                    if let review = entry.review {
                        VStack(alignment: .leading, spacing: JustTheme.Space.tight) {
                            Text("복습").justSectionHeader()
                            // A card past its date is due now, not 「34분 전」 — the past tense
                            // read as a review that had already happened.
                            LabeledContent(
                                "다음 복습",
                                value: review.due <= .now ? String(localized: "지금") : review.due.formatted(.relative(presentation: .named))
                            )
                            LabeledContent("복습 횟수", value: String(localized: "\(review.reps)회"))
                            if review.lapses > 0 {
                                LabeledContent("잊은 횟수", value: String(localized: "\(review.lapses)회"))
                            }
                        }
                        .font(JustTheme.Font.body)
                        .foregroundStyle(JustTheme.Ink.secondary)
                        .justCard()
                    }

                    // A word kept from the dictionary has no lyric behind it.
                    if !entry.occurrences.isEmpty {
                        VStack(alignment: .leading, spacing: JustTheme.Space.snug) {
                            Text("나온 곳").justSectionHeader()
                            ForEach(entry.occurrences.sorted(by: { $0.capturedAt > $1.capturedAt })) { occurrence in
                                OccurrenceCard(occurrence: occurrence) {
                                    if let song = occurrence.song { app.open(song.track) }
                                }
                            }
                        }
                    }
                }
                .padding(JustTheme.Space.regular)
                .readableColumn()
            }
        }
        .navigationTitle(entry.lemma)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct OccurrenceCard: View {
    let occurrence: VocabOccurrence
    let play: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(occurrence.lineText)
                .font(JustTheme.Font.japanese)
                .foregroundStyle(JustTheme.Ink.primary)
            if let translation = occurrence.lineTranslation {
                Text(translation)
                    .font(JustTheme.Font.body)
                    .foregroundStyle(JustTheme.Ink.secondary)
            }
            if let song = occurrence.song {
                Button(action: play) {
                    HStack(spacing: JustTheme.Space.tight) {
                        Image(systemName: "play.circle.fill")
                            .font(.system(size: 20))
                            .foregroundStyle(.tint)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(song.title).fontWeight(.semibold).foregroundStyle(JustTheme.Ink.primary)
                            Text(song.artist).foregroundStyle(JustTheme.Ink.secondary)
                        }
                        .font(JustTheme.Font.caption)
                        .multilineTextAlignment(.leading)
                    }
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                }
                .accessibilityHint("곡에서 다시 듣기")
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .justCard()
    }
}

/// How the word list is ordered.
enum WordOrder: String, CaseIterable, Identifiable {
    case added
    case level
    case due
    case frequency

    var id: String { rawValue }

    var title: String {
        switch self {
        case .added: String(localized: "담은 순")
        case .level: String(localized: "등급 순")
        case .due: String(localized: "복습 임박 순")
        case .frequency: String(localized: "여러 곡에 나온 순")
        }
    }

    func sort(_ entries: [VocabEntry]) -> [VocabEntry] {
        switch self {
        case .added:
            entries.sorted { $0.createdAt > $1.createdAt }
        case .level:
            entries.sorted { $0.jlpt < $1.jlpt }
        case .due:
            entries.sorted {
                ($0.review?.due ?? .distantFuture) < ($1.review?.due ?? .distantFuture)
            }
        case .frequency:
            // The words worth prioritising: recurring across songs means
            // recurring in the language.
            entries.sorted { $0.occurrences.count > $1.occurrences.count }
        }
    }
}

/// Every saved word as a CSV file, built only when the share sheet asks for it.
///
/// Anki and spreadsheets both read this; the header is Korean because the
/// person importing it is. It used to be a computed property that fetched the
/// whole library and wrote the file on every render of the screen — typing one
/// letter into the search field rewrote it. Carrying only the container keeps
/// the value free to create; the work happens once, off the main actor, when
/// the user actually shares.
struct VocabularyCSV: Transferable {
    let container: ModelContainer

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .commaSeparatedText) { csv in
            // A context of its own: this runs off the main actor, where the
            // view's context must not be touched.
            let rows = JustStore.exportRows(in: ModelContext(csv.container))
            guard let url = VocabularyExport.writeFile(rows: rows) else {
                throw CocoaError(.fileWriteUnknown)
            }
            return SentTransferredFile(url)
        }
    }
}
