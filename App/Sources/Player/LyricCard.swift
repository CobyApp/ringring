import RingRingCore
import RingRingDesign
import RingRingSensei
import SwiftUI

/// One lyric line as a picture to post, set like a poster: the line with
/// its readings in white on the group's colour, what it means, and the song.
///
/// Fans share a line that stuck with them; a card that shows the reading and
/// the meaning is also the study note. One line only — a short quote, never
/// the lyrics.
struct LyricCard: View {
    let line: String
    let translation: String?
    let title: String
    let artist: String
    /// The group's colour, when the song is by one of the roster's groups.
    let tint: Color

    /// As large as the line allows: a short one fills the card like a title.
    private var size: CGFloat {
        switch line.count {
        case ...14: 46
        case ...26: 40
        default: 32
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            RubyText(
                segments: Furigana.segments(forLine: line),
                font: .just(size, weight: .heavy, relativeTo: .title1),
                rubyFont: .just(13, weight: .medium, relativeTo: .caption2),
                color: .white,
                rubyColor: .white,
                rubyHeight: 17
            )
            .fixedSize(horizontal: false, vertical: true)
            if let translation, !translation.isEmpty {
                Text(translation)
                    .font(.just(17, weight: .medium, relativeTo: .body))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 14, weight: .bold))
                    Text(artist).font(.system(size: 12))
                }
                .foregroundStyle(.white)
                .lineLimit(2)
                Spacer(minLength: 12)
                Text("링링")
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
            }
        }
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .frame(width: 360, height: 450)
        .background(tint)
        .clipped()
        .environment(\.colorScheme, .light)
        // A picture has one size, whatever the reader's text setting: at the
        // largest sizes the line ran off the card.
        .dynamicTypeSize(.large)
    }
}

/// The card, previewed before it is shared.
struct LyricCardSheet: View {
    let card: LyricCard

    @Environment(\.dismiss) private var dismiss
    @State private var image: Image?

    var body: some View {
        NavigationStack {
            VStack(spacing: JustTheme.Space.loose) {
                Group {
                    if let image {
                        image
                            .resizable()
                            .scaledToFit()
                            .clipShape(.rect(cornerRadius: JustTheme.Radius.artwork))
                            .shadow(color: .black.opacity(0.14), radius: 14, y: 6)
                    } else {
                        ProgressView().controlSize(.large)
                    }
                }
                .frame(maxHeight: .infinity)

                if let image {
                    ShareLink(
                        item: image,
                        preview: SharePreview("가사 카드", image: image)
                    ) {
                        Label("공유하기", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.justPrimary)
                }
            }
            .padding(JustTheme.Space.regular)
            .background(JustBrandBackground())
            .navigationTitle("가사 카드")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("닫기") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.light)
        .task { render() }
    }

    /// Drawn once, at three times the card's size: 1080×1350, the portrait
    /// shape feeds crop to least.
    private func render() {
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        if let rendered = renderer.uiImage {
            image = Image(uiImage: rendered)
        }
    }
}
