import AppKit
import Foundation
import YoteiCore

struct CalendarAppOption: Identifiable, Hashable {
    let id: String
    let name: String
    let buttonName: String
    let appURL: URL?
}

@MainActor
enum YoteiActions {
    static let appleCalendarBundleID = "com.apple.iCal"
    static let googleCalendarWebID = "web:google-calendar"

    private static let knownCalendarBundleIDs: [String] = [
        "com.apple.iCal",
        "com.flexibits.fantastical2.mac",
        "com.busymac.busycal3",
        "com.cron.electron",
        "com.morgen.app",
        "so.amie.app",
        "com.vimcal.app",
        "com.microsoft.Outlook"
    ]

    static func openMeetingLink(_ link: MeetingLink) {
        NSWorkspace.shared.open(link.url)
    }

    /// Discovers installed macOS calendar apps (plus Google Calendar in browser).
    static func availableCalendarApps() -> [CalendarAppOption] {
        var foundByID: [String: CalendarAppOption] = [:]
        let ownBundleID = Bundle.main.bundleIdentifier ?? "com.adham.yotei"

        func registerApp(at url: URL) {
            guard let bundle = Bundle(url: url),
                  let bundleID = bundle.bundleIdentifier,
                  bundleID != ownBundleID,
                  foundByID[bundleID] == nil else {
                return
            }
            let rawName = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
                ?? url.deletingPathExtension().lastPathComponent
            let cleanName = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
            let displayName = cleanName.isEmpty ? url.deletingPathExtension().lastPathComponent : cleanName
            foundByID[bundleID] = CalendarAppOption(
                id: bundleID,
                name: displayName,
                buttonName: displayName,
                appURL: url
            )
        }

        for bundleID in knownCalendarBundleIDs {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
                registerApp(at: url)
            }
        }

        if let webcalURL = URL(string: "webcal://example.com") {
            for url in NSWorkspace.shared.urlsForApplications(toOpen: webcalURL) {
                registerApp(at: url)
            }
        }

        var sortedApps = foundByID.values.sorted { lhs, rhs in
            if lhs.id == appleCalendarBundleID { return true }
            if rhs.id == appleCalendarBundleID { return false }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }

        sortedApps.append(
            CalendarAppOption(
                id: googleCalendarWebID,
                name: "Google Calendar (Browser)",
                buttonName: "Google Calendar",
                appURL: nil
            )
        )

        return sortedApps
    }

    static func defaultCalendarAppDisplayName(for preferences: YoteiPreferences) -> String {
        let targetID = preferences.defaultCalendarApp
        if targetID == googleCalendarWebID {
            return "Google Calendar"
        }
        if let matched = availableCalendarApps().first(where: { $0.id == targetID }) {
            return matched.buttonName
        }
        return "Calendar"
    }

    static func openInDefaultCalendar(
        event: CalendarEvent,
        preferences: YoteiPreferences,
        calendar: Calendar = .current
    ) {
        let targetID = preferences.defaultCalendarApp
        let comps = calendar.dateComponents([.year, .month, .day], from: event.startDate)
        let year = comps.year ?? 2026
        let month = comps.month ?? 1
        let day = comps.day ?? 1
        let isoDate = String(format: "%04d-%02d-%02d", year, month, day)

        if targetID == googleCalendarWebID {
            if let url = URL(string: "https://calendar.google.com/calendar/r/day/\(year)/\(month)/\(day)") {
                NSWorkspace.shared.open(url)
            }
            return
        }

        // Fantastical deep-link to exact date (only if handler is actually registered)
        if targetID.localizedCaseInsensitiveContains("fantastical"),
           let url = URL(string: "x-fantastical3://show/calendar/\(isoDate)"),
           NSWorkspace.shared.urlForApplication(toOpen: url) != nil {
            NSWorkspace.shared.open(url)
            return
        }

        // BusyCal deep-link to exact date (only if handler is actually registered)
        if targetID.localizedCaseInsensitiveContains("busycal"),
           let url = URL(string: "busycalevent://date/\(isoDate)"),
           NSWorkspace.shared.urlForApplication(toOpen: url) != nil {
            NSWorkspace.shared.open(url)
            return
        }

        // Launch the selected macOS calendar app directly (never uses iOS-only calshow: URLs)
        if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: targetID)
            ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: appleCalendarBundleID) {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            NSWorkspace.shared.openApplication(at: appURL, configuration: config)
        }
    }

    static func openCalendarPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Resolves the best meeting link to join for `⌘J`.
    /// Capped to events that are `.inProgress`, `.imminent`, or upcoming within the configured lookahead window.
    static func quickJoinEvent(in store: YoteiStore) -> CalendarEvent? {
        if let tickerEvent = store.menuBarTicker.tickerEvent?.event,
           tickerEvent.meetingLink != nil {
            return tickerEvent
        }

        let activeSet = store.activeSet
        let lookaheadSeconds = Double(max(1, store.setStore.preferences.menuBarLookaheadHours)) * 3600.0
        let lookaheadEnd = store.now.addingTimeInterval(lookaheadSeconds)

        let candidates = store.events
            .filter { activeSet.includes(calendarID: $0.calendarID) && !$0.isAllDay && $0.meetingLink != nil }
            .filter { $0.currentUserStatus != .declined }
            .sorted { $0.startDate < $1.startDate }

        let states = candidates.map { event in
            (event: event, state: ScheduleEngine.eventTimeState(for: event, now: store.now, calendar: store.calendar))
        }

        if let imminent = states.first(where: { $0.state == .imminent }) {
            return imminent.event
        }
        if let live = states.first(where: { $0.state == .inProgress }) {
            return live.event
        }
        if let upcoming = states.first(where: { $0.state == .upcoming && $0.event.startDate <= lookaheadEnd }) {
            return upcoming.event
        }
        return nil
    }

    /// Resolves the primary event on the currently selected day for `Return`.
    static func primaryEventOnSelectedDay(in store: YoteiStore) -> CalendarEvent? {
        guard let selectedSection = store.scheduleSections.first(where: \.isSelectedDate) ?? store.scheduleSections.first else {
            return nil
        }

        if let live = selectedSection.timedItems.first(where: { $0.timeState == .inProgress }) {
            return live.event
        }
        if let imminent = selectedSection.timedItems.first(where: { $0.timeState == .imminent }) {
            return imminent.event
        }
        if let upcoming = selectedSection.timedItems.first(where: { $0.timeState == .upcoming }) {
            return upcoming.event
        }
        if let firstTimed = selectedSection.timedItems.first {
            return firstTimed.event
        }
        return selectedSection.allDayItems.first?.event
    }

    /// Returns up to `limit` distinct calendar colors belonging to a Calendar Set.
    static func indicatorColors(
        for set: CalendarSet,
        calendars: [YoteiCalendar],
        limit: Int = 3
    ) -> [CalendarColor] {
        var colors: [CalendarColor] = []
        var seen = Set<CalendarColor>()
        for calendar in calendars where set.includes(calendarID: calendar.id) {
            if seen.insert(calendar.color).inserted {
                colors.append(calendar.color)
                if colors.count >= limit {
                    break
                }
            }
        }
        return colors
    }
}
