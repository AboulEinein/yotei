import AppKit
import YoteiCore

/// Supplies the monochrome template calendar icon and compact composite status images
/// used in the macOS menu bar and the live preview strip inside Menu Bar Settings.
///
/// Uses the system SF Symbols `1.calendar` … `31.calendar`, so the glyph, numeral
/// typography and stroke weight match the other system menu bar extras.
@MainActor
enum YoteiMenuBarIcon {
    /// Corner dot on the calendar icon.
    enum Badge {
        case updateAvailable
        case calendarAccessNeeded

        fileprivate var color: NSColor {
            switch self {
            case .updateAvailable: .controlAccentColor
            case .calendarAccessNeeded: .systemOrange
            }
        }
    }

    /// Same point size and weight as the system Wi-Fi and Control Center glyphs,
    /// so the icon shares their optical height next to 13pt menu bar text.
    private static let baseConfiguration = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)

    private static let statusBarHeight: CGFloat = 22
    private static let maxStackedTextWidth: CGFloat = 210

    static func dateBadgeImage(forDay day: Int, badge: Badge? = nil, isDevBuild: Bool = false) -> NSImage {
        let clampedDay = max(1, min(31, day))
        let symbol = NSImage(systemSymbolName: "\(clampedDay).calendar", accessibilityDescription: "Yotei")
            ?? NSImage(systemSymbolName: "calendar", accessibilityDescription: "Yotei")
            ?? NSImage()
        let base = symbol.withSymbolConfiguration(baseConfiguration) ?? symbol
        guard badge != nil || isDevBuild else {
            base.isTemplate = true
            return base
        }

        let iconSize = base.size
        let extraWidth: CGFloat = (badge != nil || isDevBuild) ? 3 : 0
        let canvasSize = NSSize(width: ceil(iconSize.width + extraWidth), height: statusBarHeight)
        let image = NSImage(size: canvasSize, flipped: true) { _ in
            let iconRect = NSRect(
                x: 0,
                y: (statusBarHeight - iconSize.height) / 2,
                width: iconSize.width,
                height: iconSize.height
            )
            drawTintedCalendarSymbol(day: clampedDay, in: iconRect, badge: badge, isDevBuild: isDevBuild)
            return true
        }
        image.isTemplate = false
        return image
    }

    /// Renders a dynamic, appearance-aware `NSImage` for composite menu bar ticker styles
    /// (Two-Line Stacked, Auto-Compact, Countdown Only, and Icon + Dot / Imminent Badge).
    ///
    /// Uses `NSImage(size:flipped:drawingHandler:)` so AppKit automatically re-renders at native
    /// Retina scale and adapts `NSColor.labelColor` & calendar tints whenever the menu bar
    /// switches between dark and light wallpapers.
    static func compositeStatusImage(
        day: Int,
        payload: MenuBarTickerEvent,
        colorStyle: CalendarColorStyle,
        badge: Badge? = nil,
        isDevBuild: Bool = false
    ) -> NSImage {
        let effectiveMode = resolvedRenderMode(for: payload)
        let clampedDay = max(1, min(31, day))
        let baseIcon = dateBadgeImage(forDay: clampedDay)
        let iconSize = baseIcon.size

        let dotDiameter: CGFloat = 6

        switch effectiveMode {
        case .stacked(let topText, let bottomText):
            let topFont = NSFont.systemFont(ofSize: 10, weight: .semibold)
            let bottomFont = NSFont.monospacedDigitSystemFont(ofSize: 8.5, weight: .medium)

            let topMeasured = measureSingleLine(topText, font: topFont)
            let bottomMeasured = measureSingleLine(bottomText, font: bottomFont)
            let textWidth = min(maxStackedTextWidth, ceil(max(topMeasured.width, bottomMeasured.width)))

            let gapIconToDot: CGFloat = 5
            let gapDotToText: CGFloat = 5
            let totalWidth = ceil(iconSize.width + gapIconToDot + dotDiameter + gapDotToText + textWidth + 1)
            let canvasSize = NSSize(width: totalWidth, height: statusBarHeight)

            let image = NSImage(size: canvasSize, flipped: true) { _ in
                let isDark = isCurrentAppearanceDark()
                let accent = resolvedDotColor(for: payload, colorStyle: colorStyle, isDark: isDark)

                drawTintedCalendarSymbol(day: clampedDay, in: NSRect(
                    x: 0,
                    y: (statusBarHeight - iconSize.height) / 2,
                    width: iconSize.width,
                    height: iconSize.height
                ), badge: badge, isDevBuild: isDevBuild)

                let dotX = iconSize.width + gapIconToDot
                let dotRect = NSRect(
                    x: dotX,
                    y: (statusBarHeight - dotDiameter) / 2,
                    width: dotDiameter,
                    height: dotDiameter
                )
                accent.setFill()
                NSBezierPath(ovalIn: dotRect).fill()

                let textX = dotX + dotDiameter + gapDotToText
                let paragraph = NSMutableParagraphStyle()
                paragraph.lineBreakMode = .byTruncatingTail

                let topAttrs: [NSAttributedString.Key: Any] = [
                    .font: topFont,
                    .foregroundColor: NSColor.labelColor,
                    .paragraphStyle: paragraph
                ]
                let bottomAttrs: [NSAttributedString.Key: Any] = [
                    .font: bottomFont,
                    .foregroundColor: NSColor.labelColor.withAlphaComponent(0.84),
                    .paragraphStyle: paragraph
                ]

                let topLineHeight = ceil(topFont.ascender - topFont.descender)
                let bottomLineHeight = ceil(bottomFont.ascender - bottomFont.descender)
                let lineSpacing: CGFloat = -1.0
                let stackHeight = topLineHeight + lineSpacing + bottomLineHeight
                let topY = round((statusBarHeight - stackHeight) / 2)

                (topText as NSString).draw(
                    in: NSRect(x: textX, y: topY, width: textWidth, height: topLineHeight),
                    withAttributes: topAttrs
                )
                (bottomText as NSString).draw(
                    in: NSRect(x: textX, y: topY + topLineHeight + lineSpacing, width: textWidth, height: bottomLineHeight),
                    withAttributes: bottomAttrs
                )
                return true
            }
            image.isTemplate = false
            return image

        case .dotAndCountdown(let text, let dimmed):
            let font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium)
            let textSize = measureSingleLine(text, font: font)
            let gapIconToDot: CGFloat = 5
            let gapDotToText: CGFloat = 5
            let totalWidth = ceil(iconSize.width + gapIconToDot + dotDiameter + gapDotToText + textSize.width + 1)
            let canvasSize = NSSize(width: totalWidth, height: statusBarHeight)

            let image = NSImage(size: canvasSize, flipped: true) { _ in
                let isDark = isCurrentAppearanceDark()
                let accent = resolvedDotColor(for: payload, colorStyle: colorStyle, isDark: isDark)

                drawTintedCalendarSymbol(day: clampedDay, in: NSRect(
                    x: 0,
                    y: (statusBarHeight - iconSize.height) / 2,
                    width: iconSize.width,
                    height: iconSize.height
                ), badge: badge, isDevBuild: isDevBuild)

                let dotX = iconSize.width + gapIconToDot
                let dotRect = NSRect(
                    x: dotX,
                    y: (statusBarHeight - dotDiameter) / 2,
                    width: dotDiameter,
                    height: dotDiameter
                )
                accent.setFill()
                NSBezierPath(ovalIn: dotRect).fill()

                let textX = dotX + dotDiameter + gapDotToText
                let textHeight = ceil(font.ascender - font.descender)
                let textY = (statusBarHeight - textHeight) / 2 - 0.5
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: font,
                    .foregroundColor: dimmed ? NSColor.labelColor.withAlphaComponent(0.78) : NSColor.labelColor
                ]
                (text as NSString).draw(
                    at: NSPoint(x: textX, y: textY),
                    withAttributes: attrs
                )
                return true
            }
            image.isTemplate = false
            return image

        case .dotOnly:
            let gapIconToDot: CGFloat = 4
            let totalWidth = ceil(iconSize.width + gapIconToDot + dotDiameter + 1)
            let canvasSize = NSSize(width: totalWidth, height: statusBarHeight)

            let image = NSImage(size: canvasSize, flipped: true) { _ in
                let isDark = isCurrentAppearanceDark()
                let accent = resolvedDotColor(for: payload, colorStyle: colorStyle, isDark: isDark)

                drawTintedCalendarSymbol(day: clampedDay, in: NSRect(
                    x: 0,
                    y: (statusBarHeight - iconSize.height) / 2,
                    width: iconSize.width,
                    height: iconSize.height
                ), badge: badge, isDevBuild: isDevBuild)

                let dotRect = NSRect(
                    x: iconSize.width + gapIconToDot,
                    y: (statusBarHeight - dotDiameter) / 2,
                    width: dotDiameter,
                    height: dotDiameter
                )
                accent.setFill()
                NSBezierPath(ovalIn: dotRect).fill()
                return true
            }
            image.isTemplate = false
            return image

        case .imminentPill(let text):
            let font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
            let textSize = measureSingleLine(text, font: font)
            let gapIconToPill: CGFloat = 5
            let pillHorizontalPad: CGFloat = 6
            let pillHeight: CGFloat = 16
            let pillWidth = ceil(textSize.width + pillHorizontalPad * 2)
            let totalWidth = ceil(iconSize.width + gapIconToPill + pillWidth + 1)
            let canvasSize = NSSize(width: totalWidth, height: statusBarHeight)

            let image = NSImage(size: canvasSize, flipped: true) { _ in
                let isDark = isCurrentAppearanceDark()
                let accent = resolvedDotColor(for: payload, colorStyle: colorStyle, isDark: isDark)

                drawTintedCalendarSymbol(day: clampedDay, in: NSRect(
                    x: 0,
                    y: (statusBarHeight - iconSize.height) / 2,
                    width: iconSize.width,
                    height: iconSize.height
                ), badge: badge, isDevBuild: isDevBuild)

                let pillX = iconSize.width + gapIconToPill
                let pillRect = NSRect(
                    x: pillX,
                    y: (statusBarHeight - pillHeight) / 2,
                    width: pillWidth,
                    height: pillHeight
                )
                let pillPath = NSBezierPath(roundedRect: pillRect, xRadius: pillHeight / 2, yRadius: pillHeight / 2)
                accent.withAlphaComponent(isDark ? 0.34 : 0.20).setFill()
                pillPath.fill()

                let textColor: NSColor
                if isDark {
                    textColor = accent.blended(withFraction: 0.48, of: .white) ?? .labelColor
                } else {
                    textColor = accent.blended(withFraction: 0.35, of: .black) ?? .labelColor
                }

                let textHeight = ceil(font.ascender - font.descender)
                let textY = pillRect.minY + (pillHeight - textHeight) / 2 - 0.5
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: font,
                    .foregroundColor: textColor
                ]
                (text as NSString).draw(
                    at: NSPoint(x: pillRect.minX + pillHorizontalPad, y: textY),
                    withAttributes: attrs
                )
                return true
            }
            image.isTemplate = false
            return image
        }
    }

    // MARK: - Internal Helpers

    private enum CompositeRenderMode {
        case stacked(top: String, bottom: String)
        case dotAndCountdown(text: String, dimmed: Bool)
        case dotOnly
        case imminentPill(text: String)
    }

    private static func resolvedRenderMode(for payload: MenuBarTickerEvent) -> CompositeRenderMode {
        if payload.isPrivacyCountdownOnly {
            switch payload.tickerStyle {
            case .dotBadge:
                return payload.isImminentOrLive
                    ? .imminentPill(text: payload.shortCountdownText)
                    : .dotOnly
            default:
                return .dotAndCountdown(text: payload.shortCountdownText, dimmed: false)
            }
        }

        switch payload.tickerStyle {
        case .stacked:
            return .stacked(top: payload.displayTitle, bottom: payload.stackedSubtitle)
        case .autoCompact:
            if payload.isWithinProximityWindow {
                return .stacked(top: payload.displayTitle, bottom: payload.stackedSubtitle)
            } else {
                return .dotAndCountdown(text: payload.shortCountdownText, dimmed: true)
            }
        case .countdownOnly:
            return .dotAndCountdown(text: payload.shortCountdownText, dimmed: false)
        case .dotBadge:
            return payload.isImminentOrLive
                ? .imminentPill(text: payload.shortCountdownText)
                : .dotOnly
        case .compactInline, .fullInline:
            return .dotAndCountdown(text: payload.shortCountdownText, dimmed: false)
        }
    }

    private static func isCurrentAppearanceDark() -> Bool {
        NSAppearance.currentDrawing().bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    private static func resolvedDotColor(
        for payload: MenuBarTickerEvent,
        colorStyle: CalendarColorStyle,
        isDark: Bool
    ) -> NSColor {
        if payload.timeState == .inProgress {
            return .systemGreen
        }
        return payload.event.calendarColor.adjusted(for: colorStyle, isDarkMode: isDark).nsColor
    }

    private static func drawTintedCalendarSymbol(
        day: Int,
        in rect: NSRect,
        badge: Badge? = nil,
        isDevBuild: Bool = false
    ) {
        let paletteConfig = baseConfiguration.applying(
            NSImage.SymbolConfiguration(paletteColors: [NSColor.labelColor])
        )
        let raw = NSImage(systemSymbolName: "\(day).calendar", accessibilityDescription: "Yotei")
            ?? NSImage(systemSymbolName: "calendar", accessibilityDescription: "Yotei")
            ?? NSImage()
        let tinted = raw.withSymbolConfiguration(paletteConfig) ?? raw
        tinted.draw(in: rect)

        if let badge {
            let dotSize: CGFloat = 5.5
            let dotRect = NSRect(
                x: rect.maxX - dotSize + 1.5,
                y: max(1.25, rect.minY - 1.0),
                width: dotSize,
                height: dotSize
            )
            // Punch a clear ring out of the calendar glyph so the dot reads as a separate badge.
            if let context = NSGraphicsContext.current?.cgContext {
                context.saveGState()
                context.setBlendMode(.clear)
                context.fillEllipse(in: dotRect.insetBy(dx: -1.25, dy: -1.25))
                context.restoreGState()
            }
            badge.color.setFill()
            NSBezierPath(ovalIn: dotRect).fill()
        }

        if isDevBuild {
            let dotSize: CGFloat = 5.5
            let dotRect = NSRect(
                x: rect.maxX - dotSize + 1.5,
                y: min(statusBarHeight - dotSize - 1.0, rect.maxY - dotSize + 1.0),
                width: dotSize,
                height: dotSize
            )
            if let context = NSGraphicsContext.current?.cgContext {
                context.saveGState()
                context.setBlendMode(.clear)
                context.fillEllipse(in: dotRect.insetBy(dx: -1.25, dy: -1.25))
                context.restoreGState()
            }
            let devColor = isCurrentAppearanceDark()
                ? NSColor(srgbRed: 0.68, green: 0.42, blue: 1.0, alpha: 1)
                : NSColor(srgbRed: 0.48, green: 0.16, blue: 0.88, alpha: 1)
            devColor.setFill()
            NSBezierPath(ovalIn: dotRect).fill()
        }
    }

    private static func measureSingleLine(_ text: String, font: NSFont) -> NSSize {
        (text as NSString).size(withAttributes: [.font: font])
    }
}
