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
        let adjustedColor = adjusted(for: style, isDarkMode: colorScheme == .dark).swiftUIColor
        switch style {
        case .subtle:
            return adjustedColor.opacity(isHovering ? 0.34 : 0.25)
        case .balanced:
            return adjustedColor.opacity(
                colorScheme == .dark
                    ? (isHovering ? 0.68 : 0.56)
                    : (isHovering ? 0.88 : 0.78)
            )
        case .vibrant:
            return adjustedColor.opacity(
                colorScheme == .dark
                    ? (isHovering ? 0.96 : 0.86)
                    : (isHovering ? 1.0 : 0.92)
            )
        }
    }

    func allDayPillForeground(
        for style: CalendarColorStyle,
        colorScheme: ColorScheme
    ) -> Color {
        switch style {
        case .subtle:
            return .primary
        case .balanced, .vibrant:
            let adjustedColor = adjusted(for: style, isDarkMode: colorScheme == .dark)
            return adjustedColor.relativeLuminance > 0.72 ? Color.black.opacity(0.88) : .white
        }
    }

    /// Legible tinted text color for a subtle calendar-colored pill across light and dark modes.
    func pillForegroundColor(for colorScheme: ColorScheme) -> Color {
        let base = nsColor
        let adjusted: NSColor
        switch colorScheme {
        case .dark:
            adjusted = base.blended(withFraction: 0.28, of: .white) ?? base
        case .light:
            adjusted = base.blended(withFraction: 0.30, of: .black) ?? base
        @unknown default:
            adjusted = base
        }
        return Color(nsColor: adjusted)
    }
}
