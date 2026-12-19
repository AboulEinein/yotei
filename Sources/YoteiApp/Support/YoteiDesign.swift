import AppKit
import SwiftUI
import YoteiCore

/// Shared colors for the popover and settings.
enum YoteiPalette {
    /// Vermilion accent for today, matched to the header band of the app icon.
    static var today: Color {
        Color(nsColor: dynamic(
            light: NSColor(srgbRed: 0.886, green: 0.243, blue: 0.161, alpha: 1),
            dark: NSColor(srgbRed: 1.0, green: 0.380, blue: 0.290, alpha: 1)
        ))
    }

    /// Popover backdrop: near-white paper in Light Mode, deep ink in Dark Mode.
    static var surface: Color {
        Color(nsColor: dynamic(
            light: NSColor(srgbRed: 0.984, green: 0.984, blue: 0.978, alpha: 1),
            dark: NSColor(srgbRed: 0.125, green: 0.125, blue: 0.137, alpha: 1)
        ))
    }

    static var live: Color { Color(nsColor: .systemGreen) }
    static var imminent: Color { Color(nsColor: .systemOrange) }
    static var hover: Color { Color.primary.opacity(0.065) }
    static var controlFill: Color { Color.primary.opacity(0.07) }
    static var controlFillHover: Color { Color.primary.opacity(0.12) }

    private static func dynamic(light: NSColor, dark: NSColor) -> NSColor {
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        }
    }
}

/// One-device-pixel separator, quieter than the system `Divider`.
struct YoteiHairline: View {
    var opacity: Double = 0.11

    @Environment(\.displayScale) private var displayScale

    var body: some View {
        Rectangle()
            .fill(Color.primary.opacity(opacity))
            .frame(height: 1 / max(1, displayScale))
    }
}

/// Uppercase tracked micro label used for day headers and section captions.
struct YoteiCapsLabel: View {
    let text: String
    var color: Color = .secondary

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .bold))
            .tracking(0.7)
            .foregroundStyle(color)
    }
}

/// Leading marker for an event: a calendar-tinted tile holding the calendar icon,
/// a dot when the calendar shows no icon, or an open checkbox for reminders.
struct EventMarkerView: View {
    let color: Color
    let symbolName: String?
    let isReminder: Bool
    var size: CGFloat = 22

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Group {
            if isReminder {
                RoundedRectangle(cornerRadius: size * 0.2, style: .continuous)
                    .strokeBorder(color, lineWidth: 1.6)
                    .frame(width: size * 0.62, height: size * 0.62)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: size * 0.29, style: .continuous)
                        .fill(color.opacity(colorScheme == .dark ? 0.22 : 0.15))

                    if let symbolName {
                        Image(systemName: symbolName)
                            .font(.system(size: size * 0.48, weight: .semibold))
                            .foregroundStyle(color)
                    } else {
                        Circle()
                            .fill(color)
                            .frame(width: size * 0.34, height: size * 0.34)
                    }
                }
            }
        }
        .frame(width: size, height: size)
    }
}

/// Icon-only toolbar button with a rounded hover highlight.
struct YoteiIconButton: View {
    let systemName: String
    var pointSize: CGFloat = 11
    var weight: Font.Weight = .semibold
    var side: CGFloat = 24
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: pointSize, weight: weight))
                .foregroundStyle(isHovering ? .primary : .secondary)
                .frame(width: side, height: side)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isHovering ? YoteiPalette.controlFill : Color.clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
    }
}

/// Capsule "Join" call to action: solid green while the meeting is live, tinted otherwise.
struct JoinCapsuleButton: View {
    let isLive: Bool
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Text("Join")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(isLive ? Color.white : Color.accentColor)
                .padding(.horizontal, 11)
                .frame(height: 22)
                .background(Capsule().fill(fill))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
    }

    private var fill: Color {
        if isLive {
            return YoteiPalette.live.opacity(isHovering ? 0.86 : 1.0)
        }
        return Color.accentColor.opacity(isHovering ? 0.26 : 0.16)
    }
}
