import RingRingCore
import RingRingDesign
import RingRingSensei
import SwiftData
import SwiftUI

/// The practice tab: one way in per exercise type.
///
/// Separated from the word list because studying and browsing are different
/// intents — the list is for looking a word up, this is for being tested on it.
struct PracticeScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var context
    @Query private var entries: [VocabEntry]

    @State private var stats: StudyStats = .empty
    @State private var struggling = 0

    private var store: JustStore { JustStore(context: context) }

    var body: some View {
        @Bindable var app = app
        // The path lives in `AppModel` so a notification or the widget can
        // push the review cards — see `AppModel.go(to:)`.
        NavigationStack(path: $app.practicePath) {
            ZStack {
                JustBrandBackground()
                content
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: ReviewRoute.self) { _ in ReviewScreen() }
            .navigationDestination(for: QuizRoute.self) {
                QuizScreen(kind: $0.kind, scope: $0.scope)
            }
            .onAppear {
                stats = store.stats()
                struggling = store.strugglingEntries().count
            }
        }
        // A list screen, so bright. The player it opens stays dark.
        .environment(\.colorScheme, .light)
    }

    @ViewBuilder
    private var content: some View {
        if entries.isEmpty {
            JustEmptyState(
                icon: "rectangle.on.rectangle",
                title: "아직 연습할 단어가 없습니다",
                message: "가사에서 줄을 눌러 단어를 담으면 그 단어와 가사로 문제를 만듭니다.",
                actionTitle: "노래에서 단어 담기",
                action: { app.tab = .groups }
            )
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: JustTheme.Space.loose) {
                    JustScreenHeader("연습")
                    reviewPanel
                    VStack(alignment: .leading, spacing: JustTheme.Space.tight) {
                        Text("퀴즈")
                            .kawaiiFont(18, weight: .bold, relativeTo: .title3)
                            .foregroundStyle(JustTheme.Ink.primary)
                            .accessibilityAddTraits(.isHeader)
                        VStack(spacing: 0) {
                            struggleRow
                            quizRow(nil)
                            ForEach(Self.offeredKinds, id: \.self) { kind in
                                PracticeDivider()
                                quizRow(kind)
                            }
                        }
                    }
                }
                .padding(.horizontal, JustTheme.Space.regular)
                .padding(.vertical, JustTheme.Space.tight)
                .readableColumn()
            }
            .scrollIndicators(.hidden)
        }
    }

    /// Today's cards: the one thing on this tab that is asked for rather
    /// than offered, so it is the one field of colour.
    private var reviewPanel: some View {
        VStack(alignment: .leading, spacing: JustTheme.Space.regular) {
            VStack(alignment: .leading, spacing: 0) {
                if stats.dueCount > 0 {
                    Text("오늘 복습할 단어")
                        .font(JustTheme.Font.body.weight(.semibold))
                    Text(verbatim: "\(stats.dueCount)")
                        .kawaiiFont(76, weight: .heavy, relativeTo: .largeTitle)
                        .contentTransition(.numericText())
                } else {
                    Text("오늘 복습 끝")
                        .kawaiiFont(32, weight: .heavy, relativeTo: .largeTitle)
                    Text("다음 카드는 일정에 맞춰 올라옵니다")
                        .font(JustTheme.Font.body)
                }
                if stats.streak > 0 {
                    Text("\(stats.streak)일 연속 공부")
                        .font(JustTheme.Font.body.weight(.medium))
                }
            }
            .accessibilityElement(children: .combine)
            if stats.dueCount > 0 {
                Button { app.practicePath.append(ReviewRoute()) } label: {
                    Text("복습 시작")
                        .justFont(16, weight: .bold, relativeTo: .headline)
                        .foregroundStyle(.tint)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(.white, in: .capsule)
                }
                .buttonStyle(.justPress)
            }
        }
        .foregroundStyle(JustTheme.Kawaii.onAccent)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(JustTheme.Space.loose)
        .background(.tint, in: .rect(cornerRadius: JustTheme.Radius.poster))
    }

    /// Every mode this device can actually run.
    ///
    /// Dictation needs a Japanese voice. Without one the device would read a
    /// Japanese line in its own language, and no amount of listening would let
    /// the learner answer — so the row is withheld rather than offered and
    /// found broken. Same principle as the struggling row below: do not
    /// advertise a mode that cannot be used.
    private static var offeredKinds: [QuizKind] {
        QuizKind.allCases.filter { kind in
            kind != .dictation || Pronouncer.shared.canSpeakJapanese
        }
    }

    /// Offered only when there is something to struggle with, so the tab does
    /// not advertise a mode that would open empty.
    @ViewBuilder
    private var struggleRow: some View {
        if struggling > 0 {
            NavigationLink(value: QuizRoute(kind: nil, scope: .struggling)) {
                PracticeRow(
                    symbol: "arrow.trianglehead.counterclockwise",
                    title: String(localized: "틀렸던 단어"),
                    detail: String(localized: "틀린 적 있는 \(struggling)개만 골라서 냅니다")
                )
            }
            .buttonStyle(.justPress)
            PracticeDivider()
        }
    }

    private func quizRow(_ kind: QuizKind?) -> some View {
        NavigationLink(value: QuizRoute(kind: kind)) {
            PracticeRow(
                symbol: kind?.symbol ?? "shuffle",
                title: kind?.title ?? String(localized: "섞어서 풀기"),
                detail: kind?.detail ?? String(localized: "여러 유형을 섞어서 냅니다")
            )
        }
        .buttonStyle(.justPress)
    }
}

struct QuizRoute: Hashable {
    let kind: QuizKind?
    var scope: QuizScope = .all
}

/// Which words a round draws from.
enum QuizScope: Hashable {
    case all
    /// Only words with recorded lapses — see `JustStore.strugglingEntries`.
    case struggling
}

private struct PracticeDivider: View {
    var body: some View {
        Divider().overlay(JustTheme.Ink.hairline).padding(.leading, 40)
    }
}

private struct PracticeRow: View {
    let symbol: String
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(.tint)
                .frame(width: 40, alignment: .leading)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(JustTheme.Font.body.weight(.semibold))
                    .foregroundStyle(JustTheme.Ink.primary)
                Text(detail)
                    .font(JustTheme.Font.caption)
                    .foregroundStyle(JustTheme.Ink.secondary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: JustTheme.Space.tight)
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(JustTheme.Ink.tertiary)
        }
        .padding(.vertical, JustTheme.Space.snug)
        .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}
