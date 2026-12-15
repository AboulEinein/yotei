import AppKit

/// Supplies the monochrome template calendar icon used in the macOS menu bar
/// and the live preview strip inside Menu Bar Settings.
///
/// Uses the system SF Symbols `1.calendar` … `31.calendar`, so the glyph, numeral
/// typography and stroke weight match the other system menu bar extras.
@MainActor
enum YoteiMenuBarIcon {
    /// Same point size and weight as the system Wi-Fi and Control Center glyphs,
    /// so the icon shares their optical height next to 13pt menu bar text.
    private static let configuration = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)

    static func dateBadgeImage(forDay day: Int) -> NSImage {
        let clampedDay = max(1, min(31, day))
        let symbol = NSImage(systemSymbolName: "\(clampedDay).calendar", accessibilityDescription: "Yotei")
            ?? NSImage(systemSymbolName: "calendar", accessibilityDescription: "Yotei")
            ?? NSImage()
        let image = symbol.withSymbolConfiguration(configuration) ?? symbol
        image.isTemplate = true
        return image
    }
}
