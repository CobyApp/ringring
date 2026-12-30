import RingRingCore
import RingRingDesign
import RingRingMusic
import SwiftUI

/// Gives a song the video the reader wants: found on YouTube, its link pasted
/// here. For a song the app found no video for, and for one it found the
/// wrong one for.
struct VideoLinkSheet: View {
    let track: Track
    let player: MusicPlayerController

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var link = ""
    @State private var isChecking = false
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: JustTheme.Space.loose) {
                    Text("YouTube에서 영상을 찾아 공유 버튼으로 링크를 복사한 뒤, 여기에 붙여넣으세요. 다음부터 이 영상으로 재생합니다.")
                        .font(JustTheme.Font.body)
                        .foregroundStyle(JustTheme.Ink.secondary)

                    Button { openURL(VideoLink.searchPage(for: track)) } label: {
                        Label("YouTube에서 찾기", systemImage: "magnifyingglass")
                            .font(JustTheme.Font.body.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 50)
                    }
                    .buttonStyle(.bordered)

                    HStack(spacing: JustTheme.Space.snug) {
                        TextField("YouTube 링크", text: $link)
                            .font(JustTheme.Font.body)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.done)
                            .onSubmit(use)
                            .onChange(of: link) { problem = nil }
                            .padding(.horizontal, JustTheme.Space.regular)
                            .frame(minHeight: 50)
                            .background(JustTheme.Ink.hairline, in: .rect(cornerRadius: 12))
                        PasteButton(payloadType: String.self) { pasted in
                            // Not on the main actor when it is called.
                            Task { @MainActor in
                                link = pasted.first ?? ""
                                use()
                            }
                        }
                        .labelStyle(.iconOnly)
                        .buttonBorderShape(.roundedRectangle(radius: 12))
                    }

                    if let problem {
                        Text(problem)
                            .font(JustTheme.Font.caption)
                            .foregroundStyle(JustTheme.Feedback.error)
                    }

                    if player.hasChosenVideo(for: track) {
                        Button("앱이 찾은 영상으로 되돌리기") {
                            Task { await player.forgetChosenVideo(for: track) }
                            dismiss()
                        }
                        .font(JustTheme.Font.body.weight(.semibold))
                        .frame(minHeight: 44)
                    }
                }
                .padding(JustTheme.Space.regular)
            }
            .background(JustTheme.Surface.base)
            .navigationTitle("영상 바꾸기")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("닫기") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("재생", action: use)
                        .disabled(link.isEmpty || isChecking)
                }
            }
        }
    }

    private func use() {
        guard !link.isEmpty, !isChecking else { return }
        isChecking = true
        problem = nil
        Task {
            defer { isChecking = false }
            do {
                try await player.useVideo(link: link, for: track)
                Haptics.correct()
                dismiss()
            } catch let failure as VideoLink.Failure {
                problem = failure.localizedDescription
            } catch {
                problem = String(localized: "인터넷 연결을 확인한 뒤 다시 시도해 주세요.")
            }
        }
    }
}
