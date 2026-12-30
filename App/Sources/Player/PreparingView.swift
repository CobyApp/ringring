import RingRingCore
import RingRingDesign
import SwiftUI

/// The brief wait between choosing a song and hearing it — just the lyric
/// lookup now. The quick reading fills in behind the words once the player is
/// open, so there is no analysis to wait through here.
struct PreparingView: View {
    let track: Track
    let artwork: Image?
    let onCancel: () -> Void

    var body: some View {
        // Beside each other where there is not the height to stack them.
        ViewThatFits(in: .vertical) {
            VStack(spacing: JustTheme.Space.loose) {
                Spacer(minLength: 0)
                cover(220)
                words
                progress
                Spacer(minLength: 0)
                stop
            }
            .frame(maxWidth: 420)
            HStack(spacing: JustTheme.Space.section) {
                cover(200)
                VStack(spacing: JustTheme.Space.loose) {
                    words
                    progress
                    stop
                }
                .frame(maxWidth: 340)
            }
        }
        .padding(JustTheme.Space.section)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func cover(_ side: CGFloat) -> some View {
        ArtworkView(image: artwork, seed: track.id)
            .frame(width: side, height: side)
    }

    private var words: some View {
        VStack(spacing: 4) {
            Text(track.title)
                .font(JustTheme.Font.title)
                .foregroundStyle(JustTheme.Ink.primary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
            Text(track.artist)
                .font(JustTheme.Font.body)
                .foregroundStyle(JustTheme.Ink.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(1)
        }
    }

    private var progress: some View {
        VStack(spacing: JustTheme.Space.tight) {
            ProgressView()
            Text("가사를 찾는 중")
                .font(JustTheme.Font.caption)
                .foregroundStyle(JustTheme.Ink.secondary)
        }
    }

    private var stop: some View {
        Button("중단", action: onCancel)
            .buttonStyle(.justSecondary)
            .keyboardShortcut(.cancelAction)
    }
}
