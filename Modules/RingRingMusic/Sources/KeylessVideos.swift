import Foundation
import RingRingCore

/// Finding a song's video without an API key.
///
/// Three sources, none of which needs a key or an account:
/// the list that ships with the app (`VideoTable`), the public feed of each
/// of the group's channels for what came out since (`ChannelFeed`), and a
/// link the reader pastes in (`VideoLink`).

// MARK: - The list that ships

/// Which videos play which song, worked out ahead of time and shipped.
///
/// Built by `Scripts/video-table` from the groups' own channels with the same
/// ranking the app uses. Holds video ids only, best first; what it cannot
/// know is a video's length, so the player checks that once it starts — see
/// `YouTubeClient.fits`.
public struct VideoTable: Sendable {
    /// Video ids, separated by spaces, by catalogue artist id and song key.
    private let videos: [String: [String: String]]

    public static let bundled = VideoTable(
        data: Bundle.module.url(forResource: "videos", withExtension: "json").flatMap { try? Data(contentsOf: $0) } ?? Data()
    )

    init(data: Data) {
        videos = (try? JSONDecoder().decode([String: [String: String]].self, from: data)) ?? [:]
    }

    public func videoIDs(for track: Track) -> [String] {
        guard let group = IdolGroup.group(forArtist: track.artist), let songs = videos[group.id] else { return [] }
        for key in Self.keys(for: track.title) {
            if let found = songs[key] { return found.split(separator: " ").map(String.init) }
        }
        return []
    }

    /// The whole title, then the title without its edition: an album's
    /// 「(2024 ver.)」 that has no video of its own plays the song's.
    static func keys(for title: String) -> [String] {
        let whole = YouTubeClient.fold(title)
        return [whole] + YouTubeClient.titleKeys(title).filter { $0 != whole }
    }
}

// MARK: - A channel's feed

/// The newest videos of a channel, from the feed YouTube publishes for feed
/// readers. Fifteen at a time, which is enough for what came out after the
/// shipped list was made.
struct ChannelFeed: Sendable {
    let session: URLSession

    /// Long videos first: a channel's own feed is mostly Shorts, and fifteen
    /// of those can be three days. That narrower feed is not promised by
    /// YouTube, so the plain one stands behind it.
    static func urls(forChannel id: String) -> [URL] {
        let base = "https://www.youtube.com/feeds/videos.xml"
        return [
            id.hasPrefix("UC") ? URL(string: "\(base)?playlist_id=UULF\(id.dropFirst(2))") : nil,
            URL(string: "\(base)?channel_id=\(id)"),
        ].compactMap { $0 }
    }

    /// Empty for a channel that has no feed, as the auto-generated ones do not.
    func videos(ofChannel id: String) async throws -> [YouTubeClient.Candidate] {
        for url in Self.urls(forChannel: id) {
            let (data, response) = try await session.data(from: url)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 200
            if status == 404 { continue }
            guard status == 200 else { throw URLError(.badServerResponse) }
            return Self.parse(data, channelID: id)
        }
        return []
    }

    static func parse(_ data: Data, channelID: String) -> [YouTubeClient.Candidate] {
        let reader = Reader(channelID: channelID)
        let parser = XMLParser(data: data)
        parser.delegate = reader
        parser.parse()
        return reader.found
    }

    private final class Reader: NSObject, XMLParserDelegate {
        let channelID: String
        var found: [YouTubeClient.Candidate] = []
        private var text = ""
        private var id = "", title = "", author = ""

        init(channelID: String) { self.channelID = channelID }

        func parser(_: XMLParser, didStartElement name: String, namespaceURI _: String?, qualifiedName _: String?, attributes _: [String: String]) {
            text = ""
            if name == "entry" { id = ""; title = ""; author = "" }
        }

        func parser(_: XMLParser, foundCharacters string: String) { text += string }

        func parser(_: XMLParser, didEndElement name: String, namespaceURI _: String?, qualifiedName _: String?) {
            switch name {
            case "yt:videoId": id = text
            case "media:title": title = text
            case "name": author = text
            case "entry" where !id.isEmpty:
                found.append(.init(videoID: id, title: title, channelTitle: author, channelID: channelID))
            default: break
            }
        }
    }
}

// MARK: - A link from the reader

/// A YouTube link pasted by the reader.
public enum VideoLink {
    public enum Failure: Error, Equatable, LocalizedError {
        case notYouTube
        case unavailable

        public var errorDescription: String? {
            switch self {
            case .notYouTube: String(localized: "YouTube 영상 링크가 아닙니다. 공유 버튼에서 복사한 링크를 넣어 주세요.")
            case .unavailable: String(localized: "이 영상은 앱에서 재생할 수 없습니다. 다른 영상을 골라 주세요.")
            }
        }
    }

    /// The video a link points at, in any of the forms YouTube hands out.
    public static func videoID(in text: String) -> String? {
        // The share sheet of some apps puts the title in front of the link.
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        for word in words {
            guard let url = URLComponents(string: word.contains("://") ? word : "https://" + word),
                  let host = url.host?.lowercased() else { continue }
            let path = url.path.split(separator: "/").map(String.init)
            var id: String?
            if host == "youtu.be" {
                id = path.first
            } else if host == "youtube.com" || host.hasSuffix(".youtube.com") {
                if path.first == "watch" {
                    id = url.queryItems?.first { $0.name == "v" }?.value
                } else if path.count > 1, ["shorts", "embed", "live", "v"].contains(path[0]) {
                    id = path[1]
                }
            }
            if let id, isVideoID(id) { return id }
        }
        return nil
    }

    /// Eleven characters of a known alphabet. The id is written into the
    /// player page's script, so nothing else may pass.
    static func isVideoID(_ id: String) -> Bool {
        id.wholeMatch(of: /[A-Za-z0-9_-]{11}/) != nil
    }

    /// Asks YouTube whether the video exists and may be played outside its
    /// own site. Needs no key.
    static func check(_ id: String, session: URLSession) async throws {
        var components = URLComponents(string: "https://www.youtube.com/oembed")!
        components.queryItems = [
            .init(name: "format", value: "json"),
            .init(name: "url", value: "https://www.youtube.com/watch?v=\(id)"),
        ]
        let (_, response) = try await session.data(from: components.url!)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Failure.unavailable }
    }

    /// YouTube's own search for a song, to be opened outside the app.
    public static func searchPage(for track: Track) -> URL {
        var components = URLComponents(string: "https://www.youtube.com/results")!
        components.queryItems = [.init(name: "search_query", value: "\(track.artist) \(track.title)")]
        return components.url!
    }
}

/// The videos the reader chose, by song id. In the defaults rather than with
/// the found ones in Caches: a choice cannot be looked up again.
struct VideoPicks {
    private static let key = "videoPicks"
    var defaults: UserDefaults = .standard

    subscript(trackID: String) -> String? {
        get { (defaults.dictionary(forKey: Self.key) as? [String: String])?[trackID] }
        nonmutating set {
            var all = defaults.dictionary(forKey: Self.key) as? [String: String] ?? [:]
            all[trackID] = newValue
            defaults.set(all, forKey: Self.key)
        }
    }
}
