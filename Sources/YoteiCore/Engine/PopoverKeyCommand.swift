import AppKit
import Foundation

/// Keyboard shortcut commands recognized inside the Yotei calendar popover.
public enum PopoverKeyCommand: Sendable, Hashable {
    case dismissDetailOrClosePopover
    case previousMonth
    case nextMonth
    case selectSet(Int)
    case quickJoin
    case openSettings
    case refresh
    case moveSelectedDate(days: Int)
    case openPrimaryEvent
    case jumpToToday

    /// Significant user modifier keys, intentionally excluding hardware flags such as
    /// `.function` and `.numericPad` that macOS attaches to arrow keys and keypad Enter.
    public static let relevantModifiers: NSEvent.ModifierFlags = [.command, .option, .control, .shift]

    /// Resolves a key event's components into a `PopoverKeyCommand`, or `nil` if unhandled.
    public static func resolve(
        keyCode: UInt16,
        charactersIgnoringModifiers: String?,
        modifierFlags: NSEvent.ModifierFlags,
        hasSelectedEvent: Bool = false
    ) -> PopoverKeyCommand? {
        let flags = modifierFlags.intersection(relevantModifiers)
        let chars = charactersIgnoringModifiers?.lowercased() ?? ""

        // Escape
        if keyCode == 53 && flags.isEmpty {
            return .dismissDetailOrClosePopover
        }

        // Command-modified shortcuts
        if flags == .command {
            switch keyCode {
            case 123: // ⌘←
                return .previousMonth
            case 124: // ⌘→
                return .nextMonth
            default:
                break
            }

            if let digit = Int(chars), (1...9).contains(digit) {
                return .selectSet(digit)
            }

            switch chars {
            case "j":
                return .quickJoin
            case ",":
                return .openSettings
            case "r":
                return .refresh
            default:
                return nil
            }
        }

        // Unmodified navigation shortcuts
        if flags.isEmpty {
            switch keyCode {
            case 123: // ←
                return hasSelectedEvent ? nil : .moveSelectedDate(days: -1)
            case 124: // →
                return hasSelectedEvent ? nil : .moveSelectedDate(days: 1)
            case 126: // ↑
                return hasSelectedEvent ? nil : .moveSelectedDate(days: -7)
            case 125: // ↓
                return hasSelectedEvent ? nil : .moveSelectedDate(days: 7)
            case 36, 76: // Return / Keypad Enter
                return hasSelectedEvent ? nil : .openPrimaryEvent
            default:
                break
            }

            if chars == "t" {
                return .jumpToToday
            }
        }

        return nil
    }
}
