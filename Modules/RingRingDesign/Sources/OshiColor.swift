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
}
