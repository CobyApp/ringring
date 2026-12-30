import RingRingCore
import SwiftUI
import WidgetKit

/// The home screen widget: how many cards are waiting, and one word to look at.
///
/// Reads a snapshot the app publishes rather than the app's database — see
/// `WidgetSnapshot`. A missing file means the app has not run since install, so
/// the placeholder stands in rather than showing zeroes as if they were real.
struct RingRingWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

struct RingRingWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> RingRingWidgetEntry {
        RingRingWidgetEntry(date: .now, snapshot: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (RingRingWidgetEntry) -> Void) {
        completion(RingRingWidgetEntry(date: .now, snapshot: WidgetStore.read() ?? .placeholder))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<RingRingWidgetEntry>) -> Void) {
        let snapshot = WidgetStore.read() ?? .placeholder
        let now = Date.now
        // One entry per moment the numbers change — each card coming due, and
        // the midnights where the streak can lapse — worked out from the
        // schedule the snapshot carries, so the counts stay right while the
        // app is closed. The app reloads the timeline whenever it writes a
        // new snapshot; `.atEnd` covers the stretch after the last entry.
        let dates = [now] + snapshot.timelineDates(after: now)
        let entries = dates.map { RingRingWidgetEntry(date: $0, snapshot: snapshot) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

struct RingRingWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: RingRingWidgetEntry

    private var dueCount: Int { entry.snapshot.dueCount(at: entry.date) }
    private var streak: Int { entry.snapshot.streak(at: entry.date) }

    var body: some View {
        switch family {
        case .systemSmall:
            small
        default:
            medium
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Spacer(minLength: 6)
            wordOrHint(lemmaSize: 28, showsSong: false)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var medium: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 3) {
                header
                Spacer(minLength: 0)
                if let oshi = entry.snapshot.oshi {
                    Text(oshi.name).fontWeight(.bold).lineLimit(1)
                }
                Text("\(streak)일 연속")
                Text("\(entry.snapshot.totalWords)개 모음")
            }
            .font(.system(.caption, weight: .medium))
            .frame(maxWidth: 110, alignment: .leading)

            VStack { Spacer(minLength: 0); wordOrHint(lemmaSize: 34, showsSong: true) }
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var header: some View {
        Text(dueCount > 0 ? "복습 \(dueCount)개" : "오늘 복습 완료")
            .font(.system(.subheadline, weight: .bold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }

    @ViewBuilder
    private func wordOrHint(lemmaSize: CGFloat, showsSong: Bool) -> some View {
        if let word = entry.snapshot.word {
            VStack(alignment: .leading, spacing: 1) {
                if word.reading != word.lemma {
                    Text(word.reading)
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(1)
                }
                Text(word.lemma)
                    .font(.system(size: lemmaSize, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(word.meaningKo)
                    .font(.system(.caption, weight: .medium))
                    .lineLimit(showsSong ? 2 : 1)
                if showsSong, let song = word.songLabel {
                    Text(song)
                        .font(.system(size: 10))
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Text("가사에서 단어를 담아 보세요")
                .font(.system(.caption, weight: .medium))
        }
    }
}

/// The app's colours, repeated here: the widget links RingRingCore only, and
/// the design module brings UIKit and far more than four colours need.
enum WidgetStyle {
    static let pink = Color(red: 0.82, green: 0.18, blue: 0.40)

    /// Same rule as `IdolGroup.memberColor` in the app.
    static func memberColor(hue: Double) -> Color {
        Color(hue: hue, saturation: MemberTone.saturation, brightness: MemberTone.brightness(hue: hue))
    }
}

struct RingRingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "RingRingWidget", provider: RingRingWidgetProvider()) { entry in
            RingRingWidgetView(entry: entry)
                // Set in white on the favourite's colour, in either mode.
                .foregroundStyle(.white)
                // The app on the home screen wears the app's colour.
                .containerBackground(for: .widget) {
                    entry.snapshot.oshi.map { WidgetStyle.memberColor(hue: $0.hue) } ?? WidgetStyle.pink
                }
                // Tapping the widget lands on the cards, not on wherever the
                // app happened to be left.
                .widgetURL(URL(string: entry.snapshot.dueCount(at: entry.date) > 0 ? "ringring://review" : "ringring://words"))
        }
        .configurationDisplayName("링링")
        .description("복습할 단어 수와 오늘 볼 단어를 보여줍니다.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct RingRingWidgetBundle: WidgetBundle {
    var body: some Widget {
        RingRingWidget()
    }
}
