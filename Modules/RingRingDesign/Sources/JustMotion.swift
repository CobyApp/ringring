import RingRingCore
import SwiftUI

/// The app's few movements. Each answers something the reader did — a press,
/// a wrong answer, a finished session — and nothing moves on its own.

// MARK: - Press

/// A card or a row that gives slightly under the finger.
public struct JustPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.7 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
            // For a pointer, on the Mac and an iPad with a trackpad.
            .hoverEffect(.highlight)
    }
}

public extension ButtonStyle where Self == JustPressStyle {
    static var justPress: JustPressStyle { JustPressStyle() }
}

// MARK: - Celebration

/// Paper confetti in a few quiet colours, thrown once. For the two moments
/// worth it: a session finished, and a favourite picked.
public struct CelebrationBurst: View {
    private let trigger: Int
    private let count: Int
    private let spread: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bursts: [Int] = []

    /// - Parameters:
    ///   - trigger: a burst fires whenever this changes.
    ///   - count: pieces per burst.
    ///   - spread: how far the pieces fly, in points.
    public init(trigger: Int, count: Int = 12, spread: CGFloat = 70) {
        self.trigger = trigger
        self.count = count
        self.spread = spread
    }

    public var body: some View {
        ZStack {
            ForEach(bursts, id: \.self) { seed in
                BurstPieces(seed: UInt64(truncatingIfNeeded: seed), count: count, spread: spread)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: trigger) {
            guard !reduceMotion else { return }
            let seed = Int.random(in: 1...Int.max)
            bursts.append(seed)
            Task {
                try? await Task.sleep(for: .seconds(1.1))
                bursts.removeAll { $0 == seed }
            }
        }
    }
}

public extension View {
    /// Throws confetti out of the view whenever `trigger` changes.
    func celebrate(trigger: Int, count: Int = 12, spread: CGFloat = 70) -> some View {
        overlay { CelebrationBurst(trigger: trigger, count: count, spread: spread) }
    }
}

private struct BurstPieces: View {
    let seed: UInt64
    let count: Int
    let spread: CGFloat
    @State private var progress: Double = 0

    var body: some View {
        BurstFrame(progress: progress, pieces: Self.pieces(seed: seed, count: count, spread: spread))
            .onAppear {
                withAnimation(.easeOut(duration: 0.95)) { progress = 1 }
            }
    }

    struct Piece {
        let angle: Double
        let distance: CGFloat
        let size: CGFloat
        let spin: Double
        let colour: Color
    }

    static func pieces(seed: UInt64, count: Int, spread: CGFloat) -> [Piece] {
        var random = SeededRandom(seed: seed)
        let colours: [Color] = [
            JustTheme.Kawaii.accent, JustTheme.Kawaii.indigo,
            JLPTLevel.n3.tint, JLPTLevel.n5.tint,
        ]
        return (0..<count).map { index in
            // Spread evenly round the circle, then jittered, so no burst has
            // a gap on one side.
            let base = Double(index) / Double(count) * .pi * 2
            return Piece(
                angle: base + Double(random.next() - 0.5) * 0.6,
                distance: spread * (0.55 + random.next() * 0.6),
                size: 7 + random.next() * 8,
                spin: Double(random.next() - 0.5) * 540,
                colour: colours[index % colours.count]
            )
        }
    }
}

/// One frame of a burst. Animatable, so the arc — out, then dropping under a
/// little gravity — is computed per frame rather than tweened as a line.
private struct BurstFrame: View, @MainActor Animatable {
    var progress: Double
    let pieces: [BurstPieces.Piece]

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        ZStack {
            ForEach(Array(pieces.enumerated()), id: \.offset) { _, piece in
                let travel = CGFloat(progress)
                let x = CGFloat(cos(piece.angle)) * piece.distance * travel
                let y = CGFloat(sin(piece.angle)) * piece.distance * travel + 26 * travel * travel
                Rectangle()
                    .fill(piece.colour)
                    .frame(width: piece.size * 0.55, height: piece.size)
                .rotationEffect(.degrees(piece.spin * progress))
                .scaleEffect(progress < 0.15 ? progress / 0.15 : 1 - (progress - 0.15) * 0.6)
                .offset(x: x, y: y)
                .opacity(progress < 0.6 ? 1 : (1 - progress) / 0.4)
            }
        }
    }
}

/// A tiny deterministic generator; `SystemRandomNumberGenerator` would move
/// the glitter on every redraw.
struct SeededRandom {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    /// A value in 0..<1.
    mutating func next() -> CGFloat {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return CGFloat(state >> 33) / CGFloat(UInt64(1) << 31)
    }
}

// MARK: - Shake

/// Side to side, the way a head shakes "no".
struct JustShake: GeometryEffect {
    var travel: CGFloat
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        // Three shakes that die down over the run.
        let damping = 1 - (animatableData - animatableData.rounded(.down))
        let x = travel * damping * sin(animatableData * .pi * 6)
        return ProjectionTransform(CGAffineTransform(translationX: x, y: 0))
    }
}

private struct JustShakeModifier: ViewModifier {
    let trigger: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .modifier(JustShake(travel: reduceMotion ? 0 : 9, animatableData: CGFloat(trigger)))
            .animation(.linear(duration: 0.45), value: trigger)
    }
}

public extension View {
    /// Shakes the view whenever `trigger` changes.
    func justShake(trigger: Int) -> some View {
        modifier(JustShakeModifier(trigger: trigger))
    }
}
