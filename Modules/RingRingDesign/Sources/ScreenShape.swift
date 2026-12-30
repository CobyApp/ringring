import SwiftUI

/// The room a screen has, whatever it is on: a phone either way up, an iPad, a
/// half of one, or a Mac window of any size.
///
/// Layouts are chosen from this and not from the size class, which cannot tell
/// an upright iPad from one on its side, and calls most phones on their side
/// 「compact」 like the same phone upright.
public struct ScreenShape: Equatable, Sendable {
    /// Inside the safe area.
    public var size: CGSize
    public var insets: EdgeInsets

    public init(size: CGSize = .zero, insets: EdgeInsets = EdgeInsets()) {
        self.size = size
        self.insets = insets
    }

    /// The whole window.
    public var fullSize: CGSize {
        CGSize(
            width: size.width + insets.leading + insets.trailing,
            height: size.height + insets.top + insets.bottom
        )
    }

    /// Wider than it is tall, with room for two things side by side.
    public var isWide: Bool { fullSize.width > fullSize.height && size.width >= 600 }

    /// A phone on its side: room for one thing from top to bottom.
    public var isShort: Bool { fullSize.height > 0 && fullSize.height < 500 }
}

public extension View {
    /// Keeps `shape` up to date with the room this view has. The keyboard does
    /// not count: it covers a screen, and does not turn it on its side.
    func readsShape(into shape: Binding<ScreenShape>) -> some View {
        background {
            Color.clear
                .onGeometryChange(for: ScreenShape.self) { proxy in
                    ScreenShape(size: proxy.size, insets: proxy.safeAreaInsets)
                } action: { shape.wrappedValue = $0 }
                .ignoresSafeArea(.keyboard)
        }
    }
}
