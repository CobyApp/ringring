import RingRingCore
import RingRingDesign
import SwiftUI

/// A song in a list — the group's songs, 「내 노래」, anywhere songs are rows.
///
/// The whole row opens the song, so nothing on it says 「open」.
struct SongRow: View {
    let track: Track
    /// Shows whose song it is, for lists that mix groups.
    var showsArtist = false
    /// Words saved from this song.
    var savedWords = 0

    var body: some View {
        HStack(spacing: JustTheme.Space.snug) {
            RowArtwork(url: track.artworkURL, seed: track.id)

            VStack(alignment: .leading, spacing: 3) {
                Text(track.title)
                    .font(JustTheme.Font.body.weight(.semibold))
                    .foregroundStyle(JustTheme.Ink.primary)
                    // Three: a 「(feat. …)」 list was being cut at two.
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                if showsArtist {
                    Text(track.artist)
                        .font(JustTheme.Font.caption)
                        .foregroundStyle(JustTheme.Ink.secondary)
                        .lineLimit(1)
                }
                if savedWords > 0 {
                    Text("담은 단어 \(savedWords)개")
                        .font(JustTheme.Font.caption)
                        .foregroundStyle(JustTheme.Ink.secondary)
                }
            }

            Spacer(minLength: JustTheme.Space.tight)

            if track.duration > 0 {
                Text(track.duration.clockString)
                    .font(JustTheme.Font.caption.monospacedDigit())
                    .foregroundStyle(JustTheme.Ink.tertiary)
            }
        }
        .padding(.vertical, JustTheme.Space.tight)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// The line between two song rows, starting where the titles do.
struct SongRowDivider: View {
    var body: some View {
        Divider()
            .overlay(JustTheme.Ink.hairline)
            .padding(.leading, 56 + JustTheme.Space.snug)
    }
}

/// A square thumbnail for a list row.
struct RowArtwork: View {
    let url: URL?
    let seed: String
    var size: CGFloat = 56
    @State private var artwork = ArtworkLoader()

    var body: some View {
        ArtworkView(image: artwork.image, seed: seed)
            .frame(width: size, height: size)
            .clipShape(.rect(cornerRadius: JustTheme.Radius.artwork))
            .task(id: url) { await artwork.load(url) }
            .accessibilityHidden(true)
    }
}
