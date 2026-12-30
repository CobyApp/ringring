import SwiftUI

/// One choice in a row of filters. Selected is ink, not the accent: a filter
/// says what is being looked at, and the accent is kept for things to do.
public struct JustFilterChip: View {
    private let title: Text
    private let isSelected: Bool
    private let action: () -> Void

    public init(_ title: Text, isSelected: Bool, action: @escaping () -> Void) {
        self.title = title
        self.isSelected = isSelected
        self.action = action
    }

    public var body: some View {
        Button {
            action()
            Haptics.tick()
        } label: {
            title
                .font(JustTheme.Font.caption.weight(.semibold))
                .foregroundStyle(isSelected ? .white : JustTheme.Ink.primary)
                .padding(.horizontal, 13)
                .padding(.vertical, 8)
                .background(isSelected ? JustTheme.Kawaii.ink : JustTheme.Surface.panel, in: .capsule)
                .overlay { Capsule().strokeBorder(isSelected ? .clear : JustTheme.Ink.hairline, lineWidth: 1) }
                .frame(minHeight: JustIconButtonStyle.minimumTapTarget)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// A search field drawn in the page. The system one lives in the navigation
/// bar, and the top-level screens have none.
public struct JustSearchField: View {
    private let prompt: LocalizedStringKey
    @Binding private var text: String

    public init(_ prompt: LocalizedStringKey, text: Binding<String>) {
        self.prompt = prompt
        _text = text
    }

    public var body: some View {
        HStack(spacing: JustTheme.Space.tight) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(JustTheme.Ink.secondary)
                .accessibilityHidden(true)
            TextField(prompt, text: $text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .foregroundStyle(JustTheme.Ink.primary)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(JustTheme.Ink.tertiary)
                }
                .buttonStyle(.justIcon)
                .accessibilityLabel("검색어 지우기")
            }
        }
        .padding(.leading, JustTheme.Space.snug)
        .padding(.trailing, text.isEmpty ? JustTheme.Space.snug : 0)
        .frame(minHeight: 44)
        .background(JustTheme.Surface.panel, in: .rect(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(JustTheme.Ink.hairline, lineWidth: 1) }
    }
}
