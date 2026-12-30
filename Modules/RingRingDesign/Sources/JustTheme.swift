import SwiftUI
import UIKit

/// The look of the app: a J-pop tour poster.
///
/// Big artist photographs, one flat field of the favourite group's colour with
/// a heavy name set in white on it, and plain white everywhere else — so the
/// colour is loud where it appears and out of the way where there is reading
/// to do. In the player the line being sung turns that colour, as in karaoke.
public enum JustTheme {
    /// Ink and accent on the bright screens; the accent brightens by itself
    /// on the dark player.
    public enum Kawaii {
        public static let ink = Color(red: 0.133, green: 0.114, blue: 0.208)
        public static let inkSoft = Color(red: 0.42, green: 0.396, blue: 0.502)
        /// The app's own pink, for a reader who has not picked a favourite.
        /// Deep enough on paper to carry white text at 4.5:1.
        public static let accent = adaptive(
            dark: Color(red: 1.0, green: 0.50, blue: 0.65),
            light: Color(red: 0.82, green: 0.18, blue: 0.40))
        /// Information that is neither an action nor a warning.
        public static let indigo = adaptive(
            dark: Color(red: 0.66, green: 0.64, blue: 1.0),
            light: Color(red: 0.373, green: 0.357, blue: 0.769))
        /// Text on an accent fill: white on the deep one, ink on the bright one.
        public static let onAccent = adaptive(dark: ink, light: .white)
    }

    /// Functional colours have one job each. The accent remains the only action
    /// colour; these appear only as feedback, so a coloured control always
    /// means the same thing throughout the app.
    public enum Feedback {
        public static let success = adaptive(dark: Color(red: 0.42, green: 0.82, blue: 0.62), light: Color(red: 0.09, green: 0.48, blue: 0.33))
        public static let warning = adaptive(dark: Color(red: 0.98, green: 0.70, blue: 0.38), light: Color(red: 0.68, green: 0.36, blue: 0.04))
        public static let error = adaptive(dark: Color(red: 1.0, green: 0.52, blue: 0.54), light: Color(red: 0.76, green: 0.17, blue: 0.24))
        public static let info = Kawaii.indigo
    }

    /// Text colours that follow the colour scheme.
    ///
    /// The app has two grounds now — bright lists and a dark player — and the
    /// same components sit on both. Fixed white ink was right when everything
    /// was dark; on the bright screens it vanished. Resolving per scheme means
    /// a screen goes bright with one `.environment(\.colorScheme, .light)` and
    /// every label on it follows, instead of dozens of colour edits per screen.
    public enum Ink {
        public static let primary = adaptive(
            dark: .white, light: Kawaii.ink)
        public static let secondary = adaptive(
            dark: .white.opacity(0.72), light: Kawaii.ink.opacity(0.70))
        public static let tertiary = adaptive(
            dark: .white.opacity(0.55), light: Kawaii.ink.opacity(0.58))
        public static let hairline = adaptive(
            dark: .white.opacity(0.12), light: Kawaii.ink.opacity(0.10))
    }

    /// One colour for each scheme, resolved where the view is drawn.
    static func adaptive(dark: Color, light: Color) -> Color {
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(dark) : UIColor(light)
        })
    }

    public enum Surface {
        /// Near-black under the player; white under the lists.
        public static let base = adaptive(
            dark: Color(red: 0.04, green: 0.04, blue: 0.05),
            light: .white)
        public static let raised = adaptive(dark: .white.opacity(0.07), light: .white)
        public static let sunken = adaptive(dark: .black.opacity(0.28), light: Kawaii.ink.opacity(0.05))
        public static let panel = adaptive(dark: .white.opacity(0.08), light: .white)
        public static let border = adaptive(dark: .white.opacity(0.10), light: Kawaii.ink.opacity(0.09))
    }

    public enum Radius {
        public static let card: CGFloat = 16
        public static let chip: CGFloat = 8
        public static let artwork: CGFloat = 10
        /// Posters and the fields of colour.
        public static let poster: CGFloat = 22
    }

    public enum Space {
        public static let hairline: CGFloat = 4
        public static let tight: CGFloat = 8
        public static let snug: CGFloat = 12
        public static let regular: CGFloat = 16
        public static let loose: CGFloat = 24
        public static let section: CGFloat = 32
    }

    /// Content caps for wide displays, so screens do not stretch edge-to-edge on
    /// iPad and Mac. Below these the frames are inert, so a phone is untouched.
    public enum Width {
        /// A comfortable reading measure for list and detail screens.
        public static let readable: CGFloat = 760
        /// A wider cap for card grids, so a big window shows a few more columns
        /// without the grid running the whole width of a monitor.
        public static let grid: CGFloat = 1040
    }

    /// Every entry follows Dynamic Type, live — see `JustFontStyle`. They are
    /// descriptions, not `Font`s: `.font(_:)` resolves the size where the text
    /// is drawn, so a change in the text-size setting reaches it at once.
    public enum Font {
        /// The lyric line being studied. Large, low contrast between kanji and
        /// kana, generous line height — this is what the eye lives on.
        ///
        /// One size and weight for every line, sung or not: a line that grew
        /// when its turn came wrapped differently and pushed the rest about.
        public static var lyric: JustFontStyle { .just(22, weight: .medium, relativeTo: .title3) }
        public static var ruby: JustFontStyle { .just(10, weight: .medium, relativeTo: .caption2) }
        public static var translation: JustFontStyle { .just(15, relativeTo: .subheadline) }
        public static var title: JustFontStyle { .kawaii(22, weight: .bold, relativeTo: .title2) }
        public static var sectionTitle: JustFontStyle { .kawaii(13, weight: .bold, relativeTo: .caption1) }
        public static var body: JustFontStyle { .just(15, relativeTo: .subheadline) }
        public static var caption: JustFontStyle { .just(12, weight: .medium, relativeTo: .caption1) }
        public static var japanese: JustFontStyle { .just(19, weight: .medium, relativeTo: .body) }
    }
}

public extension View {
    /// Caps the content's width and centres it, so a screen keeps a comfortable
    /// measure on iPad and Mac instead of stretching across the whole window. On
    /// a phone the width is already under the cap, so this does nothing.
    func readableColumn(_ maxWidth: CGFloat = JustTheme.Width.readable) -> some View {
        frame(maxWidth: maxWidth).frame(maxWidth: .infinity)
    }

    /// The standard raised container: paper with a hairline edge.
    func justCard(cornerRadius: CGFloat = JustTheme.Radius.card) -> some View {
        padding(JustTheme.Space.regular)
            .modifier(JustCardSurface(cornerRadius: cornerRadius))
    }

    /// `justCard`'s surface without its padding, for rows and panels that
    /// lay out their own insets.
    func justSurface(cornerRadius: CGFloat = JustTheme.Radius.card) -> some View {
        modifier(JustCardSurface(cornerRadius: cornerRadius))
    }

    /// The small label over a group of rows.
    func justSectionHeader() -> some View {
        font(JustTheme.Font.sectionTitle)
            .foregroundStyle(JustTheme.Ink.secondary)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct JustCardSurface: ViewModifier {
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        content
            .background(JustTheme.Surface.panel, in: .rect(cornerRadius: cornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(JustTheme.Surface.border, lineWidth: 1)
            }
    }
}

/// The one filled button in the app, in the accent — the favourite group's
/// colour once there is one.
public struct JustPrimaryButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        PrimaryLabel(configuration: configuration)
    }

    private struct PrimaryLabel: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .justFont(16, weight: .semibold, relativeTo: .headline)
                .foregroundStyle(JustTheme.Kawaii.onAccent)
                .padding(.vertical, 13)
                .padding(.horizontal, 24)
                .frame(minHeight: 48)
                .background(.tint, in: .capsule)
                .contentShape(.capsule)
                .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
                .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
        }
    }
}

/// The shared ground of the bright screens.
public struct JustBrandBackground: View {
    public init() {}

    public var body: some View {
        JustTheme.Surface.base.ignoresSafeArea()
    }
}

/// The title of a top-level screen, with room on the right for its controls.
public struct JustScreenHeader<Trailing: View>: View {
    private let title: LocalizedStringKey
    private let trailing: Trailing

    public init(_ title: LocalizedStringKey, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.trailing = trailing()
    }

    public var body: some View {
        HStack(spacing: JustTheme.Space.tight) {
            Text(title)
                .kawaiiFont(34, weight: .black, relativeTo: .largeTitle)
                .foregroundStyle(JustTheme.Ink.primary)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            trailing
        }
        .frame(minHeight: 44)
    }
}

public extension JustScreenHeader where Trailing == EmptyView {
    init(_ title: LocalizedStringKey) { self.init(title) { EmptyView() } }
}

/// A semantic icon container used by rows, setup states and exercise cards.
public struct JustIconBadge: View {
    private let symbol: String
    private let tint: Color
    private let size: CGFloat

    public init(_ symbol: String, tint: Color = JustTheme.Kawaii.accent, size: CGFloat = 44) {
        self.symbol = symbol
        self.tint = tint
        self.size = size
    }

    public var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.4, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(tint.opacity(0.12), in: .circle)
            .accessibilityHidden(true)
    }
}

/// Compact progress treatment shared by review and quizzes.
public struct JustProgressHeader: View {
    private let current: Int
    private let total: Int

    public init(current: Int, total: Int) {
        self.current = current
        self.total = max(total, 1)
    }

    /// Cards finished, not the one on screen: the first card of one read
    /// 「100%」 before it had been answered.
    private var done: Int { min(max(current - 1, 0), total) }

    public var body: some View {
        VStack(spacing: 6) {
            HStack {
                Text("\(current) / \(total)")
                    .font(JustTheme.Font.caption.monospacedDigit())
                    .foregroundStyle(JustTheme.Ink.secondary)
                    .contentTransition(.numericText(value: Double(current)))
                Spacer()
                Text("\(Int((Double(done) / Double(total) * 100).rounded()))%")
                    .font(JustTheme.Font.caption.monospacedDigit())
                    .foregroundStyle(JustTheme.Ink.tertiary)
                    .contentTransition(.numericText(value: Double(done)))
            }
            .animation(.snappy, value: current)
            ProgressView(value: Double(done), total: Double(total))
                .accessibilityHidden(true)
        }
    }
}

/// One-line instruction used inside an active task such as lyrics or review.
public struct JustActionHint: View {
    private let symbol: String
    private let text: LocalizedStringKey
    @Environment(\.guideIsDismissible) private var isDismissible

    public init(_ text: LocalizedStringKey, symbol: String = "hand.tap.fill") {
        self.symbol = symbol
        self.text = text
    }

    public var body: some View {
        Label(text, systemImage: symbol)
            .font(JustTheme.Font.caption)
            .foregroundStyle(JustTheme.Ink.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.leading, JustTheme.Space.snug)
            // Room for the ✕ that `dismissibleGuide` lays over the corner.
            .padding(.trailing, isDismissible ? 40 : JustTheme.Space.snug)
            .padding(.vertical, JustTheme.Space.tight)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(JustTheme.Surface.sunken, in: .rect(cornerRadius: JustTheme.Radius.chip))
    }
}

public extension ButtonStyle where Self == JustPrimaryButtonStyle {
    static var justPrimary: JustPrimaryButtonStyle { JustPrimaryButtonStyle() }
}

/// The bordered button, for actions that are real but not the main one on the
/// screen — "모두 저장", "중지", "다시 확인".
///
/// These were bare tinted text at caption size, which is the same treatment the
/// app gives passive labels. An outline is the cheapest way to say "this is a
/// control" without competing with the filled button.
public struct JustSecondaryButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(JustTheme.Font.caption.weight(.semibold))
            .foregroundStyle(JustTheme.Ink.primary)
            .padding(.vertical, 8)
            .padding(.horizontal, 14)
            .background(JustTheme.Surface.panel, in: .capsule)
            .overlay { Capsule().strokeBorder(JustTheme.Ink.hairline, lineWidth: 1) }
            // The outline is smaller than a comfortable target; the touch is not.
            .frame(minHeight: JustIconButtonStyle.minimumTapTarget)
            .contentShape(.rect)
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

public extension ButtonStyle where Self == JustSecondaryButtonStyle {
    static var justSecondary: JustSecondaryButtonStyle { JustSecondaryButtonStyle() }
}

/// The icon-only control: a transport button, a dismiss, a toggle.
///
/// Guarantees the tap target and answers a press. It deliberately paints **no**
/// surface of its own.
///
/// Every icon control in this app already sits somewhere that frames it — the
/// mini player's material capsule, a sheet, or its own circle whose fill carries
/// state (the furigana toggle, the save button's green). Adding a grey disc
/// inside those made the mini player muddy and gave "종료" the same weight as
/// "재생". What they all actually shared was size: 30–34pt against a 44pt
/// minimum. Whether an icon needs a background is the container's business, not
/// this style's.
public struct JustIconButtonStyle: ButtonStyle {
    /// Apple's minimum comfortable target. Not a design preference.
    public static let minimumTapTarget: CGFloat = 44

    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(
                minWidth: Self.minimumTapTarget,
                minHeight: Self.minimumTapTarget
            )
            // The whole target reacts, not just the glyph inside it.
            .contentShape(.rect)
            .opacity(configuration.isPressed ? 0.55 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

public extension ButtonStyle where Self == JustIconButtonStyle {
    static var justIcon: JustIconButtonStyle { JustIconButtonStyle() }
}

/// A small pill used for JLPT levels and parts of speech.
public struct JustChip: View {
    private let text: String
    private let tint: Color

    public init(_ text: String, tint: Color = JustTheme.Ink.secondary) {
        self.text = text
        self.tint = tint
    }

    public var body: some View {
        Text(text)
            .font(JustTheme.Font.caption)
            // The tint is the ground, never the text: the easy levels' greens
            // and yellows are unreadable as letters on white.
            .foregroundStyle(JustTheme.Ink.primary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(tint.opacity(0.22), in: .rect(cornerRadius: 5))
    }
}

public extension View {
    /// Section heading on the bright screens.
    func justSectionTitle() -> some View {
        kawaiiFont(24, weight: .black, relativeTo: .title2)
            .foregroundStyle(JustTheme.Ink.primary)
            .accessibilityAddTraits(.isHeader)
            .padding(.horizontal, JustTheme.Space.regular)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
