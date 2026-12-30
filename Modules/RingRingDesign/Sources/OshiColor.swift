import RingRingCore
import SwiftUI

public extension IdolGroup {
    /// The group's colour: deep enough on paper to be read as text and to
    /// carry white, bright as a penlight on the dark player.
    var memberColor: Color {
        JustTheme.adaptive(
            dark: Color(hue: hue, saturation: 0.45, brightness: 1.0),
            light: Color(hue: hue, saturation: MemberTone.saturation, brightness: MemberTone.brightness(hue: hue))
        )
    }

    /// The ground of the player: the group's colour as it looks with the house
    /// lights down. Dark enough that the lines still to come, in dimmed white,
    /// can be read on it.
    var stageColor: Color { Self.stageColor(hue: hue) }

    static func stageColor(hue: Double) -> Color {
        Color(hue: hue, saturation: 0.82, brightness: MemberTone.brightness(hue: hue) * 0.62)
    }
}
