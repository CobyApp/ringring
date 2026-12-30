import RingRingCore
import RingRingDesign
import SwiftData
import SwiftUI

/// The home of the app: your group, what you were in the middle of, and
/// everyone else on the shelf below.
struct GroupsScreen: View {
    @Environment(AppModel.self) private var app
    @Query(Self.recentSongs) private var songs: [StudySong]

    @State private var showsSettings = false
    @State private var showsOshiPicker = false
    @State private var search = ""
    /// Nil shows every group; a genre narrows to its sections, so 96 groups
    /// stay findable.
    @State private var genre: IdolGroup.Genre?

    /// Shared through `AppModel` so constructing this screen stays cheap —
    /// see `AppModel.groupArtwork`.
    private var artworkStore: GroupArtworkStore { app.groupArtwork }

    private static var recentSongs: FetchDescriptor<StudySong> {
        var descriptor = FetchDescriptor<StudySong>(
            sortBy: [SortDescriptor(\.lastOpenedAt, order: .reverse)]
        )
        descriptor.fetchLimit = 10
        return descriptor
    }

    /// Three to a row on a phone: the names are what is being scanned for.
    private let columns = [
        GridItem(.adaptive(minimum: 104, maximum: 150), spacing: JustTheme.Space.snug, alignment: .top),
    ]

    private var isSearching: Bool {
        !search.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        @Bindable var app = app
        NavigationStack(path: $app.groupsPath) {
            ZStack {
                JustBrandBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: JustTheme.Space.loose) {
                        VStack(alignment: .leading, spacing: JustTheme.Space.tight) {
                            header
                            JustSearchField("그룹·가수 이름", text: $search)
                                .padding(.horizontal, JustTheme.Space.regular)
                        }
                        if isSearching {
                            searchResults
                        } else {
                            shelves
                            // Beside what they filter, and the shelves above
                            // stay put when one is chosen.
                            genreBar
                            ForEach(visibleLabels, id: \.self) { label in
                                groupSection(label)
                            }
                        }
                    }
                    .padding(.vertical, JustTheme.Space.tight)
                    .readableColumn(JustTheme.Width.grid)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.immediately)
            }
            .toolbar(.hidden, for: .navigationBar)
            // Bright list screen; the shared tiles read their ink from this.
            .environment(\.colorScheme, .light)
            .navigationDestination(for: IdolGroup.self) {
                GroupDetailScreen(group: $0, store: artworkStore)
            }
            .sheet(isPresented: $showsSettings) { SettingsScreen() }
            .sheet(isPresented: $showsOshiPicker) {
                NavigationStack {
                    OshiPicker()
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button("닫기") { showsOshiPicker = false }
                            }
                        }
                }
            }
            // Again for each genre, so the pictures on screen are the ones
            // fetched first.
            .task(id: genre) { await artworkStore.loadAll(first: priority) }
        }
    }

    private var priority: [IdolGroup] {
        let shown = genre.map { genre in genre.labels.flatMap(IdolGroup.groups(in:)) } ?? []
        return [app.oshi].compactMap(\.self) + shown
    }

    private var header: some View {
        JustScreenHeader("링링") {
            Button { showsSettings = true } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(JustTheme.Ink.primary)
            }
            .buttonStyle(.justIcon)
            .accessibilityLabel("설정")
        }
        .padding(.leading, JustTheme.Space.regular)
        .padding(.trailing, JustTheme.Space.tight)
    }

    // MARK: - Yours

    @ViewBuilder
    private var shelves: some View {
        if let oshi = app.oshi {
            NavigationLink(value: oshi) {
                OshiCard(group: oshi, artworkURL: artworkStore.artworkURL(for: oshi))
            }
            .buttonStyle(.justPress)
            .padding(.horizontal, JustTheme.Space.regular)
        } else {
            oshiPrompt
        }
        if songs.isEmpty {
            JustActionHint(
                "노래를 고르고 가사 한 줄을 누르면 뜻과 단어가 나옵니다. 담은 단어로 복습과 퀴즈가 만들어져요.",
                symbol: "text.quote"
            )
            .dismissibleGuide("home.start")
            .padding(.horizontal, JustTheme.Space.regular)
        } else {
            continueShelf
        }
    }

    private var oshiPrompt: some View {
        Button { showsOshiPicker = true } label: {
            HStack(spacing: JustTheme.Space.regular) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("최애 고르기")
                        .kawaiiFont(26, weight: .heavy, relativeTo: .title1)
                    Text("홈 맨 위에 두고, 앱을 그 그룹의 색으로 바꿉니다.")
                        .font(JustTheme.Font.body)
                }
                .foregroundStyle(JustTheme.Kawaii.onAccent)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                photocards
            }
            .padding(JustTheme.Space.loose)
            .background(JustTheme.Kawaii.accent, in: .rect(cornerRadius: JustTheme.Radius.poster))
            .contentShape(.rect)
        }
        .buttonStyle(.justPress)
        .padding(.horizontal, JustTheme.Space.regular)
        .accessibilityElement(children: .combine)
    }

    /// Three photocards fanned the way fans hold them for a picture.
    private var photocards: some View {
        ZStack {
            ForEach(Array(IdolGroup.all.prefix(3).enumerated()), id: \.element.id) { index, group in
                GroupPhoto(group: group, url: artworkStore.artworkURL(for: group))
                    .frame(width: 62, height: 84)
                    .clipShape(.rect(cornerRadius: 7))
                    .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(.white, lineWidth: 2.5) }
                    .rotationEffect(.degrees(Double(index - 1) * 13), anchor: .bottom)
                    .offset(x: CGFloat(index - 1) * 14)
            }
        }
        .frame(width: 118, height: 100)
        .accessibilityHidden(true)
    }

    private var continueShelf: some View {
        VStack(alignment: .leading, spacing: JustTheme.Space.snug) {
            Text("이어서 듣기").justSectionTitle()
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: JustTheme.Space.snug) {
                    ForEach(songs) { song in
                        Button { app.open(song.track, in: songs.map(\.track)) } label: {
                            ArtworkTile(track: song.track, width: 132)
                        }
                        .buttonStyle(.justPress)
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.horizontal, JustTheme.Space.regular)
            }
            .scrollIndicators(.hidden)
        }
    }

    // MARK: - Everyone

    private var visibleLabels: [IdolGroup.Label] {
        genre.map { $0.labels } ?? IdolGroup.Label.allCases
    }

    /// Genre chips: a coarse filter over the many fine sections.
    private var genreBar: some View {
        ScrollView(.horizontal) {
            HStack(spacing: JustTheme.Space.tight) {
                JustFilterChip(Text("전체"), isSelected: genre == nil) { genre = nil }
                ForEach(IdolGroup.Genre.allCases, id: \.self) { value in
                    JustFilterChip(Text(value.localizedTitle), isSelected: genre == value) { genre = value }
                }
            }
            .padding(.horizontal, JustTheme.Space.regular)
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder
    private var searchResults: some View {
        let found = IdolGroup.search(search)
        if found.isEmpty {
            JustEmptyState(
                icon: "magnifyingglass",
                title: "찾는 그룹이 없습니다",
                message: "일본어나 영어 표기, 한국어 발음으로도 찾아보세요."
            )
            .frame(maxWidth: .infinity)
        } else {
            grid(found)
        }
    }

    private func groupSection(_ label: IdolGroup.Label) -> some View {
        VStack(alignment: .leading, spacing: JustTheme.Space.snug) {
            Text(label.localizedTitle).justSectionTitle()
            grid(IdolGroup.groups(in: label))
        }
    }

    private func grid(_ groups: [IdolGroup]) -> some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: JustTheme.Space.regular) {
            ForEach(groups) { group in
                NavigationLink(value: group) {
                    GroupTile(
                        group: group,
                        artworkURL: artworkStore.artworkURL(for: group),
                        isOshi: app.isOshi(group)
                    )
                }
                .buttonStyle(.justPress)
            }
        }
        .padding(.horizontal, JustTheme.Space.regular)
    }
}

/// A picture that fills its frame and no more. One that is not square would
/// otherwise widen the card it sits in — and its neighbours' touch areas.
struct GroupPhoto: View {
    let group: IdolGroup
    let url: URL?
    @State private var artwork = ArtworkLoader()

    var body: some View {
        Color(hue: group.hue, saturation: 0.14, brightness: 0.93)
            .overlay(alignment: .faces) {
                if let image = artwork.image {
                    image.resizable().scaledToFill().transition(.opacity)
                }
            }
            .clipped()
            .contentShape(.rect)
            .animation(.easeOut(duration: 0.25), value: artwork.image != nil)
            .task(id: url) { await artwork.load(url, trimmingLetterbox: true) }
            .accessibilityHidden(true)
    }
}

private extension Alignment {
    static let faces = Alignment(horizontal: .center, vertical: .faces)
}

private extension VerticalAlignment {
    /// A quarter of the way down, in the picture and the frame alike. Group
    /// photos are mostly square, and a wide crop from the middle of one cut
    /// the back row's heads off.
    enum Faces: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat { context.height * 0.25 }
    }

    static let faces = VerticalAlignment(Faces.self)
}

/// One group on the shelf: its picture, and the name under it.
private struct GroupTile: View {
    let group: IdolGroup
    let artworkURL: URL?
    let isOshi: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            GroupPhoto(group: group, url: artworkURL)
                .aspectRatio(1, contentMode: .fit)
                .clipShape(.rect(cornerRadius: JustTheme.Radius.artwork))
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                if isOshi {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(group.memberColor)
                }
                Text(group.name)
                    .font(JustTheme.Font.caption.weight(.semibold))
                    .foregroundStyle(JustTheme.Ink.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isOshi ? String(localized: "\(group.name), 최애") : group.name)
    }
}

/// The favourite group as a tour poster: the photograph, and the name across
/// a field of its colour.
private struct OshiCard: View {
    let group: IdolGroup
    let artworkURL: URL?
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        VStack(spacing: 0) {
            GroupPhoto(group: group, url: artworkURL)
                .aspectRatio(sizeClass == .regular ? 2.4 : 1.4, contentMode: .fit)
            GroupNamePlate(group: group) {
                Image(systemName: "heart.fill")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.white)
            }
        }
        .clipShape(.rect(cornerRadius: JustTheme.Radius.poster))
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "\(group.name), 최애"))
    }
}

/// A group's name in heavy white on its own colour.
struct GroupNamePlate<Trailing: View>: View {
    let group: IdolGroup
    var detail: Text?
    @ViewBuilder let trailing: Trailing

    init(group: IdolGroup, detail: Text? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.group = group
        self.detail = detail
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: JustTheme.Space.snug) {
            VStack(alignment: .leading, spacing: 2) {
                Text(group.name)
                    .kawaiiFont(32, weight: .heavy, relativeTo: .largeTitle)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .accessibilityAddTraits(.isHeader)
                // The Korean pronunciation is a reading aid for Korean
                // readers; it says nothing to an English one.
                HStack(spacing: JustTheme.Space.tight) {
                    if AppLanguage.current == .ko { Text(group.readingKo) }
                    if let detail { detail }
                }
                .font(JustTheme.Font.body.weight(.medium))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .padding(.horizontal, JustTheme.Space.loose)
        .padding(.vertical, JustTheme.Space.regular)
        // Resolved as on paper whatever is around it: white text needs the
        // deep version of the colour.
        .background(group.memberColor)
        .environment(\.colorScheme, .light)
    }
}
