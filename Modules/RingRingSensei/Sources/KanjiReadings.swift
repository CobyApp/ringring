import Foundation
import RingRingCore

/// How a kanji is read in Japanese, and how many strokes it takes.
public struct KanjiReading: Codable, Sendable, Hashable {
    /// 音読み, in katakana.
    public let on: [String]
    /// 訓読み, in hiragana.
    public let kun: [String]
    public let strokes: Int?
}

/// The bundled table of readings. Decoded on first use: it is only needed
/// once a reader opens a kanji.
public struct KanjiReadings: Sendable {
    public static let shared = KanjiReadings()

    private let table: [String: KanjiReading]

    public init() {
        guard
            let url = Bundle.module.url(forResource: "kanji-readings", withExtension: "json"),
            let data = try? Data(contentsOf: url),
            let decoded = try? JSONDecoder().decode([String: KanjiReading].self, from: data)
        else {
            table = [:]
            return
        }
        table = decoded
    }

    public var count: Int { table.count }

    public func reading(for character: String) -> KanjiReading? { table[character] }
}
