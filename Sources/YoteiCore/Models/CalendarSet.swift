import Foundation

/// Human-readable identity of a calendar, used to find it again when EventKit assigns it a new identifier.
public struct CalendarFallbackDescriptor: Sendable, Hashable, Codable {
    public let title: String
    public let accountTitle: String

    public init(title: String, accountTitle: String) {
        self.title = title
        self.accountTitle = accountTitle
    }

    public init(calendar: YoteiCalendar) {
        self.init(title: calendar.title, accountTitle: calendar.accountTitle)
    }
}

/// A named subset of calendars that can be switched with one click or `⌘1–⌘9`.
public struct CalendarSet: Identifiable, Sendable, Hashable, Codable {
    /// Deterministic UUID for the built-in dynamic "All Calendars" set.
    public static let allCalendarsID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!

    public let id: UUID
    public var name: String
    public var calendarIDs: Set<String>
    /// Calendar IDs hidden from the menu bar upcoming-event ticker when this set is active
    /// (while remaining visible inside the popover).
    public var menuBarExcludedCalendarIDs: Set<String>
    /// Last known title and account of the calendars this set references, keyed by calendar ID.
    public var calendarFallbacks: [String: CalendarFallbackDescriptor]
    public let isAllCalendars: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        calendarIDs: Set<String> = [],
        menuBarExcludedCalendarIDs: Set<String> = [],
        calendarFallbacks: [String: CalendarFallbackDescriptor] = [:],
        isAllCalendars: Bool = false
    ) {
        self.id = id
        self.name = name
        self.calendarIDs = calendarIDs
        self.menuBarExcludedCalendarIDs = menuBarExcludedCalendarIDs
        self.calendarFallbacks = calendarFallbacks
        self.isAllCalendars = isAllCalendars
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.name = try container.decode(String.self, forKey: .name)
        self.calendarIDs = try container.decode(Set<String>.self, forKey: .calendarIDs)
        self.menuBarExcludedCalendarIDs = (try? container.decodeIfPresent(Set<String>.self, forKey: .menuBarExcludedCalendarIDs)) ?? []
        self.calendarFallbacks = (try? container.decodeIfPresent(
            [String: CalendarFallbackDescriptor].self,
            forKey: .calendarFallbacks
        )) ?? [:]
        self.isAllCalendars = try container.decode(Bool.self, forKey: .isAllCalendars)
    }

    public static func makeAllCalendars() -> CalendarSet {
        CalendarSet(
            id: allCalendarsID,
            name: "All Calendars",
            calendarIDs: [],
            menuBarExcludedCalendarIDs: [],
            isAllCalendars: true
        )
    }

    /// Returns `true` if `calendarID` belongs to this set.
    public func includes(calendarID: String) -> Bool {
        isAllCalendars || calendarIDs.contains(calendarID)
    }

    /// Returns `true` if `calendarID` belongs to this set and is not excluded from the menu bar ticker.
    public func includesInMenuBar(calendarID: String) -> Bool {
        includes(calendarID: calendarID) && !menuBarExcludedCalendarIDs.contains(calendarID)
    }

    /// Resolves the concrete set of calendar IDs against currently available calendars.
    public func resolvedCalendarIDs(from allCalendars: [YoteiCalendar]) -> Set<String> {
        if isAllCalendars {
            return Set(allCalendars.map(\.id))
        }
        let available = Set(allCalendars.map(\.id))
        return calendarIDs.intersection(available)
    }
}

/// Controls whether the menu bar shows the next event alongside the date badge.
public enum MenuBarDisplayMode: String, Codable, Hashable, Sendable, CaseIterable {
    case dateAndNextEvent
    case dateOnly

    public var displayName: String {
        switch self {
        case .dateAndNextEvent: "Date & Next Event"
        case .dateOnly: "Date Only"
        }
    }
}

/// Visual density and layout style for the next-event ticker in the macOS menu bar.
public enum MenuBarTickerStyle: String, Codable, Hashable, Sendable, CaseIterable {
    /// Two-line stacked title above countdown beside the date icon and calendar dot (default).
    case stacked
    /// Collapses to ultra-compact countdown when > 30 minutes away; expands to two-line stacked when ≤ 30m or live.
    case autoCompact
    /// Tight single-line title + terse countdown (`Arch. Deep… · 14m`).
    case compactInline
    /// Calendar dot + terse countdown only (`14m`); full event title in tooltip.
    case countdownOnly
    /// Calendar dot when quiet; colored countdown badge pill only when imminent (< 15m) or live.
    case dotBadge
    /// Classic full single-line format (`Architecture Deep Dive · in 14m`).
    case fullInline

    public var displayName: String {
        switch self {
        case .stacked: "Two-Line Stacked"
        case .autoCompact: "Auto-Compact (≤ 30m)"
        case .compactInline: "Compact Single-Line"
        case .countdownOnly: "Countdown Only"
        case .dotBadge: "Icon + Dot (Imminent Badge)"
        case .fullInline: "Full Single-Line"
        }
    }

    public var showsTitle: Bool {
        switch self {
        case .stacked, .autoCompact, .compactInline, .fullInline:
            true
        case .countdownOnly, .dotBadge:
            false
        }
    }
}

/// First day of the week used by the month grid (matches `Calendar.component(.weekday, ...)`).
public enum FirstWeekday: Int, Codable, Hashable, Sendable, CaseIterable {
    case sunday = 1
    case monday = 2
    case saturday = 7

    public var displayName: String {
        switch self {
        case .sunday: "Sunday"
        case .monday: "Monday"
        case .saturday: "Saturday"
        }
    }
}

/// Controls when an event row displays its calendar name alongside the time range.
public enum CalendarNameDisplayMode: String, Codable, Hashable, Sendable, CaseIterable {
    case onHover
    case always
    case never

    public var displayName: String {
        switch self {
        case .onHover: "On Hover"
        case .always: "Always"
        case .never: "Off"
        }
    }
}

/// Persisted user preferences for Yotei.
public struct YoteiPreferences: Codable, Hashable, Sendable {
    public var menuBarDisplayMode: MenuBarDisplayMode
    public var menuBarTickerStyle: MenuBarTickerStyle
    public var hideEventWhenScreenSharing: Bool
    public var privacyCountdownOnly: Bool
    public var skipAllDayInMenuBar: Bool
    public var skipDeclinedInMenuBar: Bool
    public var menuBarLookaheadHours: Int
    public var maxMenuBarTitleLength: Int
    public var firstWeekday: FirstWeekday
    public var launchAtLogin: Bool
    public var accountIcons: [String: String]
    public var calendarIcons: [String: String]
    public var calendarNameDisplay: CalendarNameDisplayMode
    public var defaultCalendarApp: String
    public var calendarColorStyle: CalendarColorStyle
    /// Popover glass transparency from `0.0` (opaque) to `1.0` (full native vibrancy). Defaults to `0.10` (10%).
    public var popoverTransparency: Double

    public var clampedPopoverTransparency: Double {
        min(1.0, max(0.0, popoverTransparency))
    }

    public init(
        menuBarDisplayMode: MenuBarDisplayMode = .dateAndNextEvent,
        menuBarTickerStyle: MenuBarTickerStyle = .stacked,
        hideEventWhenScreenSharing: Bool = true,
        privacyCountdownOnly: Bool = false,
        skipAllDayInMenuBar: Bool = true,
        skipDeclinedInMenuBar: Bool = true,
        menuBarLookaheadHours: Int = 8,
        maxMenuBarTitleLength: Int = 20,
        firstWeekday: FirstWeekday = .sunday,
        launchAtLogin: Bool = false,
        accountIcons: [String: String] = [:],
        calendarIcons: [String: String] = [:],
        calendarNameDisplay: CalendarNameDisplayMode = .onHover,
        defaultCalendarApp: String = "com.apple.iCal",
        calendarColorStyle: CalendarColorStyle = .vibrant,
        popoverTransparency: Double = 0.10
    ) {
        self.menuBarDisplayMode = menuBarDisplayMode
        self.menuBarTickerStyle = menuBarTickerStyle
        self.hideEventWhenScreenSharing = hideEventWhenScreenSharing
        self.privacyCountdownOnly = privacyCountdownOnly
        self.skipAllDayInMenuBar = skipAllDayInMenuBar
        self.skipDeclinedInMenuBar = skipDeclinedInMenuBar
        self.menuBarLookaheadHours = menuBarLookaheadHours
        self.maxMenuBarTitleLength = maxMenuBarTitleLength
        self.firstWeekday = firstWeekday
        self.launchAtLogin = launchAtLogin
        self.accountIcons = accountIcons
        self.calendarIcons = calendarIcons
        self.calendarNameDisplay = calendarNameDisplay
        self.defaultCalendarApp = defaultCalendarApp
        self.calendarColorStyle = calendarColorStyle
        self.popoverTransparency = min(1.0, max(0.0, popoverTransparency))
    }

    public init(from decoder: Decoder) throws {
        let defaults = YoteiPreferences()
        let container = try decoder.container(keyedBy: CodingKeys.self)

        self.menuBarDisplayMode = (try? container.decodeIfPresent(MenuBarDisplayMode.self, forKey: .menuBarDisplayMode))
            ?? defaults.menuBarDisplayMode
        self.menuBarTickerStyle = (try? container.decodeIfPresent(MenuBarTickerStyle.self, forKey: .menuBarTickerStyle))
            ?? defaults.menuBarTickerStyle
        self.hideEventWhenScreenSharing = (try? container.decodeIfPresent(Bool.self, forKey: .hideEventWhenScreenSharing))
            ?? defaults.hideEventWhenScreenSharing
        self.privacyCountdownOnly = (try? container.decodeIfPresent(Bool.self, forKey: .privacyCountdownOnly))
            ?? defaults.privacyCountdownOnly
        self.skipAllDayInMenuBar = (try? container.decodeIfPresent(Bool.self, forKey: .skipAllDayInMenuBar))
            ?? defaults.skipAllDayInMenuBar
        self.skipDeclinedInMenuBar = (try? container.decodeIfPresent(Bool.self, forKey: .skipDeclinedInMenuBar))
            ?? defaults.skipDeclinedInMenuBar
        self.menuBarLookaheadHours = (try? container.decodeIfPresent(Int.self, forKey: .menuBarLookaheadHours))
            ?? defaults.menuBarLookaheadHours
        self.maxMenuBarTitleLength = (try? container.decodeIfPresent(Int.self, forKey: .maxMenuBarTitleLength))
            ?? defaults.maxMenuBarTitleLength
        self.firstWeekday = (try? container.decodeIfPresent(FirstWeekday.self, forKey: .firstWeekday))
            ?? defaults.firstWeekday
        self.launchAtLogin = (try? container.decodeIfPresent(Bool.self, forKey: .launchAtLogin))
            ?? defaults.launchAtLogin
        self.accountIcons = (try? container.decodeIfPresent([String: String].self, forKey: .accountIcons))
            ?? defaults.accountIcons
        self.calendarIcons = (try? container.decodeIfPresent([String: String].self, forKey: .calendarIcons))
            ?? defaults.calendarIcons
        self.calendarNameDisplay = (try? container.decodeIfPresent(CalendarNameDisplayMode.self, forKey: .calendarNameDisplay))
            ?? defaults.calendarNameDisplay
        self.defaultCalendarApp = (try? container.decodeIfPresent(String.self, forKey: .defaultCalendarApp))
            ?? defaults.defaultCalendarApp
        self.calendarColorStyle = (try? container.decodeIfPresent(CalendarColorStyle.self, forKey: .calendarColorStyle))
            ?? defaults.calendarColorStyle
        let decodedTransparency = (try? container.decodeIfPresent(Double.self, forKey: .popoverTransparency))
            ?? defaults.popoverTransparency
        self.popoverTransparency = min(1.0, max(0.0, decodedTransparency))
    }
}
