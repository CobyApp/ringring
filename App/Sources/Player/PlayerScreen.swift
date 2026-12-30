import RingRingCore
import RingRingDesign
import RingRingMusic
import RingRingSensei
import SwiftData
import SwiftUI
// The pack download is offered from a view; see `packDownload`.
@preconcurrency import Translation

struct PlayerScreen: View {
    let track: Track

    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var context
    @State private var screen = ScreenShape()

    @State private var session: SongSession?
    @State private var artwork = ArtworkLoader()
    @State private var showsWords = false
    @State private var showsSyncOffset = false
    @State private var showsVideoLink = false
    /// Non-nil while the translation language pack is being downloaded, the one
    /// time it is needed. This is what makes sentence translations actually
    /// appear on a fresh device rather than only word meanings.
    @State private var packDownload: TranslationSession.Configuration?

    var body: some View {
        ZStack {
            (singer?.stageColor ?? IdolGroup.stageColor(hue: 0.95)).ignoresSafeArea()

            if let session, session.phase == .ready {
                VStack(spacing: 0) {
                    header(session: session)
                    if screen.isWide {
                        sideBySide(session: session)
                    } else {
                        stacked(session: session)
                    }
                }
            } else {
                PreparingView(
                    track: track,
                    artwork: artwork.image,
                    onCancel: { app.closePlayer() }
                )
            }
        }
        .readsShape(into: $screen)
        // Keyed on the track: `fullScreenCover(item:)` swaps the item in place
        // rather than dismissing and re-presenting, so picking another song
        // from the album sheet used to leave this screen showing a new title
        // over the old song's session — and never loading the new song at all.
        .task(id: track.id) {
            // The outgoing session flushes here, while the cache is still its
            // own, so its analyses are saved before the new song claims it.
            session?.cancelBulk()

            // The video is looked for now, alongside the lyrics and the
            // analysis, instead of after them.
            app.player.prefetchVideo(for: track)

            let session = SongSession(
                track: track,
                context: context,
                sensei: app.sensei,
                autoAnalysis: app.autoAnalysis.allowsAutoRun
            )
            self.session = session

            await session.prepare()

            // Backing out during preparation must leave no trace, so the song
            // is not adopted as "now playing" until it is about to be heard.
            guard !Task.isCancelled, session.phase == .ready else { return }
            app.confirmPlaying(track)

            // Only autoplays when this is a different song. Reopening a paused
            // one from the mini player should not start it again — but one
            // that failed is loaded again, and reopening it is asking to play.
            await app.player.load(
                track,
                autoplay: app.player.trackID != track.id || app.player.hasFailed
            )
        }
        .task(id: track.artworkURL) { await artwork.load(track.artworkURL) }
        // The sentence half of the reading needs a language pack. It downloads
        // once, offered here where a reader has just opened a song and wants the
        // translation — not buried in settings. Only when it is downloadable and
        // the reader has not turned sentence translation off.
        .task {
            guard PlainTranslator.offersDownloadInApp(onPad: UIDevice.current.userInterfaceIdiom == .pad),
                  PlainTranslator.shared.isEnabled,
                  await PlainTranslator.shared.availability() == .supported
            else { return }
            packDownload = PlainTranslator.configuration
        }
        .translationTask(packDownload) { translation in
            try? await translation.prepareTranslation()
            // The translator gave up before the pack arrived; tell it that
            // changed, then fill the lines this song left blank.
            await app.sensei.refreshTranslator()
            session?.analyzeAll()
            packDownload = nil
        }
        .sheet(isPresented: $showsSyncOffset) {
            if let session {
                SyncOffsetSheet(session: session, player: app.player)
                    .presentationDetents([.medium, .large])
            }
        }
        .sheet(isPresented: $showsVideoLink) {
            VideoLinkSheet(track: track, player: app.player)
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showsWords) {
            if let song = session?.song {
                SongWordsSheet(song: song)
            }
        }
        // Leaving the player stops the model. Progress is already written to
        // the song record, so reopening resumes where this left off rather than
        // grinding away invisibly after the user has moved on.
        .onDisappear { session?.cancelBulk() }
        .overlay(alignment: .top) {
            if let notice = session?.notice {
                Text(notice)
                    .font(JustTheme.Font.caption.weight(.semibold))
                    .foregroundStyle(JustTheme.Ink.primary)
                    .padding(.horizontal, JustTheme.Space.regular)
                    .padding(.vertical, JustTheme.Space.snug)
                    .background(.regularMaterial, in: .capsule)
                    .padding(.top, 64)
                    .transition(.opacity)
                    // Saving a whole song's words, or sharing lyrics, shows
                    // nothing on this screen, so it has to say so itself.
                    .task(id: notice) {
                        AccessibilityNotification.Announcement(notice).post()
                        try? await Task.sleep(for: .seconds(2.5))
                        guard !Task.isCancelled else { return }
                        withAnimation { session?.notice = nil }
                    }
            }
        }
        .tint(accent)
        .preferredColorScheme(.dark)
    }

    /// The colour of whoever is singing.
    private var accent: Color { singer?.memberColor ?? JustTheme.Kawaii.accent }

    private var singer: IdolGroup? { IdolGroup.group(forArtist: track.artist) ?? app.oshi }

    private var next: (() -> Void)? {
        app.nextTrack == nil ? nil : { app.playNext() }
    }

    // MARK: - Header

    private func header(session: SongSession) -> some View {
        HStack(spacing: JustTheme.Space.hairline) {
            Button { app.closePlayer() } label: { Self.icon("chevron.down") }
                .buttonStyle(.justIcon)
                .keyboardShortcut(.cancelAction)
                .accessibilityLabel("플레이어 닫기")

            // Side by side with room to spare, the title is under the stage.
            if !screen.isWide || screen.isShort {
                ArtworkView(image: artwork.image, cornerRadius: 0, seed: track.id)
                    .frame(width: 44, height: 44)
                    .clipShape(.rect(cornerRadius: 4))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(track.title)
                        .font(JustTheme.Font.body.weight(.semibold))
                        .foregroundStyle(JustTheme.Ink.primary)
                    Text(track.artist)
                        .font(JustTheme.Font.caption)
                        .foregroundStyle(JustTheme.Ink.secondary)
                }
                .lineLimit(1)
                .padding(.leading, JustTheme.Space.tight)
                .accessibilityElement(children: .combine)
            }

            Spacer(minLength: JustTheme.Space.tight)

            // Furigana stays a one-tap control: it is toggled constantly while
            // reading. Everything else is once-per-song and belongs in a menu.
            Button {
                session.showsFurigana.toggle()
                Haptics.tick()
            } label: {
                Self.icon("textformat.size.ja")
                    .foregroundStyle(session.showsFurigana ? AnyShapeStyle(.tint) : AnyShapeStyle(JustTheme.Ink.tertiary))
            }
            .buttonStyle(.justIcon)
            .keyboardShortcut("f", modifiers: [])
            .accessibilityLabel("후리가나")
            .accessibilityValue(session.showsFurigana ? "켜짐" : "꺼짐")

            Menu {
                Button {
                    session.analyzeAll()
                } label: {
                    Label("남은 가사 번역하기", systemImage: "character.bubble")
                }
                .disabled(session.lyrics == nil || session.isBulkAnalyzing)

                // Withheld while a preview is playing: there is no song clock
                // to line the sheet up against, so nothing could be adjusted.
                if session.lyrics?.isSynced == true, app.player.position.followsLyrics {
                    Button { showsSyncOffset = true } label: {
                        Label(
                            session.lyricsOffset == 0
                                ? "가사 싱크 조절"
                                : "가사 싱크 \(SyncOffsetSheet.label(for: session.lyricsOffset))",
                            systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right"
                        )
                    }
                }

                if session.lyrics != nil {
                    Button { session.changeLyrics() } label: {
                        Label("가사 바꾸기", systemImage: "arrow.triangle.2.circlepath")
                    }
                }

                Button { showsVideoLink = true } label: {
                    Label("영상 바꾸기", systemImage: "play.rectangle")
                }

                // With a label of its own: a bare title was the one row in the
                // menu with no icon, and sat out of line with the rest.
                Picker(selection: Binding(
                    get: { session.textSize },
                    set: { session.textSize = $0 }
                )) {
                    ForEach(LyricTextSize.allCases) { size in
                        Text(size.title).tag(size)
                    }
                } label: {
                    Label("가사 크기", systemImage: "textformat.size")
                }
                .pickerStyle(.menu)

                if session.unsavedWordCount > 0 {
                    Button {
                        let added = session.saveAllWords()
                        session.notice = String(localized: "\(added)개 담았습니다")
                        Haptics.correct()
                    } label: {
                        Label(
                            "단어 \(session.unsavedWordCount)개 모두 담기",
                            systemImage: "square.and.arrow.down"
                        )
                    }
                }

                if let song = session.song, !song.occurrences.isEmpty {
                    Button { showsWords = true } label: {
                        Label("이 곡에서 담은 단어", systemImage: "character.book.closed")
                    }
                }

                // Last, and set apart: the one item that ends something.
                Divider()
                Button(role: .destructive) {
                    app.stopPlayback()
                } label: {
                    Label("재생 종료", systemImage: "stop.fill")
                }
            } label: {
                Self.icon("ellipsis")
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .foregroundStyle(JustTheme.Ink.primary)
            .accessibilityLabel("더 보기")
        }
        .padding(.horizontal, JustTheme.Space.tight)
        // A phone on its side has no status bar to keep this off the edge.
        .padding(.top, screen.isShort ? JustTheme.Space.tight : 0)
        .padding(.bottom, JustTheme.Space.tight)
    }

    private static func icon(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 18, weight: .medium))
    }

    // MARK: - Stage

    /// Upright: the video across the top, the lyrics under it.
    private func stacked(session: SongSession) -> some View {
        VStack(spacing: 0) {
            // YouTube's player will not play below about 200pt, so the video
            // takes its height first and the lyrics get the rest. On an iPad
            // or in a tall window it stops short of half the height.
            if app.player.hasVideo {
                video
                    .frame(maxHeight: max(200, screen.fullSize.height * 0.42))
                    .layoutPriority(1)
            }
            LyricsPane(session: session, player: app.player, accent: accent)
                .readableColumn()
            // Below the lyrics, not over them: laid on top, the lines ran on
            // behind the controls.
            JustTheme.Ink.hairline.frame(height: 1)
            transport(session)
                .padding(.horizontal, JustTheme.Space.loose)
                .padding(.top, JustTheme.Space.snug)
                .readableColumn()
        }
    }

    /// On its side: the stage and the controls beside the lyrics.
    private func sideBySide(session: SongSession) -> some View {
        HStack(spacing: screen.isShort ? JustTheme.Space.regular : JustTheme.Space.section) {
            VStack(spacing: screen.isShort ? JustTheme.Space.tight : JustTheme.Space.loose) {
                stage
                transport(session)
            }
            .frame(width: stageWidth)
            .frame(maxHeight: .infinity)
            LyricsPane(session: session, player: app.player, accent: accent)
                .frame(maxWidth: JustTheme.Width.readable)
        }
        .padding(.horizontal, screen.isShort ? JustTheme.Space.tight : JustTheme.Space.loose)
        .frame(maxWidth: .infinity)
    }

    /// Half, up to a point; at least what makes a 16:9 video 200pt tall.
    private var stageWidth: CGFloat {
        min(max(screen.size.width * 0.48, 356), 640)
    }

    private func transport(_ session: SongSession) -> some View {
        TransportControls(
            player: app.player,
            hasLyrics: session.lyrics != nil,
            next: next,
            onAddVideo: { showsVideoLink = true }
        )
    }

    private var video: some View {
        VideoStage(player: app.player)
            .aspectRatio(16 / 9, contentMode: .fit)
    }

    private var stage: some View {
        VStack(spacing: JustTheme.Space.regular) {
            if app.player.hasVideo {
                video.layoutPriority(1)
            } else {
                ArtworkView(image: artwork.image, cornerRadius: 0, seed: track.id)
                    .aspectRatio(1, contentMode: .fit)
                    .clipShape(.rect(cornerRadius: JustTheme.Radius.artwork))
                    .frame(maxWidth: 420)
                    .accessibilityHidden(true)
            }
            if !screen.isShort { songTitle }
        }
    }

    private var songTitle: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(track.title)
                .font(JustTheme.Font.title)
                .foregroundStyle(JustTheme.Ink.primary)
                .lineLimit(2)
            Text(track.artist)
                .font(JustTheme.Font.body)
                .foregroundStyle(JustTheme.Ink.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Transport

private struct TransportControls: View {
    @Bindable var player: MusicPlayerController
    let hasLyrics: Bool
    /// Nil on the last song of the list.
    let next: (() -> Void)?
    let onAddVideo: () -> Void
    @State private var scrubbing: Double?

    private var clipReason: LocalizedStringKey {
        switch (player.videoStalled, hasLyrics) {
        case (true, true): "영상이 열리지 않아 30초 미리듣기로 재생합니다. 가사는 따라가지 않아요."
        case (true, false): "영상이 열리지 않아 30초 미리듣기로 재생합니다."
        case (false, true): "영상을 찾지 못해 30초 미리듣기로 재생합니다. 가사는 따라가지 않아요."
        case (false, false): "영상을 찾지 못해 30초 미리듣기로 재생합니다."
        }
    }

    var body: some View {
        VStack(spacing: JustTheme.Space.hairline) {
            if case .failed(let message) = player.status {
                Text(message)
                    .font(JustTheme.Font.caption)
                    .foregroundStyle(JustTheme.Feedback.warning)
                    .multilineTextAlignment(.center)
                    // A truncated error tells the user nothing; let it wrap.
                    .fixedSize(horizontal: false, vertical: true)
            } else if player.isPreview {
                // Why the song is thirty seconds long, and why the lyrics sit
                // still: a clip is cut from somewhere in the middle, and the
                // catalogue does not say where.
                HStack(spacing: JustTheme.Space.snug) {
                    Text(clipReason)
                        .font(JustTheme.Font.caption)
                        .foregroundStyle(JustTheme.Ink.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button("영상 넣기", action: onAddVideo)
                        .font(JustTheme.Font.caption.weight(.bold))
                        .foregroundStyle(JustTheme.Kawaii.onAccent)
                        .padding(.horizontal, JustTheme.Space.regular)
                        .frame(minHeight: 44)
                        .background(.tint, in: .capsule)
                        .buttonStyle(.justPress)
                }
            }

            HStack(spacing: JustTheme.Space.tight) {
                Text((scrubbing ?? player.currentTime).clockString)
                Slider(
                    value: Binding(
                        get: { min(scrubbing ?? player.currentTime, max(player.duration, 1)) },
                        set: { scrubbing = $0 }
                    ),
                    in: 0...max(player.duration, 1),
                    onEditingChanged: { editing in
                        guard !editing, let target = scrubbing else { return }
                        player.seek(to: target)
                        scrubbing = nil
                    }
                )
                .accessibilityLabel("재생 위치")
                .accessibilityValue(player.currentTime.clockString)
                Text(player.duration.clockString)
            }
            .font(JustTheme.Font.caption.monospacedDigit())
            .foregroundStyle(JustTheme.Ink.secondary)

            HStack(spacing: 0) {
                rateMenu.frame(maxWidth: .infinity)
                button("gobackward.5", "5초 뒤로") { player.skip(by: -5) }
                    .keyboardShortcut(.leftArrow, modifiers: [])
                playButton.frame(maxWidth: .infinity)
                button("goforward.5", "5초 앞으로") { player.skip(by: 5) }
                    .keyboardShortcut(.rightArrow, modifiers: [])
                button("forward.end.fill", "다음 곡") { next?() }
                    .keyboardShortcut(.rightArrow)
                    .disabled(next == nil)
                    .opacity(next == nil ? 0.35 : 1)
            }
            .foregroundStyle(JustTheme.Ink.primary)
        }
        .padding(.bottom, JustTheme.Space.tight)
    }

    private func button(_ symbol: String, _ label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 21, weight: .medium))
                .frame(maxWidth: .infinity, minHeight: 56)
                .contentShape(.rect)
        }
        .buttonStyle(.justPress)
        .accessibilityLabel(label)
    }

    private var playButton: some View {
        Button { player.togglePlayback() } label: {
            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                .contentTransition(.symbolEffect(.replace))
                .font(.system(size: 25, weight: .bold))
                .foregroundStyle(JustTheme.Kawaii.onAccent)
                .frame(width: 60, height: 60)
                .background(.tint, in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.justPress)
        .keyboardShortcut(.space, modifiers: [])
        .accessibilityLabel(player.isPlaying ? "일시정지" : "재생")
    }

    /// Slowing a song down is how a fast line becomes one that can be heard.
    private var rateMenu: some View {
        Menu {
            Picker("재생 속도", selection: $player.rate) {
                ForEach(MusicPlayerController.rates, id: \.self) { rate in
                    Text(Self.label(for: rate)).tag(rate)
                }
            }
        } label: {
            Text(Self.label(for: player.rate))
                .font(JustTheme.Font.body.weight(.semibold).monospacedDigit())
                .foregroundStyle(player.rate == 1 ? AnyShapeStyle(JustTheme.Ink.primary) : AnyShapeStyle(.tint))
                .frame(maxWidth: .infinity, minHeight: 56)
                .contentShape(.rect)
        }
        .accessibilityLabel("재생 속도")
        .accessibilityValue(Self.label(for: player.rate))
    }

    private static func label(for rate: Double) -> String {
        rate.formatted(.number.precision(.fractionLength(0...2))) + "×"
    }
}
