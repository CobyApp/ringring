import Foundation
import RingRingCore
import Testing

@testable import RingRingMusic

/// Builds `Modules/RingRingMusic/Resources/videos.json`, the list of which
/// video plays which song that ships with the app.
///
/// The last step of `Scripts/video-table`: that collects what the channels
/// have published, this chooses — here, so that it is the app's own ranking.
/// Does nothing unless `RINGRING_VIDEO_TABLE_DIR` names the collected files.
@Suite("영상 표 만들기")
struct VideoTableReport {
    private struct Song: Decodable { let id: String, title: String, artist: String, duration: Double }

    /// Enough to get past one that refuses to play or is the wrong length.
    private static let kept = 4

    @Test("채널 영상에서 곡마다 후보를 골라 파일로 쓴다",
          .enabled(if: ProcessInfo.processInfo.environment["RINGRING_VIDEO_TABLE_DIR"] != nil))
    func build() async throws {
        let dir = URL(fileURLWithPath: ProcessInfo.processInfo.environment["RINGRING_VIDEO_TABLE_DIR"]!)
        func read<T: Decodable>(_ name: String, as: T.Type) throws -> T {
            try JSONDecoder().decode(T.self, from: Data(contentsOf: dir.appendingPathComponent(name)))
        }
        let songs = try read("songs.json", as: [String: [Song]].self)
        let uploads = try read("uploads.json", as: [String: [YouTubeClient.Candidate]].self)

        var table: [String: [String: String]] = [:]
        var lines: [String] = []
        await withTaskGroup(of: (IdolGroup, [String: String], [String]).self) { work in
            for group in IdolGroup.all {
                let published = group.youtubeChannels.flatMap { uploads[$0] ?? [] }
                let list = songs[group.id] ?? []
                work.addTask {
                    var found: [String: String] = [:]
                    var log: [String] = []
                    for song in list {
                        let track = Track(id: song.id, title: song.title, artist: song.artist, duration: song.duration)
                        let key = YouTubeClient.fold(song.title)
                        guard found[key] == nil else { continue }
                        let ranked = YouTubeClient.rankWithoutLengths(published, for: track, channels: group.youtubeChannels)
                        log.append("\(group.name)\t\(song.title)\t\(ranked.first?.title ?? "—")")
                        guard !ranked.isEmpty else { continue }
                        found[key] = ranked.prefix(Self.kept).map(\.videoID).joined(separator: " ")
                    }
                    return (group, found, log)
                }
            }
            for await (group, found, log) in work {
                if !found.isEmpty { table[group.id] = found }
                lines += log
            }
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(table).write(to: dir.appendingPathComponent("videos.json"))
        try lines.sorted().joined(separator: "\n").write(to: dir.appendingPathComponent("choices.tsv"), atomically: true, encoding: .utf8)
        #expect(!table.isEmpty)
    }
}
