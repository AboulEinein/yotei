import AppKit
import CoreGraphics
import Foundation

/// Controls saturation and visual intensity of calendar colors across pills, dots, and icons.
public enum CalendarColorStyle: String, Codable, Hashable, Sendable, CaseIterable {
    case subtle
    case balanced
    case vibrant

    public var displayName: String {
        switch self {
        case .subtle: "Subtle"
        case .balanced: "Balanced"
        case .vibrant: "Vibrant"
        }
    }
}

/// Lightweight, `Sendable` RGB representation of a calendar color.
public struct CalendarColor: Sendable, Hashable, Codable {
    public let red: Double
    public let green: Double
    public let blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = min(max(red, 0.0), 1.0)
        self.green = min(max(green, 0.0), 1.0)
        self.blue = min(max(blue, 0.0), 1.0)
    }

    public init?(hex: String) {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
        guard cleaned.count == 6, let value = UInt64(cleaned, radix: 16) else {
            return nil
        }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }

    public init(cgColor: CGColor) {
        if let nsColor = NSColor(cgColor: cgColor) {
            self.init(nsColor: nsColor)
        } else {
            self.init(red: 0.23, green: 0.51, blue: 0.96)
        }
    }

    public init(nsColor: NSColor) {
        if let rgb = nsColor.usingColorSpace(.sRGB) {
            self.init(
                red: Double(rgb.redComponent),
                green: Double(rgb.greenComponent),
                blue: Double(rgb.blueComponent)
            )
        } else {
            self.init(red: 0.23, green: 0.51, blue: 0.96)
        }
    }

    public var hexString: String {
        let r = Int((red * 255.0).rounded())
        let g = Int((green * 255.0).rounded())
        let b = Int((blue * 255.0).rounded())
        return String(format: "#%02X%02X%02X", r, g, b)
    }

    public var nsColor: NSColor {
        NSColor(srgbRed: red, green: green, blue: blue, alpha: 1.0)
    }

    public var cgColor: CGColor {
        CGColor(srgbRed: red, green: green, blue: blue, alpha: 1.0)
    }

    /// Relative sRGB luminance in `0...1` used for automatic light/dark text contrast decisions.
    public var relativeLuminance: Double {
        0.2126 * red + 0.7152 * green + 0.0722 * blue
    }

    /// Pure, deterministic HSB vibrancy adjustment for the selected `CalendarColorStyle`.
    public func adjusted(for style: CalendarColorStyle, isDarkMode: Bool) -> CalendarColor {
        guard style != .subtle else {
            return self
        }

        let (hue, rawSaturation, rawBrightness) = Self.rgbToHSB(r: red, g: green, b: blue)
        var saturation = rawSaturation
        var brightness = rawBrightness

        switch style {
        case .subtle:
            return self
        case .balanced:
            if saturation > 0.05 {
                saturation = min(1.0, max(saturation * 1.18, 0.58))
            }
            if isDarkMode {
                brightness = min(1.0, max(brightness * 1.12, 0.78))
            } else {
                brightness = min(brightness, 0.78)
            }
        case .vibrant:
            if saturation > 0.05 {
                saturation = min(1.0, max(saturation * 1.35, 0.74))
            }
            if isDarkMode {
                brightness = min(1.0, max(brightness * 1.20, 0.88))
            } else {
                // Vivid hues stay bright enough to match Apple Calendar (orange must not turn brown);
                // pale pastels are deepened further so white pill text stays legible.
                brightness = min(brightness, rawSaturation >= 0.5 ? 0.82 : 0.72)
            }
        }

        let (r, g, b) = Self.hsbToRGB(h: hue, s: saturation, b: brightness)
        return CalendarColor(red: r, green: g, blue: b)
    }

    private static func rgbToHSB(r: Double, g: Double, b: Double) -> (h: Double, s: Double, b: Double) {
        let maxVal = max(r, max(g, b))
        let minVal = min(r, min(g, b))
        let delta = maxVal - minVal

        let brightness = maxVal
        let saturation = maxVal > 0 ? (delta / maxVal) : 0

        var hue: Double = 0
        if delta > 0 {
            if maxVal == r {
                hue = ((g - b) / delta).truncatingRemainder(dividingBy: 6.0) / 6.0
            } else if maxVal == g {
                hue = (((b - r) / delta) + 2.0) / 6.0
            } else {
                hue = (((r - g) / delta) + 4.0) / 6.0
            }
            if hue < 0 {
                hue += 1.0
            }
        }

        return (hue, saturation, brightness)
    }

    private static func hsbToRGB(h: Double, s: Double, b: Double) -> (r: Double, g: Double, b: Double) {
        let clampedH = h - floor(h)
        let clampedS = min(max(s, 0.0), 1.0)
        let clampedB = min(max(b, 0.0), 1.0)

        let c = clampedB * clampedS
        let hPrime = clampedH * 6.0
        let x = c * (1.0 - abs(hPrime.truncatingRemainder(dividingBy: 2.0) - 1.0))
        let m = clampedB - c

        let (r1, g1, b1): (Double, Double, Double)
        switch Int(floor(hPrime)) % 6 {
        case 0: (r1, g1, b1) = (c, x, 0)
        case 1: (r1, g1, b1) = (x, c, 0)
        case 2: (r1, g1, b1) = (0, c, x)
        case 3: (r1, g1, b1) = (0, x, c)
        case 4: (r1, g1, b1) = (x, 0, c)
        default: (r1, g1, b1) = (c, 0, x)
        }

        return (r1 + m, g1 + m, b1 + m)
    }

    // MARK: - Presets

    public static let blue = CalendarColor(red: 0.23, green: 0.51, blue: 0.96)
    public static let green = CalendarColor(red: 0.13, green: 0.77, blue: 0.37)
    public static let orange = CalendarColor(red: 0.98, green: 0.45, blue: 0.09)
    public static let purple = CalendarColor(red: 0.66, green: 0.33, blue: 0.97)
    public static let red = CalendarColor(red: 0.94, green: 0.27, blue: 0.27)
    public static let teal = CalendarColor(red: 0.08, green: 0.72, blue: 0.65)
    public static let pink = CalendarColor(red: 0.93, green: 0.28, blue: 0.60)
    public static let indigo = CalendarColor(red: 0.39, green: 0.40, blue: 0.95)
    public static let gray = CalendarColor(red: 0.56, green: 0.56, blue: 0.58)
}
