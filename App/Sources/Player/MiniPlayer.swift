import RingRingCore
import RingRingDesign
import RingRingMusic
import SwiftUI

/// The bar above the tab bar while a song is loaded but the player is dismissed.
///
/// Without it, leaving the player to look something up in the word list meant
/// losing the transport entirely — the song kept going with no way to pause it
/// short of reopening the full screen.
struct MiniPlayer: View {
    let track: Track

    @Environment(AppModel.self) private var app
    @State private var artwork = ArtworkLoader()

    var body: some View {
        // Siblings, not buttons inside a button: nested, VoiceOver saw one
        // element and the transport could not be reached at all.
        HStack(spacing: 0) {
            Button { app.expandPlayer() } label: {
                HStack(spacing: JustTheme.Space.snug) {
                    // Small enough to clear the accessory's rounded ends.
                    ArtworkView(image: artwork.image, cornerRadius: 0, seed: track.id)
                        .frame(width: 32, height: 32)
                        .clipShape(.rect(cornerRadius: 6))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(track.title)
                            .font(JustTheme.Font.caption.weight(.semibold))
                            .foregroundStyle(JustTheme.Ink.primary)
                        Text(track.artist)
                            .font(JustTheme.Font.caption)
                            .foregroundStyle(JustTheme.Ink.secondary)
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(track.title), \(track.artist)")
            .accessibilityHint("플레이어 열기")
            .accessibilityAddTraits(.isButton)

            transport("backward.end.fill", "이전 곡") { app.playPrevious() }
                .disabled(app.previousTrack == nil)
            transport(playSymbol, playLabel, action: play)
            transport("forward.end.fill", "다음 곡") { app.playNext() }
                .disabled(app.nextTrack == nil)
        }
        // No surface of its own: `tabViewBottomAccessory` supplies the glass
        // and the shape. The inset keeps the artwork off its rounding.
        .padding(.leading, JustTheme.Space.regular)
        .padding(.trailing, JustTheme.Space.tight)
        .padding(.vertical, 2)
        .overlay(alignment: .bottom) {
            // A hairline of progress, so the bar says where in the song we are
            // without spending height on it.
            GeometryReader { geometry in
                Rectangle()
                    .fill(.tint)
                    .frame(width: geometry.size.width * fraction, height: 1.5)
            }
            .frame(height: 1.5)
            .padding(.horizontal, JustTheme.Space.loose)
            .accessibilityHidden(true)
        }
        .task(id: track.artworkURL) { await artwork.load(track.artworkURL) }
    }

    /// Clamped: a clock past the end drew the line out over the page.
    private var fraction: Double {
        guard app.player.duration > 0 else { return 0 }
        return min(max(app.player.currentTime / app.player.duration, 0), 1)
    }

    private var playSymbol: String {
        if app.player.hasVideo { return "play.rectangle.fill" }
        return app.player.isPlaying ? "pause.fill" : "play.fill"
    }

    private var playLabel: LocalizedStringKey {
        if app.player.hasVideo { return "이어서 보기" }
        return app.player.isPlaying ? "일시정지" : "재생"
    }

    private func play() {
        if app.player.trackID != track.id || app.player.hasFailed {
            // The load was abandoned (the player closed while the video was
            // still being looked up) or failed: nothing here can play. The
            // full player loads it again.
            app.expandPlayer()
        } else if app.player.hasVideo {
            // A video plays only while it is on screen, so resuming from here
            // opens the player. `play()` is held until its stage is up.
            app.expandPlayer()
            app.player.play()
        } else {
            app.player.togglePlayback()
        }
    }

    private func transport(_ symbol: String, _ label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .contentTransition(.symbolEffect(.replace))
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(JustTheme.Ink.primary)
        }
        .buttonStyle(.justIcon)
        .accessibilityLabel(label)
    }
}
