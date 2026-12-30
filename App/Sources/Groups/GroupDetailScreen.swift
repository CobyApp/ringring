import RingRingCore
import RingRingDesign
import SwiftUI

/// One group's songs.
struct GroupDetailScreen: View {
    let group: IdolGroup
    let store: GroupArtworkStore

    @Environment(AppModel.self) private var app
    @State private var tracks: [Track] = []
    @State private var failure: String?
    @State private var isLoading = true
    @State private var hearts = 0
    @State private var search = ""
    /// The poster has gone by, and the bar has to say whose page this is.
    @State private var isPastPoster = false
    @State private var screen = ScreenShape()

    var body: some View {
        ZStack {
            JustBrandBackground()
            content
        }
        .readsShape(into: $screen)
        .environment(\.colorScheme, .light)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(group.name)
                    .font(JustTheme.Font.body.weight(.bold))
                    .foregroundStyle(JustTheme.Kawaii.ink)
                    .lineLimit(1)
                    .opacity(isPastPoster || tracks.isEmpty ? 1 : 0)
                    .animation(.easeOut(duration: 0.2), value: isPastPoster)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        // The bar's blur lay across the faces at the top of the photograph.
        .toolbarBackgroundVisibility(isPastPoster || tracks.isEmpty ? .automatic : .hidden, for: .navigationBar)
        .tint(JustTheme.Kawaii.ink)
        .task(id: group.id) { await load() }
    }

    @ViewBuilder
    private var content: some View {
        if isLoading {
            ProgressView().controlSize(.large)
        } else if let failure {
            JustEmptyState(
                icon: "exclamationmark.triangle",
                title: "곡을 불러오지 못했습니다",
                message: "\(failure)",
                actionTitle: "다시 시도",
                action: { Task { await load() } }
            )
        } else if tracks.isEmpty {
            JustEmptyState(
                icon: "music.note",
                title: "곡이 없습니다",
                message: "이 그룹의 곡을 아직 불러오지 못했습니다. 잠시 뒤 다시 열어 보세요."
            )
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    poster
                    VStack(spacing: 0) {
                        // Some of these lists run to two hundred songs.
                        if tracks.count > 12 {
                            JustSearchField("곡 제목", text: $search)
                                .padding(.bottom, JustTheme.Space.tight)
                        }
                    }
                    .padding(.top, JustTheme.Space.regular)
                    .padding(.horizontal, JustTheme.Space.regular)
                    .readableColumn()
                    ForEach(shownTracks) { track in
                        VStack(spacing: 0) {
                            Button { app.open(track, in: tracks) } label: { SongRow(track: track) }
                                .buttonStyle(.justPress)
                            if track.id != shownTracks.last?.id { SongRowDivider() }
                        }
                        .padding(.horizontal, JustTheme.Space.regular)
                        .readableColumn()
                    }
                    if shownTracks.isEmpty {
                        ContentUnavailableView.search(text: search)
                            .padding(.top, JustTheme.Space.section)
                    }
                }
                .padding(.bottom, JustTheme.Space.regular)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .ignoresSafeArea(edges: .top)
            .scrollEdgeEffectHidden(!isPastPoster, for: .top)
            .onScrollGeometryChange(for: Bool.self) { [posterHeight] in $0.contentOffset.y > posterHeight - 60 } action: { _, past in
                isPastPoster = past
            }
        }
    }

    private var shownTracks: [Track] {
        let wanted = search.trimmingCharacters(in: .whitespaces)
        guard !wanted.isEmpty else { return tracks }
        return tracks.filter { $0.title.localizedStandardContains(wanted) }
    }

    /// Upright, the photograph from edge to edge under the status bar, and the
    /// name on the group's colour below. On its side, the two beside each
    /// other: across the whole width the picture was a strip with no heads.
    @ViewBuilder
    private var poster: some View {
        let photo = GroupPhoto(group: group, url: store.artworkURL(for: group))
        let plate = GroupNamePlate(group: group, detail: Text("\(tracks.count)곡")) { oshiButton }
        if screen.isWide {
            HStack(alignment: .bottom, spacing: 0) {
                plate
                photo
                    .frame(width: posterHeight * 1.4, height: posterHeight)
                    .padding(.trailing, -screen.insets.trailing)
            }
            .background { group.memberColor.padding(.horizontal, -200) }
        } else {
            VStack(spacing: 0) {
                photo.frame(height: posterHeight)
                plate
            }
        }
    }

    /// Square on a phone. Anywhere else it stops where the first songs still
    /// show under it.
    private var posterHeight: CGFloat {
        let full = screen.fullSize
        return screen.isWide
            ? min(full.height * 0.62, screen.size.width * 0.52 / 1.4)
            : min(full.width, full.height * 0.5)
    }

    /// 「최애」 — a heart that fills in, on the colour plate.
    private var oshiButton: some View {
        let isOshi = app.isOshi(group)
        return Button {
            withAnimation(.snappy) { app.toggleOshi(group) }
            if app.isOshi(group) {
                hearts += 1
                Haptics.correct()
            } else {
                Haptics.tick()
            }
        } label: {
            Label("최애", systemImage: isOshi ? "heart.fill" : "heart")
                .font(JustTheme.Font.body.weight(.semibold))
                .foregroundStyle(isOshi ? group.memberColor : .white)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(isOshi ? .white : .clear, in: .capsule)
                .overlay { Capsule().strokeBorder(.white, lineWidth: 1.5) }
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.justIcon)
        .celebrate(trigger: hearts, count: 14, spread: 60)
        .accessibilityLabel(isOshi ? "최애에서 빼기" : "최애로 정하기")
        .accessibilityAddTraits(isOshi ? .isSelected : [])
    }

    private func load() async {
        // Already fetched for the card, usually — the same request carried the
        // songs, so opening a group the grid has shown costs nothing.
        if let cached = store.songs(for: group) {
            tracks = cached
            isLoading = false
            return
        }
        isLoading = true
        failure = nil
        do {
            tracks = try await store.reload(group).songs
        } catch {
            failure = error.localizedDescription
        }
        isLoading = false
    }
}
