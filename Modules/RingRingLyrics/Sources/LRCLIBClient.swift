import CryptoKit
import Foundation
import RingRingCore

/// Client for lrclib.net — an open, key-free, community lyrics database with
/// good coverage of Japanese releases and, crucially, time-synced LRC.
///
/// The catalogue does not provide lyrics — the Music app
/// shows them, the catalog API does not — so a dedicated lyrics source is
/// required no matter where the songs come from.
public struct LRCLIBClient: Sendable {
    public enum Failure: LocalizedError {
        case notFound
        case instrumental
        /// LRCLIB itself is down or overloaded (5xx, 429) — nothing about the
        /// song, and nothing another spelling would change.
        case serverBusy(Int)
        case offline
        case transport(String)

        public var errorDescription: String? {
            switch self {
            case .notFound: String(localized: "가사 DB에 아직 없는 곡입니다. 가사를 붙여 넣거나, 이름을 고쳐 다시 찾아 보세요.")
            case .instrumental: String(localized: "연주곡으로 등록된 트랙이라 가사가 없습니다.")
            case .serverBusy: String(localized: "가사 서버가 잠시 응답하지 않습니다. 조금 뒤에 다시 찾아 주세요.")
            case .offline: String(localized: "인터넷에 연결되어 있지 않아 가사를 찾지 못했습니다.")
            case .transport(let message): message
            }
        }
    }

    struct Record: Decodable, Sendable {
        let trackName: String?
        let artistName: String?
        let albumName: String?
        let duration: Double?
        let instrumental: Bool?
        let plainLyrics: String?
        let syncedLyrics: String?
    }

    private static let host = "https://lrclib.net"
    /// How many of the later spellings are asked at once.
    static let spellingsInFlight = 2
    /// lrclib asks clients to identify themselves.
    private static let userAgent = "RingRing/1.1 (https://github.com/CobyApp/ringring; Japanese study app)"

    private let session: URLSession
    /// How long to wait before asking a busy server once more.
    private let retryDelay: Duration

    public init(session: URLSession = .shared, retryDelay: Duration = .seconds(1)) {
        self.retryDelay = retryDelay
        self.session = session
    }

    /// Exact lookup first, then a fuzzy search — the exact endpoint needs the
    /// duration to match within a couple of seconds, which often misses when
    /// LRCLIB's entry was timed against a different release of the same song
    /// (single vs album vs remaster).
    public func lyrics(
        artist: String,
        title: String,
        album: String? = nil,
        duration: TimeInterval? = nil
    ) async throws -> Lyrics {
        // The exact endpoint is asked with the real metadata only: it matches on
        // all four fields, so a trimmed title would not help it.
        var exactRecord: Record?
        if let duration, duration > 0 {
            do {
                exactRecord = try await exact(
                    artist: artist,
                    title: title,
                    album: album,
                    duration: duration
                )
            } catch let error where error.isCancellation {
                // The caller has gone — another song, a closed player. Carrying
                // on through the search below would spend a dozen requests on an
                // answer nobody is waiting for.
                throw error
            } catch let error as Failure where error.isServerWide {
                throw error
            } catch {
                // A miss here is ordinary; the search is the real attempt.
            }
        }
        if let record = exactRecord,
           record.syncedLyrics?.isEmpty == false || record.instrumental == true,
           Self.isJapanese(record.syncedLyrics ?? record.plainLyrics ?? "") {
            return try Self.lyrics(from: record)
        }

        // Searching is attempted once per spelling, cleanest last. The catalogue
        // titles carry decoration LRCLIB does not index, and a single "(feat. …)"
        // takes the count from twenty results to none — for the structured
        // search and the free-text fallback alike, so there was no way back.
        var transportFailure: Error?
        // The right words without times. Kept while the other spellings are
        // asked, because a timed sheet is often filed under one of them.
        var untimed: Record?
        if let exactRecord, Self.isJapanese(exactRecord.plainLyrics ?? ""), exactRecord.instrumental != true {
            untimed = exactRecord
        }
        // A Japanese sheet whose length does not match this release — the
        // studio version of a live take, the full song for a TV-size edit.
        // Its timings would land on the wrong lines, but the words are the
        // words; kept as plain text if nothing better turns up.
        var differentEdit: Record?
        /// Reads one spelling's answer. Returns the lyrics when it settles the
        /// song; throws for the failures that end the whole lookup.
        func consider(_ outcome: Result<[Record], Error>) throws -> Lyrics? {
            switch outcome {
            case .success(let found):
                // Whatever was asked, the answer has to be this artist's. The
                // title alone finds every song of that name, and the free-text
                // search anything that shares a word with it.
                let results = found.filter { Self.isCredited($0, to: artist) }
                if let best = Self.best(from: results, duration: duration) {
                    if best.syncedLyrics?.isEmpty == false { return try Self.lyrics(from: best) }
                    untimed = untimed ?? best
                }
                if differentEdit == nil, let sheet = Self.bestRegardlessOfLength(from: results) {
                    differentEdit = sheet
                }
            case .failure(let error) where error.isCancellation:
                throw error
            case .failure(let error as Failure) where error.isServerWide:
                // The words are already in hand; they beat an apology.
                if let untimed { return try Self.lyrics(from: untimed) }
                // Down for every query alike. Going through the remaining
                // spellings only piled more requests on a struggling server
                // and kept the reader waiting for the same answer.
                throw error
            case .failure(let error):
                // Kept, not thrown: a later spelling may still succeed, and if
                // none does the user deserves the network's reason rather than
                // "not found".
                transportFailure = transportFailure ?? error
            }
            return nil
        }

        let variants = Self.queryVariants(artist: artist, title: title)
        // The catalogue's own spelling alone first: it is the one that finds
        // most songs, and it learns whether the server is up before more
        // requests go out.
        if let first = variants.first {
            try Task.checkCancellation()
            let outcome = await Result { try await search(artist: first.artist, title: first.title) }
            if let lyrics = try consider(outcome) { return lyrics }
        }
        // The other spellings two at a time, still taken in order: a later
        // spelling's answer is used only once every earlier one has come back
        // without one. One after another, a song LRCLIB does not have kept the
        // reader on 「Finding lyrics」 for four to eight seconds; all at once,
        // the burst drew an occasional 503 from a free community server.
        let rest = Array(variants.dropFirst())
        if !rest.isEmpty {
            let found: Lyrics? = try await withThrowingTaskGroup(of: (Int, Result<[Record], Error>).self) { group in
                var started = 0
                func startNext() {
                    guard started < rest.count else { return }
                    let index = started
                    let variant = rest[index]
                    started += 1
                    group.addTask {
                        (index, await Result { try await search(artist: variant.artist, title: variant.title) })
                    }
                }
                for _ in 0..<Self.spellingsInFlight { startNext() }
                var arrived: [Int: Result<[Record], Error>] = [:]
                var next = 0
                for try await (index, outcome) in group {
                    startNext()
                    arrived[index] = outcome
                    while let ready = arrived.removeValue(forKey: next) {
                        next += 1
                        if let lyrics = try consider(ready) {
                            group.cancelAll()
                            return lyrics
                        }
                    }
                }
                return nil
            }
            if let found { return found }
        }
        if let untimed { return try Self.lyrics(from: untimed) }
        if let differentEdit {
            return try Self.lyrics(from: differentEdit, asPlain: true)
        }
        if let transportFailure { throw transportFailure }
        throw Failure.notFound
    }

    /// Whether a record is by the artist asked for, in any of the spellings
    /// the roster knows.
    ///
    /// Asked by title alone, LRCLIB answers with any artist's song of that
    /// name, and one close in length was shown as this one's lyrics: Snow
    /// Man's 「くちびる」 opened with another singer's words. Wrong lyrics look
    /// right and are studied; none can be pasted in.
    static func isCredited(_ record: Record, to artist: String) -> Bool {
        let credit = record.artistName ?? ""
        let credited = names(in: credit)
        guard !credited.isEmpty else { return false }
        let group = IdolGroup.group(forArtist: artist)
        let wanted = names(in: artist).union(([group?.name].compactMap(\.self) + (group?.aliases ?? [])).map(foldedName))
        if !wanted.isDisjoint(with: credited) { return true }
        // 「Mrs. GREEN APPLE Official」, 「初音ミク(DECO*27)」. Short names must
        // match whole: 「Eve」 is inside a great many others.
        let whole = foldedName(credit)
        return wanted.contains { name in
            name.count >= 4 && (whole.contains(name) || credited.contains { $0.count >= 4 && name.contains($0) })
        }
    }

    /// Every act in a credit, folded: 「A, B & C (feat. D)」 is four names.
    private static func names(in credit: String) -> Set<String> {
        let parts = credit
            .replacingOccurrences(of: #"(?i)\b(feat|ft|with)\b\.?|[,、,/&&×;()()\[\]]"#, with: "\n", options: .regularExpression)
            .split(separator: "\n")
            .map { foldedName(String($0)) }
        return Set(parts + [foldedName(credit)]).filter { !$0.isEmpty }
    }

    /// Width, case, spaces and punctuation gone. The signs some groups are
    /// named with are kept: without them 「=LOVE」 is every artist called Love.
    private static func foldedName(_ name: String) -> String {
        let folded = name.precomposedStringWithCompatibilityMapping.lowercased()
        return String(folded.filter { $0.isLetter || $0.isNumber || "=≠≒".contains($0) })
    }

    /// The spellings worth trying, most faithful first.
    ///
    /// Only ever *adds* attempts. The catalog's own spelling is asked first, so
    /// trimming can never lose a song that the untrimmed query would have found.
    static func queryVariants(
        artist: String,
        title: String
    ) -> [(artist: String, title: String)] {
        var variants: [(artist: String, title: String)] = [(artist, title)]
        let cleanTitle = simplifiedTitle(title)
        let cleanArtist = primaryArtist(artist)
        let plainTitle = plainestTitle(cleanTitle)

        var candidates = [(artist, cleanTitle), (cleanArtist, cleanTitle), (cleanArtist, plainTitle)]
        // The group's other spellings — LRCLIB often has a Japanese group
        // under its katakana name — and finally the title alone, whose answers
        // `isCredited` keeps to this artist.
        for alias in IdolGroup.group(forArtist: artist)?.aliases ?? [] {
            candidates.append((alias, cleanTitle))
        }
        candidates.append(("", plainTitle))

        for candidate in candidates
        where !variants.contains(where: { $0 == candidate }) && !candidate.1.isEmpty {
            variants.append(candidate)
        }
        return variants
    }

    /// The title with its subtitle and edition gone: 「〜こんなに幸せでいいのかな?〜」,
    /// 「-TV size-」, 「 - Single Version」. Half-width for the punctuation.
    static func plainestTitle(_ title: String) -> String {
        var result = title
        for pattern in [#"\s*[〜~][^〜~]*[〜~]\s*$"#, #"\s+-\s*[^-]*-?\s*$"#, #"\s*[-−–—]\s*(TV|tv|Single|Album|Short|Live|Remix|Ver|ver)[^\n]*$"#] {
            result = result.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
        }
        result = result.precomposedStringWithCompatibilityMapping.trimmingCharacters(in: .whitespaces)
        return result.isEmpty ? title : result
    }

    /// Drops the decoration the catalogue appends and LRCLIB does not index.
    static func simplifiedTitle(_ title: String) -> String {
        var result = title.trimmingCharacters(in: .whitespaces)

        for suffix in [" - Single", " - EP"] where result.hasSuffix(suffix) {
            result = String(result.dropLast(suffix.count)).trimmingCharacters(in: .whitespaces)
        }

        // Trailing bracketed groups: "(feat. …)", "(Remix)", "[Live]". Stripped
        // repeatedly, because a title can carry two of them.
        while let open = openerMatchingFinalBracket(of: result) {
            let remainder = String(result[result.startIndex..<open])
                .trimmingCharacters(in: .whitespaces)
            // A title that is nothing but the bracket is left alone; querying
            // for an empty string finds everything and means nothing.
            guard !remainder.isEmpty else { break }
            result = remainder
        }

        return result
    }

    /// Where the group that closes the string begins, counting depth.
    ///
    /// Taking the *last* opening bracket instead cut inside a nested group:
    /// "Yes! 東京 (feat. A (B))" lost everything from the inner "(", leaving
    /// "Yes! 東京 (feat. A" with the bracket unmatched.
    private static func openerMatchingFinalBracket(of title: String) -> String.Index? {
        guard let last = title.last else { return nil }
        let opener: Character
        switch last {
        case ")": opener = "("
        case "]": opener = "["
        default: return nil
        }

        var depth = 0
        var index = title.endIndex
        while index > title.startIndex {
            index = title.index(before: index)
            if title[index] == last { depth += 1 }
            if title[index] == opener {
                depth -= 1
                if depth == 0 { return index }
            }
        }
        return nil
    }

    /// The first act named, without its parenthetical reading.
    ///
    /// The catalogue joins collaborators into one string — "EBiDAN (恵比寿学園男子部),
    /// 超特急, M!LK & 原因は自分にある。" — where LRCLIB indexes a single name.
    static func primaryArtist(_ artist: String) -> String {
        var result = artist.trimmingCharacters(in: .whitespaces)

        for separator in [",", " & ", " feat", " with ", " × "] {
            if let range = result.range(of: separator, options: .caseInsensitive) {
                result = String(result[result.startIndex..<range.lowerBound])
            }
        }

        if let open = result.firstIndex(of: "("), open != result.startIndex {
            result = String(result[result.startIndex..<open])
        }

        let trimmed = result.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? artist : trimmed
    }

    private func exact(
        artist: String,
        title: String,
        album: String?,
        duration: TimeInterval
    ) async throws -> Record {
        var components = URLComponents(string: "\(Self.host)/api/get")!
        components.queryItems = [
            URLQueryItem(name: "artist_name", value: artist),
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "album_name", value: album ?? ""),
            URLQueryItem(name: "duration", value: String(Int(duration.rounded()))),
        ]
        return try await get(components.url!, as: Record.self)
    }

    func search(artist: String, title: String) async throws -> [Record] {
        var components = URLComponents(string: "\(Self.host)/api/search")!
        components.queryItems = [URLQueryItem(name: "track_name", value: title)]
            + (artist.isEmpty ? [] : [URLQueryItem(name: "artist_name", value: artist)])
        let results = try await get(components.url!, as: [Record].self)
        guard results.isEmpty, !artist.isEmpty else { return results }

        // Fall back to a free-text query: Japanese artist names are often
        // indexed in a different script than the catalog spells them.
        var loose = URLComponents(string: "\(Self.host)/api/search")!
        loose.queryItems = [URLQueryItem(name: "q", value: "\(artist) \(title)")]
        return try await get(loose.url!, as: [Record].self)
    }

    private func get<T: Decodable>(_ url: URL, as type: T.Type) async throws -> T {
        do {
            return try await getOnce(url, as: type)
        } catch let busy as Busy {
            // A 503 is often a moment's overload; one more try after a pause
            // gets through more often than not. Only one — a server that is
            // actually down should not be hammered.
            // The server's own 「come back in」 is honoured, unless it is longer
            // than a reader will wait. Spread a little, so two spellings turned
            // away together do not return together.
            let wait = max(retryDelay, busy.retryAfter ?? .zero)
            guard wait <= Self.longestRetryWait else { throw Failure.serverBusy(busy.status) }
            try await Task.sleep(for: wait * Double.random(in: 1...1.3))
            do {
                return try await getOnce(url, as: type)
            } catch let busy as Busy {
                throw Failure.serverBusy(busy.status)
            }
        }
    }

    // MARK: - Contributing

    /// Uploads lyrics for a song LRCLIB does not have, so the next reader —
    /// this one on another device, or anyone — finds them without pasting.
    ///
    /// LRCLIB has no accounts; instead a publish must carry a proof-of-work
    /// token, computed against a one-time challenge, which throttles spam. The
    /// work is a hash search done off the main actor.
    ///
    /// The caller passes exactly what it is studying: `synced` when the pasted
    /// text carried timestamps (so others get the synced version too), and
    /// `plain` always, timestamps stripped.
    public func publish(
        title: String,
        artist: String,
        album: String?,
        duration: TimeInterval,
        plain: String,
        synced: String?
    ) async throws {
        let challenge = try await requestChallenge()
        // The hash search runs off the actor; `Task.detached` does not inherit
        // cancellation, so it is forwarded by hand — otherwise closing the sheet
        // would leave a core spinning until a nonce turned up.
        let work = Task.detached(priority: .utility) {
            try Self.solveChallenge(prefix: challenge.prefix, target: challenge.target)
        }
        let nonce: String
        do {
            nonce = try await withTaskCancellationHandler {
                try await work.value
            } onCancel: {
                work.cancel()
            }
        } catch {
            work.cancel()
            throw error
        }

        var request = URLRequest(url: URL(string: "\(Self.host)/api/publish")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("\(challenge.prefix):\(nonce)", forHTTPHeaderField: "X-Publish-Token")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "trackName": title,
            "artistName": artist,
            "albumName": album ?? "",
            "duration": Int(duration.rounded()),
            "plainLyrics": plain,
            "syncedLyrics": synced ?? "",
        ])

        let (_, response): (Data, URLResponse)
        do {
            (_, response) = try await session.data(for: request)
        } catch let error as URLError where Self.offlineCodes.contains(error.code) {
            throw Failure.offline
        } catch {
            throw Failure.transport(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else {
            throw Failure.transport(String(localized: "응답을 해석하지 못했습니다."))
        }
        if http.statusCode == 429 || (500..<600).contains(http.statusCode) {
            throw Failure.serverBusy(http.statusCode)
        }
        guard (200..<300).contains(http.statusCode) else {
            throw Failure.transport(String(localized: "LRCLIB 공유 오류 (\(http.statusCode))"))
        }
    }

    private struct Challenge: Decodable { let prefix: String; let target: String }

    private func requestChallenge() async throws -> Challenge {
        var request = URLRequest(url: URL(string: "\(Self.host)/api/request-challenge")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError where Self.offlineCodes.contains(error.code) {
            throw Failure.offline
        } catch {
            throw Failure.transport(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw Failure.transport(String(localized: "공유를 시작하지 못했습니다."))
        }
        return try JSONDecoder().decode(Challenge.self, from: data)
    }

    /// Finds a nonce whose SHA-256(prefix + nonce) is at or below the target.
    ///
    /// The target is 32 bytes as hex; a hash counts when, read big-endian, it
    /// is no greater. Pure and static so it runs on a background thread with
    /// nothing shared. Cancellable — a reader who backs out is not held.
    static func solveChallenge(prefix: String, target: String) throws -> String {
        let targetBytes = bytes(fromHex: target)
        var nonce = 0
        while true {
            if nonce & 0x3FFF == 0 { try Task.checkCancellation() }
            let digest = SHA256.hash(data: Data("\(prefix)\(nonce)".utf8))
            if withinTarget(digest, targetBytes) { return String(nonce) }
            nonce += 1
        }
    }

    private static func withinTarget(_ digest: SHA256.Digest, _ target: [UInt8]) -> Bool {
        for (byte, limit) in zip(digest, target) {
            if byte < limit { return true }
            if byte > limit { return false }
        }
        return true
    }

    private static func bytes(fromHex hex: String) -> [UInt8] {
        var result: [UInt8] = []
        var index = hex.startIndex
        while index < hex.endIndex, let next = hex.index(index, offsetBy: 2, limitedBy: hex.endIndex) {
            if let byte = UInt8(hex[index..<next], radix: 16) { result.append(byte) }
            index = next
        }
        return result
    }

    /// 429 or 5xx, with how long the server asked to be left alone.
    private struct Busy: Error {
        let status: Int
        let retryAfter: Duration?
    }

    private static let longestRetryWait: Duration = .seconds(5)

    private func getOnce<T: Decodable>(_ url: URL, as type: T.Type) async throws -> T {
        var request = URLRequest(url: url)
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 15

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch let error where error.isCancellation {
            // Passed through as it is. Wrapped as `.transport`, a cancelled
            // lookup looked like a network failure: the loop above kept trying
            // spellings, and the reader was shown "cancelled" as the reason
            // there were no lyrics.
            throw error
        } catch let error as URLError where Self.offlineCodes.contains(error.code) {
            throw Failure.offline
        } catch {
            throw Failure.transport(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse else {
            throw Failure.transport(String(localized: "응답을 해석하지 못했습니다."))
        }
        guard http.statusCode != 404 else { throw Failure.notFound }
        if http.statusCode == 429 || (500..<600).contains(http.statusCode) {
            let seconds = http.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init)
            throw Busy(status: http.statusCode, retryAfter: seconds.map { .seconds($0) })
        }
        guard (200..<300).contains(http.statusCode) else {
            throw Failure.transport(String(localized: "LRCLIB 오류 (\(http.statusCode))"))
        }

        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw Failure.transport(String(localized: "가사 응답 형식이 예상과 다릅니다."))
        }
    }

    private static let offlineCodes: Set<URLError.Code> = [
        .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed,
        .internationalRoamingOff, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed,
    ]

    /// Fraction of lyric lines written in Japanese.
    ///
    /// A ratio rather than a contains-check, because translated lyric sheets
    /// on lrclib keep the original credit header — "作词 : 米津玄師" — above a
    /// body that is entirely Vietnamese or English. Any test that only asks
    /// "is there Japanese anywhere" passes those, and the app ends up showing
    /// a translation instead of the words the user is trying to learn.
    ///
    /// Kana specifically: kanji alone would also match Chinese credits.
    ///
    /// Split on `isNewline` rather than the literal "\n": lrclib serves CRLF
    /// for some submissions, and Swift treats "\r\n" as a single Character
    /// that compares equal to neither "\r" nor "\n" — so a literal split
    /// collapses a CRLF document into one line and every check downstream
    /// silently sees a single blob.
    static func japaneseRatio(_ lrc: String) -> Double {
        var total = 0
        var japanese = 0

        for rawLine in lrc.split(whereSeparator: \.isNewline) {
            // Drop LRC timestamps and metadata tags before judging the text.
            let text = rawLine
                .replacing(/\[[^\]]*\]/, with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            total += 1
            if text.unicodeScalars.contains(where: { (0x3040...0x30FF).contains($0.value) }) {
                japanese += 1
            }
        }

        guard total > 0 else { return 0 }
        return Double(japanese) / Double(total)
    }

    /// Songs half in English sit just above it (ONE OK ROCK's 「Rock, Scissors,
    /// Paper」 is 0.45), romaji sheets and translations well below.
    private static let japaneseThreshold = 0.4

    static func isJapanese(_ lrc: String) -> Bool {
        japaneseRatio(lrc) >= japaneseThreshold
    }

    private static func lyrics(from record: Record, asPlain: Bool = false) throws -> Lyrics {
        if record.instrumental == true { throw Failure.instrumental }
        if let synced = record.syncedLyrics, !synced.isEmpty {
            // Timed for another edit: the words without the times.
            return asPlain ? LRCParser.parsePlain(LRCParser.parse(synced).lines.map(\.text).joined(separator: "\n")) : LRCParser.parse(synced)
        }
        if let plain = record.plainLyrics, !plain.isEmpty {
            return LRCParser.parsePlain(plain)
        }
        throw Failure.notFound
    }

    /// How far a record's length may sit from the catalog's before its timings
    /// stop landing on the right lines.
    static let durationTolerance: TimeInterval = 10

    /// The record to show as this release's lyrics, or nil when none will do.
    ///
    /// Only Japanese sheets are considered. The language check is not optional:
    /// lrclib is full of user-submitted translations, and a search for a J-pop
    /// song routinely ranks a Vietnamese or English rendering above the
    /// original. For a Japanese study app a translated lyric sheet is worse than
    /// none at all.
    ///
    /// And only sheets whose length fits this release, or whose length cannot be
    /// compared. A synced sheet written for a different edit highlights the
    /// wrong line for the whole song, which is worse than lyrics that simply do
    /// not follow along — it looks right and is not.
    ///
    /// Nil is an answer, not a failure. This used to fall back to whatever was
    /// left — the translation, the other edit's timings — so it never returned
    /// nil, and everything the caller does when nothing fits (the next
    /// spelling, the other edit's words as plain text) never ran.
    static func best(from records: [Record], duration: TimeInterval?) -> Record? {
        let candidates = records.filter { record in
            hasLyrics(record)
                && isJapanese(record.syncedLyrics ?? record.plainLyrics ?? "")
                && fits(record, duration: duration)
        }

        return candidates.min { lhs, rhs in
            let lhsGap = Self.gap(lhs, from: duration)
            let rhsGap = Self.gap(rhs, from: duration)

            // A length known to fit beats one that could not be checked.
            let lhsFits = lhsGap <= Self.durationTolerance
            let rhsFits = rhsGap <= Self.durationTolerance
            if lhsFits != rhsFits { return lhsFits }

            let lhsSynced = lhs.syncedLyrics?.isEmpty == false
            let rhsSynced = rhs.syncedLyrics?.isEmpty == false
            if lhsSynced != rhsSynced { return lhsSynced }

            return lhsGap < rhsGap
        }
    }

    private static func hasLyrics(_ record: Record) -> Bool {
        (record.syncedLyrics?.isEmpty == false) || (record.plainLyrics?.isEmpty == false)
    }

    /// Whether a record's length is close enough to the song's, counting an
    /// unknown length on either side as close enough — there is nothing to
    /// hold against it, and refusing it would refuse every search made without
    /// a duration.
    private static func fits(_ record: Record, duration: TimeInterval?) -> Bool {
        guard let duration, duration > 0, let recorded = record.duration else { return true }
        return abs(recorded - duration) <= durationTolerance
    }

    /// The best Japanese sheet with no regard for length — for the words
    /// alone, when no record fits this release.
    static func bestRegardlessOfLength(from records: [Record]) -> Record? {
        records.first { record in
            record.instrumental != true
                && isJapanese(record.syncedLyrics ?? record.plainLyrics ?? "")
                && hasLyrics(record)
        }
    }

    /// Distance between a record's length and the song's, or infinity when
    /// either is unknown — an unknown length cannot vouch for its timings.
    private static func gap(_ record: Record, from duration: TimeInterval?) -> TimeInterval {
        guard let duration, duration > 0, let recorded = record.duration else {
            return .greatestFiniteMagnitude
        }
        return abs(recorded - duration)
    }
}

extension LRCLIBClient.Failure {
    /// True when the failure is LRCLIB's or the connection's, not the query's.
    var isServerWide: Bool {
        switch self {
        case .serverBusy, .offline: true
        default: false
        }
    }
}

private extension Result where Failure == any Error {
    /// The outcome of async work, kept rather than thrown — so the spellings
    /// tried in parallel can be read back in their order.
    init(_ body: () async throws -> Success) async {
        do {
            self = .success(try await body())
        } catch {
            self = .failure(error)
        }
    }
}
