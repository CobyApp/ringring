import Foundation
import RingRingCore
import Testing

@testable import RingRingMusic

@Suite("키 없이 영상 찾기")
struct KeylessVideoTests {
    private func track(_ title: String, artist: String = "CANDY TUNE", duration: TimeInterval = 200) -> Track {
        Track(id: "1", title: title, artist: artist, duration: duration)
    }

    @Test("앱에 담긴 표를 읽고, 여러 그룹의 곡이 들어 있다")
    func bundledTableLoads() throws {
        #expect(!VideoTable.bundled.videoIDs(for: track("キス・ミー・パティシエ")).isEmpty)
        #expect(!VideoTable.bundled.videoIDs(for: track("アイドル", artist: "YOASOBI")).isEmpty)
        for id in VideoTable.bundled.videoIDs(for: track("アイドル", artist: "YOASOBI")) {
            #expect(VideoLink.isVideoID(id))
        }
    }

    @Test("판본이 붙은 곡은 원곡의 영상을 쓰고, 모르는 곡은 비어 있다")
    func editionsFallBack() throws {
        let group = try #require(IdolGroup.group(forArtist: "CANDY TUNE"))
        let key = YouTubeClient.fold("倍倍FIGHT!")
        let table = VideoTable(data: Data(#"{"\#(group.id)":{"\#(key)":"aaaaaaaaaaa bbbbbbbbbbb"}}"#.utf8))
        #expect(table.videoIDs(for: track("倍倍FIGHT! (2024 ver.)")) == ["aaaaaaaaaaa", "bbbbbbbbbbb"])
        #expect(table.videoIDs(for: track("없는 곡")).isEmpty)
        #expect(table.videoIDs(for: track("倍倍FIGHT!", artist: "모르는 가수")).isEmpty)
        #expect(VideoTable(data: Data()).videoIDs(for: track("倍倍FIGHT!")).isEmpty)
    }

    @Test("채널 피드에서 ID와 제목을 읽는다")
    func feed() {
        let xml = """
        <?xml version="1.0"?><feed xmlns:yt="y" xmlns:media="m" xmlns="a"><title>채널</title><author><name>채널</name></author>
        <entry><yt:videoId>abcdefghijk</yt:videoId><title>x</title><author><name>KAWAII LAB.</name></author>
        <media:group><media:title>A &amp; B【MV】</media:title></media:group></entry></feed>
        """
        #expect(ChannelFeed.parse(Data(xml.utf8), channelID: "UC1")
            == [.init(videoID: "abcdefghijk", title: "A & B【MV】", channelTitle: "KAWAII LAB.", channelID: "UC1")])
        #expect(ChannelFeed.parse(Data("not xml".utf8), channelID: "UC1").isEmpty)
    }

    @Test("길이를 모를 때는 메이킹과 티저를 제목으로 거른다")
    func makingOfsAreDropped() {
        let titles = ["[Behind The Scenes] 倍倍FIGHT!", "倍倍FIGHT! MV Teaser", "倍倍FIGHT! Choreography Video", "倍倍FIGHT!【MV】"]
        let found = YouTubeClient.rankWithoutLengths(
            titles.enumerated().map { .init(videoID: "\($0)", title: $1, channelTitle: "CANDY TUNE", channelID: "UC1") },
            for: track("倍倍FIGHT!"), channels: ["UC1"]
        )
        #expect(found.map(\.videoID) == ["3", "2"])
    }

    @Test("곡이 될 수 없는 길이를 가린다", arguments: [(15.0, false), (90, false), (110, true), (210, true), (500, true), (501, false), (5400, false)])
    func lengths(seconds: Double, fits: Bool) {
        #expect(YouTubeClient.fits(seconds, song: 200) == fits)
    }

    @Test("곡 길이를 모르면 거르지 않는다")
    func unknownLength() { #expect(YouTubeClient.fits(15, song: 0)) }

    @Test("YouTube가 주는 링크 모양을 모두 읽는다", arguments: [
        "https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=10s", "https://youtu.be/dQw4w9WgXcQ?si=abc", "youtu.be/dQw4w9WgXcQ",
        "https://m.youtube.com/watch?app=desktop&v=dQw4w9WgXcQ", "https://youtube.com/shorts/dQw4w9WgXcQ",
        "https://music.youtube.com/watch?v=dQw4w9WgXcQ", "https://www.youtube.com/live/dQw4w9WgXcQ", "제목 https://youtu.be/dQw4w9WgXcQ",
    ])
    func links(link: String) { #expect(VideoLink.videoID(in: link) == "dQw4w9WgXcQ") }

    /// The id goes into the player page's script.
    @Test("YouTube 링크가 아니거나 ID가 이상하면 받지 않는다", arguments: [
        "", "안녕", "https://example.com/watch?v=dQw4w9WgXcQ", "https://notyoutube.com/watch?v=dQw4w9WgXcQ",
        "https://www.youtube.com/@channel", "https://youtu.be/abc", "https://youtu.be/';alert(1);//", "https://www.youtube.com/watch?v=dQw4w9WgXc'",
    ])
    func badLinks(link: String) { #expect(VideoLink.videoID(in: link) == nil) }

    @Test("고른 영상을 기억하고 지운다")
    func picks() throws {
        let name = "picks-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let picks = VideoPicks(defaults: defaults)
        picks["1"] = "dQw4w9WgXcQ"
        #expect(picks["1"] == "dQw4w9WgXcQ")
        #expect(picks["2"] == nil)
        picks["1"] = nil
        #expect(picks["1"] == nil)
    }
}
