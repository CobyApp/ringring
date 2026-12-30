import Foundation

/// How bright a group's hue may be printed and still carry white text.
///
/// Shared by the app and the widget, which cannot link the design module.
/// A fixed brightness could not do it: at 0.82 a yellow, mint or cyan group's
/// button had white text on it at about 2:1.
public enum MemberTone {
    public static let saturation = 0.78
    /// WCAG AA for body text.
    public static let minimumContrast = 4.5

    /// The brightest the hue can be while white on it still reads.
    public static func brightness(hue: Double) -> Double {
        var value = 0.86
        while value > 0.2, contrastWithWhite(hue: hue, brightness: value) < minimumContrast {
            value -= 0.02
        }
        return value
    }

    public static func contrastWithWhite(hue: Double, brightness: Double) -> Double {
        let (red, green, blue) = rgb(hue: hue, saturation: saturation, brightness: brightness)
        func linear(_ channel: Double) -> Double {
            channel <= 0.03928 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        let luminance = 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        return 1.05 / (luminance + 0.05)
    }

    private static func rgb(hue: Double, saturation: Double, brightness: Double) -> (Double, Double, Double) {
        let sector = (hue - hue.rounded(.down)) * 6
        let fraction = sector - sector.rounded(.down)
        let low = brightness * (1 - saturation)
        let falling = brightness * (1 - saturation * fraction)
        let rising = brightness * (1 - saturation * (1 - fraction))
        switch Int(sector) % 6 {
        case 0: return (brightness, rising, low)
        case 1: return (falling, brightness, low)
        case 2: return (low, brightness, rising)
        case 3: return (low, falling, brightness)
        case 4: return (rising, low, brightness)
        default: return (brightness, low, falling)
        }
    }
}
