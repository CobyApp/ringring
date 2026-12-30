import RingRingCore
import RingRingDesign
import SwiftData
import SwiftUI

/// Every song you have opened, newest first.
///
/// This is the playlist the app builds for you by being used: a song enters it
/// the moment it is opened and carries its study progress with it. Second tab,
/// because after the first day it is where most sessions start — the group
/// grid is for finding a new song, this is for going back to one.
struct MySongsScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var context
    @Query(sort: \StudySong.lastOpenedAt, order: .reverse) private var songs: [StudySong]

    var body: some View {
        NavigationStack {
            ZStack {
                JustBrandBackground()
                if songs.isEmpty {
                    JustEmptyState(
                        icon: "music.note.list",
                        title: "아직 연 곡이 없습니다",
                        message: "노래를 열면 가사와 해석이 함께 여기에 남아, 오프라인에서도 다시 볼 수 있습니다.",
                        actionTitle: "그룹 보러 가기",
                        action: { app.tab = .groups }
                    )
                } else {
                    list
                }
            }
            .environment(\.colorScheme, .light)
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var list: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: JustTheme.Space.tight) {
                JustScreenHeader("내 노래") {
                    Text("\(songs.count)곡")
                        .font(JustTheme.Font.caption.monospacedDigit())
                        .foregroundStyle(JustTheme.Ink.secondary)
                }
                LazyVStack(spacing: 0) {
                    ForEach(songs) { song in
                        Button { app.open(song.track, in: songs.map(\.track)) } label: { row(song) }
                            .buttonStyle(.justPress)
                            .contextMenu {
                                Button("목록에서 빼기", systemImage: "trash", role: .destructive) {
                                    remove(song)
                                }
                            }
                            // The long press announces itself to nobody;
                            // VoiceOver gets it as an action.
                            .accessibilityAction(named: "목록에서 빼기") { remove(song) }
                        if song.id != songs.last?.id { SongRowDivider() }
                    }
                }
            }
            .padding(.horizontal, JustTheme.Space.regular)
            .padding(.vertical, JustTheme.Space.tight)
            .readableColumn()
        }
        .scrollIndicators(.hidden)
    }

    private func row(_ song: StudySong) -> some View {
        SongRow(
            track: song.track,
            showsArtist: true,
            savedWords: Set(song.occurrences.compactMap { $0.vocab?.key }).count
        )
    }

    /// Taking a song out of the list takes its record with it — the lyrics,
    /// the analysis, the progress. Saved words stay: they are the reader's,
    /// not the song's.
    private func remove(_ song: StudySong) {
        context.delete(song)
    }
}
