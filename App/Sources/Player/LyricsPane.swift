import RingRingCore
import RingRingLyrics
import RingRingDesign
import RingRingMusic
import RingRingSensei
import SwiftUI

struct LyricsPane: View {
    @Bindable var session: SongSession
    let player: MusicPlayerController
    /// The strip beside the line being sung.
    let accent: Color

    @Environment(AppModel.self) private var app
    @State private var activeLine: Int?

    var body: some View {
        Group {
            switch session.lyricsState {
            case .loading:
                VStack(alignment: .leading, spacing: JustTheme.Space.regular) {
                    Text("가사를 찾는 중")
                        .font(JustTheme.Font.caption)
                        .foregroundStyle(JustTheme.Ink.tertiary)
                    SkeletonLyrics()
                    Spacer(minLength: 0)
                }
                .padding(JustTheme.Space.loose)
                .frame(maxWidth: .infinity, alignment: .leading)

            case .missing(let message):
                // Scrollable, so the card yields height to the stage instead
                // of squeezing the video to a thumbnail when it grows a paste
                // box — and so the keyboard has somewhere to push it.
                ScrollView {
                    MissingLyricsView(session: session, message: message)
                }
                .scrollDismissesKeyboard(.interactively)

            case .ready(let lyrics):
                lyricsList(lyrics)
            }
        }
        .sheet(item: Binding(
            get: { session.selectedLine.map(LineSelection.init) },
            set: { session.selectedLine = $0?.index }
        )) { selection in
            LineStudySheet(session: session, lineIndex: selection.index)
                .presentationDetents([.medium, .large])
                .presentationBackground(JustTheme.Surface.base)
        }
        .onChange(of: player.currentTime) { _, _ in
            // Only once the player is on *this* song. Between choosing a new
            // song and its load finishing, the clock still reads the previous
            // song's position — and the new lyrics lit up a line minutes in,
            // scrolled there, then jumped back to the top when the time reset.
            // That jump was the awkward focus on every song change.
            guard player.trackID == session.track.id else { return }
            let position = player.position
            if let rewind = session.loopRewindTarget(at: position) {
                player.seek(to: rewind)
                return
            }
            // nil while a preview clip is playing: its clock is not the song's,
            // so there is no line to move to. The previous highlight is left
            // alone rather than cleared — the reader put it there by tapping.
            guard let index = session.activeLine(at: position), index != activeLine else {
                return
            }
            activeLine = index
        }
    }

    private func lyricsList(_ lyrics: Lyrics) -> some View {
        // Keyed to the song. The player swaps songs in place rather than
        // re-presenting, so without this the scroll view kept the previous
        // song's offset and the new lyrics opened halfway down.
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: JustTheme.Space.hairline) {
                    if let song = session.song, !song.difficulty.isEmpty {
                        DifficultyBar(difficulty: song.difficulty, height: 4, sampled: song.studyProgress)
                            .padding(.horizontal, JustTheme.Space.regular)
                            .padding(.bottom, JustTheme.Space.tight)
                    }
                    JustActionHint("가사 한 줄을 누르면 뜻과 단어, 문법이 나옵니다.", symbol: "hand.tap")
                        .dismissibleGuide("lyrics.tap")
                        .padding(.horizontal, JustTheme.Space.regular)
                    ForEach(lyrics.lines) { line in
                        LyricRow(
                            line: line,
                            isActive: line.id == activeLine,
                            isPast: activeLine.map { line.id < $0 } ?? false,
                            showsFurigana: session.showsFurigana,
                            scale: session.textSize.scale,
                            translation: session.translation(for: line.id),
                            isLooping: session.loopingLine == line.id,
                            isAnalyzing: app.sensei.isAnalyzing(line.id),
                            accent: accent
                        )
                        .id(line.id)
                        .contentShape(.rect)
                        .hoverEffect(.highlight)
                        .onTapGesture { select(line) }
                        // One element per line, and a button. The readings
                        // over each word were read out as separate items.
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(line.text.isEmpty ? String(localized: "간주") : line.text)
                        .accessibilityValue(session.translation(for: line.id) ?? "")
                        .accessibilityAddTraits(line.id == activeLine ? [.isButton, .isSelected] : .isButton)
                        .accessibilityAction { select(line) }
                    }
                }
                .padding(.vertical, JustTheme.Space.regular)
                // Room to scroll the last line up to a readable position.
                .padding(.bottom, 96)
            }
            .scrollIndicators(.hidden)
            .clipped()
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: JustTheme.Space.tight) {
                    followBar(proxy: proxy)
                    bulkBar
                }
            }
            // A finger that has actually dragged. Programmatic scrolling reports
            // `.animating`, so reacting to any phase would have auto-follow
            // switch itself off the first time it followed anything — and
            // `.tracking` is a finger merely resting, which a tap on the padding
            // between lines also produces. Taking that as "the reader took over"
            // detached the lyrics on a stray tap, with nothing to put it back.
            .onScrollPhaseChange { _, phase in
                guard phase == .interacting else { return }
                session.followsPlayback = false
            }
            .id(session.track.id)
            .onChange(of: session.track.id) { _, _ in activeLine = nil }
            .onChange(of: activeLine) { previous, index in
                guard let index, session.followsPlayback else { return }
                // The first line of a song is placed, not travelled to. An
                // animated scroll from the top to the first highlight read as
                // the list lurching before the song had begun.
                if previous == nil {
                    proxy.scrollTo(index, anchor: .center)
                } else {
                    withAnimation(.easeInOut(duration: 0.35)) {
                        proxy.scrollTo(index, anchor: .center)
                    }
                }
            }
        }
    }

    /// The way back to the song after scrolling off to read something else.
    ///
    /// Auto-follow has to yield to a finger — being dragged back to the current
    /// line a second after looking up makes the lyrics unreadable while the song
    /// plays. But silently staying put strands the reader, so the way back is an
    /// offer rather than a timer: it waits as long as they are reading, and
    /// never moves the playhead, which is what tapping a line would do.
    @ViewBuilder
    private func followBar(proxy: ScrollViewProxy) -> some View {
        if !session.followsPlayback, let activeLine, player.position.followsLyrics {
            Button {
                session.followsPlayback = true
                withAnimation(.easeInOut(duration: 0.35)) {
                    proxy.scrollTo(activeLine, anchor: .center)
                }
                Haptics.tick()
            } label: {
                Label("현재 줄로", systemImage: "arrow.down.to.line")
                    .font(JustTheme.Font.caption.weight(.semibold))
                    .foregroundStyle(JustTheme.Ink.primary)
                    .padding(.horizontal, JustTheme.Space.snug)
                    .padding(.vertical, 7)
                    .background(.ultraThinMaterial, in: .capsule)
                    .overlay {
                        Capsule().strokeBorder(JustTheme.Ink.hairline, lineWidth: 0.5)
                    }
            }
            .buttonStyle(.plain)
            .transition(.opacity.combined(with: .scale(scale: 0.9)))
        }
    }

    /// Only present while a whole-song pass is actually running.
    ///
    /// This used to be a permanent button pinned over the lyrics — a
    /// once-per-song action occupying the bottom of the screen for the entire
    /// time the user is reading. The action moved to the player's menu; what
    /// stays is progress, which is worth interrupting the view for.
    @ViewBuilder
    private var bulkBar: some View {
        if let progress = session.bulkProgress {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: JustTheme.Space.snug) {
                    Text("해석 중")
                        .font(JustTheme.Font.caption)
                        .foregroundStyle(JustTheme.Ink.secondary)
                    Spacer()
                    Text("\(progress.done)/\(progress.total)")
                        .font(JustTheme.Font.caption.monospacedDigit())
                        .foregroundStyle(JustTheme.Ink.secondary)
                    Button("중지") { session.cancelBulk() }
                        .buttonStyle(.justSecondary)
                }
                ProgressView(value: Double(progress.done), total: Double(max(progress.total, 1)))
            }
            .padding(.horizontal, JustTheme.Space.regular)
            .padding(.bottom, JustTheme.Space.tight)
            .background(.ultraThinMaterial)
        }
    }

    private func select(_ line: LyricLine) {
        // Through the session, so the sheet's correction is applied here as
        // well — a corrected highlight with an uncorrected tap has the two
        // halves of the screen disagreeing.
        //
        // Only when the clock is the song's. A line's timestamp seeked into a
        // thirty-second preview lands wherever the clamp puts it — the clip's
        // end, for every line past the half-minute mark.
        // Moving to another line ends a loop on the old one. Left alone, the
        // loop dragged playback straight back to the line just left — the tap
        // appeared to do nothing, and the reason was invisible.
        if let looping = session.loopingLine, looping != line.id {
            session.loopingLine = nil
        }
        // And only when the player holds this song. Mid-load it still held
        // the last one, and a tap there sent that song to this line's time.
        if player.trackID == session.track.id,
           player.position.followsLyrics,
           let target = session.seekTarget(for: line.id) {
            player.seek(to: target)
        }
        // Choosing a line is choosing where the song is, so the list has no
        // reason to stay detached from it afterwards.
        session.followsPlayback = true
        activeLine = line.id
        session.selectedLine = line.id
        Task { await session.analyze(lineIndex: line.id) }
    }
}

/// Sheet identity wrapper — `Int` isn't `Identifiable`.
private struct LineSelection: Identifiable {
    let index: Int
    var id: Int { index }
}

// MARK: - Row

private struct LyricRow: View {
    let line: LyricLine
    let isActive: Bool
    /// Already sung. Dimmed a step further than the lines still to come, so
    /// the page shows where the song has been.
    let isPast: Bool
    let showsFurigana: Bool
    let scale: Double
    let translation: String?
    let isLooping: Bool
    let isAnalyzing: Bool
    let accent: Color

    /// Ruby segmentation walks the tokenizer, so it is computed once per row
    /// and only when furigana is actually on screen.
    private var segments: [RubySegment] {
        Furigana.segments(forLine: line.text)
    }

    /// One size for every line. The sung line used to grow and turn bold,
    /// which wrapped it differently and pushed every line below it.
    private var lyricFont: JustFontStyle {
        .just(25 * scale, weight: .heavy, relativeTo: .title3)
    }

    /// The whole screen is the group's colour, so the line being sung is the
    /// one in full white.
    private var color: Color { isActive ? .white : .white.opacity(0.56) }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            if line.text.isEmpty {
                Image(systemName: "music.note")
                    .font(.system(size: 15))
                    .foregroundStyle(JustTheme.Ink.tertiary)
            } else if showsFurigana {
                RubyText(
                    segments: segments,
                    font: lyricFont,
                    rubyFont: .just(10 * scale, weight: .medium, relativeTo: .caption2),
                    color: color,
                    rubyHeight: 13 * scale
                )
            } else {
                Text(line.text)
                    .font(lyricFont)
                    .foregroundStyle(color)
            }

            if isAnalyzing {
                ProgressView().controlSize(.mini)
            } else if let translation, !translation.isEmpty {
                Text(translation)
                    .font(.just(15 * scale, relativeTo: .subheadline))
                    .foregroundStyle(isActive ? accent : .white.opacity(0.56))
            }

            if isLooping {
                Label("이 줄 반복 중", systemImage: "repeat")
                    .font(JustTheme.Font.caption)
                    .foregroundStyle(accent)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, JustTheme.Space.loose)
        .padding(.vertical, 10)
        .opacity(isPast ? 0.75 : 1)
        .animation(.easeOut(duration: 0.2), value: isActive)
        .animation(.easeOut(duration: 0.2), value: isLooping)
    }
}

// MARK: - Missing lyrics

private struct MissingLyricsView: View {
    @Bindable var session: SongSession
    let message: String

    @State private var isRetrying = false
    @State private var showsPaste = false

    var body: some View {
        VStack(alignment: .leading, spacing: JustTheme.Space.regular) {
            Text(session.isChangingLyrics ? "가사 바꾸기" : "가사를 찾지 못했습니다")
                .font(JustTheme.Font.title)
                .foregroundStyle(JustTheme.Ink.primary)
            Text(message)
                .font(JustTheme.Font.body)
                .foregroundStyle(JustTheme.Ink.secondary)
                .fixedSize(horizontal: false, vertical: true)

            // A song that is in no database can still be studied if the
            // reader has the words. A sheet rather than a box here: pasting
            // wants room, and the keyboard covered the box.
            Button { showsPaste = true } label: {
                Text("가사 붙여넣기").frame(maxWidth: .infinity)
            }
            .buttonStyle(.justPrimary)

            // LRCLIB may index the song in another script or under a
            // release-specific title; correcting it here is far cheaper than
            // guessing every spelling.
            VStack(alignment: .leading, spacing: JustTheme.Space.tight) {
                Text("다른 이름으로 다시 찾기").justSectionHeader()
                field("아티스트", text: $session.searchArtist)
                field("곡 제목", text: $session.searchTitle)
                Button {
                    isRetrying = true
                    Task {
                        await session.retryLyrics()
                        isRetrying = false
                    }
                } label: {
                    Text("다시 찾기")
                }
                .buttonStyle(.justSecondary)
                .disabled(isRetrying)
            }
            .padding(.top, JustTheme.Space.tight)

            if session.isChangingLyrics {
                Button("지금 가사 그대로 쓰기") { session.keepLyrics() }
                    .buttonStyle(.justSecondary)
            }
        }
        .frame(maxWidth: 480, alignment: .leading)
        .padding(JustTheme.Space.loose)
        .sheet(isPresented: $showsPaste) { PasteLyricsSheet(session: session) }
    }

    private func field(_ title: LocalizedStringKey, text: Binding<String>) -> some View {
        TextField(title, text: text)
            .textFieldStyle(.plain)
            .autocorrectionDisabled()
            .foregroundStyle(JustTheme.Ink.primary)
            // The placeholder names it only while it is empty, and it is not.
            .accessibilityLabel(title)
            .padding(.horizontal, JustTheme.Space.snug)
            .frame(minHeight: 44)
            .background(JustTheme.Surface.panel, in: .rect(cornerRadius: JustTheme.Radius.chip))
            .overlay {
                RoundedRectangle(cornerRadius: JustTheme.Radius.chip)
                    .strokeBorder(JustTheme.Ink.hairline, lineWidth: 1)
            }
    }
}

/// Lyrics typed or pasted by the reader, for a song no database has.
private struct PasteLyricsSheet: View {
    @Bindable var session: SongSession
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    /// Off until asked for: it puts the reader's text in a public database.
    @State private var share = false
    @FocusState private var isEditing: Bool

    private var isEmpty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: JustTheme.Space.snug) {
                Text("가사를 복사해 붙여 넣으면 그 가사로 공부할 수 있어요. 「[00:12.34]」처럼 시간이 적힌 가사면 노래를 따라가고, 글만 있으면 줄을 눌러 공부합니다.")
                    .font(JustTheme.Font.caption)
                    .foregroundStyle(JustTheme.Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                TextEditor(text: $text)
                    .font(JustTheme.Font.body)
                    .focused($isEditing)
                    .scrollContentBackground(.hidden)
                    .padding(JustTheme.Space.tight)
                    .background(JustTheme.Surface.sunken, in: .rect(cornerRadius: JustTheme.Radius.chip))
                    .autocorrectionDisabled()

                Toggle(isOn: $share) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("LRCLIB에 공유").font(JustTheme.Font.caption.weight(.semibold))
                        Text("공개 가사 DB에 올려, 다음에 이 곡을 여는 사람이 자동으로 찾게 합니다.")
                            .font(JustTheme.Font.caption)
                            .foregroundStyle(JustTheme.Ink.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Button {
                    session.useLyrics(text, sharing: share)
                    dismiss()
                } label: {
                    Text(share ? "저장하고 공유하기" : "이 가사로 공부하기").frame(maxWidth: .infinity)
                }
                .buttonStyle(.justPrimary)
                .disabled(isEmpty)
            }
            .padding(JustTheme.Space.regular)
            .navigationTitle("가사 붙여넣기")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } }
            }
            .onAppear { isEditing = true }
        }
        .presentationDetents([.large])
    }
}
