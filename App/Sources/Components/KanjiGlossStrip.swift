import RingRingCore
import RingRingDesign
import RingRingSensei
import SwiftUI

/// The Korean sound/meaning readings of each kanji in a word. Tapping one
/// opens its page.
///
/// Sits directly under the word it explains, because the point is the moment
/// of recognition — 夢 「몽」 lands only if it is next to 夢.
struct KanjiGlossStrip: View {
    let word: String
    @State private var opened: KanjiGloss?

    private var glosses: [KanjiGloss] { KanjiKorean.shared.glosses(in: word) }

    var body: some View {
        if !glosses.isEmpty {
            // Four kanji and their readings run past a phone's width.
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(glosses) { gloss in
                        Button { opened = gloss } label: {
                            HStack(spacing: 5) {
                                Text(gloss.character)
                                    .justFont(16, weight: .medium, relativeTo: .callout)
                                    .foregroundStyle(JustTheme.Ink.primary)
                                Text(gloss.label)
                                    .font(JustTheme.Font.caption)
                                    .foregroundStyle(JustTheme.Ink.secondary)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(JustTheme.Surface.sunken, in: .rect(cornerRadius: JustTheme.Radius.chip))
                            .frame(minHeight: 44)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.justPress)
                        .accessibilityLabel("\(gloss.character), \(gloss.label)")
                        .accessibilityHint("한자 자세히 보기")
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .sheet(item: $opened) { KanjiDetailSheet(gloss: $0) }
        }
    }
}
