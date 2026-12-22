import AppKit
import SwiftUI
import YoteiCore

extension CalendarColor {
    var swiftUIColor: Color {
        Color(nsColor: nsColor)
    }

    func swiftUIColor(for style: CalendarColorStyle, colorScheme: ColorScheme) -> Color {
        adjusted(for: style, isDarkMode: colorScheme == .dark).swiftUIColor
    }

    func allDayPillBackground(
        for style: CalendarColorStyle,
        colorScheme: ColorScheme,
        isHovering: Bool
    ) -> Color {
        adjusted(for: style, isDarkMode: colorScheme == .dark).swiftUIColor
            .opacity(Self.allDayPillOpacity(for: style, colorScheme: colorScheme, isHovering: isHovering))
    }

    /// White or black, whichever has the higher WCAG contrast on the pill as drawn over the popover
    /// surface. The better of the two is at least 4.5:1 on any color.
    func allDayPillForeground(
        for style: CalendarColorStyle,
        colorScheme: ColorScheme
    ) -> Color {
        guard style != .subtle else { return .primary }
        let isDark = colorScheme == .dark
        let pill = adjusted(for: style, isDarkMode: isDark).nsColor.composited(
            alpha: Self.allDayPillOpacity(for: style, colorScheme: colorScheme, isHovering: false),
            over: YoteiPalette.surfaceColor(isDark: isDark)
        )
        return pill.contrastRatio(with: .white) >= pill.contrastRatio(with: .black) ? .white : .black
    }

    private static func allDayPillOpacity(
        for style: CalendarColorStyle,
        colorScheme: ColorScheme,
        isHovering: Bool
    ) -> Double {
        switch style {
        case .subtle:
            return isHovering ? 0.34 : 0.25
        case .balanced:
            return colorScheme == .dark
                ? (isHovering ? 0.68 : 0.56)
                : (isHovering ? 0.88 : 0.78)
        case .vibrant:
            return colorScheme == .dark
                ? (isHovering ? 0.96 : 0.86)
                : (isHovering ? 1.0 : 0.92)
        }
    }

    /// Calendar-tinted text color, legible on a pill of the same color at `pillOpacity`.
    func pillForegroundColor(for colorScheme: ColorScheme, pillOpacity: Double) -> Color {
        let isDark = colorScheme == .dark
        let pill = nsColor.composited(alpha: pillOpacity, over: YoteiPalette.surfaceColor(isDark: isDark))
        return Color(nsColor: nsColor.blended(toward: isDark ? .white : .black, untilLegibleAgainst: pill))
    }
}

/// WCAG 2 contrast math in sRGB.
extension NSColor {
    static let minimumTextContrast = 4.5

    private var wcagLuminance: Double {
        guard let color = usingColorSpace(.sRGB) else { return 0 }
        func linear(_ channel: CGFloat) -> Double {
            let value = Double(channel)
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(color.redComponent)
            + 0.7152 * linear(color.greenComponent)
            + 0.0722 * linear(color.blueComponent)
    }

    func contrastRatio(with other: NSColor) -> Double {
        let (first, second) = (wcagLuminance, other.wcagLuminance)
        return (max(first, second) + 0.05) / (min(first, second) + 0.05)
    }

    /// The opaque color produced by drawing this color at `alpha` over `background`.
    func composited(alpha: Double, over background: NSColor) -> NSColor {
        guard let top = usingColorSpace(.sRGB), let bottom = background.usingColorSpace(.sRGB) else {
            return self
        }
        return bottom.blended(withFraction: alpha, of: top) ?? self
    }

    /// Blends toward `target` in 5% steps until text contrast against `background` reaches 4.5:1.
    func blended(toward target: NSColor, untilLegibleAgainst background: NSColor) -> NSColor {
        guard let base = usingColorSpace(.sRGB), let end = target.usingColorSpace(.sRGB) else {
            return self
        }
        for fraction in stride(from: 0.0, to: 1.0, by: 0.05) {
            if let candidate = base.blended(withFraction: fraction, of: end),
               candidate.contrastRatio(with: background) >= Self.minimumTextContrast {
                return candidate
            }
        }
        return end
    }
}
