import AppKit
import EventKit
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

    /// URL schemes opened on a click. Invitations carry text written by other people, so schemes
    /// that launch files or mount servers (`file:`, `smb:`) stay plain text.
    private static let clickableSchemes: Set<String> = [
        "http", "https", "mailto", "tel", "facetime", "facetime-audio"
    ]

    private static var cachedCalendarApps: [CalendarAppOption]?

    static func openMeetingLink(_ link: MeetingLink) {
        NSWorkspace.shared.open(link.url)
    }

    static func isClickable(_ url: URL) -> Bool {
        clickableSchemes.contains(url.scheme?.lowercased() ?? "")
    }

    /// Apple Maps search for a location. Line breaks in a postal address become commas.
    static func mapsURL(forLocation location: String) -> URL? {
        let query = location
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
        // `URLQueryItem` leaves "+" as is, and a query string reads it as a space.
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
        return URL(string: "https://maps.apple.com/?q=\(encoded)")
    }

    /// Installed macOS calendar apps plus Google Calendar in the browser, scanned on first use
    /// and again after `invalidateCalendarApps()`.
    static func availableCalendarApps() -> [CalendarAppOption] {
        if let cachedCalendarApps {
            return cachedCalendarApps
        }
        let apps = discoverCalendarApps()
        cachedCalendarApps = apps
        return apps
    }

    static func invalidateCalendarApps() {
        cachedCalendarApps = nil
    }

    private static func discoverCalendarApps() -> [CalendarAppOption] {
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

        let config = NSWorkspace.OpenConfiguration()
        config.activates = true

        if targetID == appleCalendarBundleID,
           let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: targetID),
           let url = appleCalendarURL(for: event) {
            NSWorkspace.shared.open([url], withApplicationAt: appURL, configuration: config)
            return
        }

        if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: targetID)
            ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: appleCalendarBundleID) {
            NSWorkspace.shared.openApplication(at: appURL, configuration: config)
        }
    }

    /// Deep link that shows one event occurrence in Apple Calendar.
    ///
    /// Calendar on macOS handles `ical://ekevent/` and has no `calshow:` handler. Recurring events
    /// need the occurrence start in UTC ahead of the identifier.
    private static func appleCalendarURL(for event: CalendarEvent) -> URL? {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess,
              let stored = EKEventStore().event(withIdentifier: event.eventIdentifier),
              let identifier = stored.calendarItemIdentifier
                .addingPercentEncoding(withAllowedCharacters: .alphanumerics) else {
            return nil
        }
        var occurrence = ""
        if stored.hasRecurrenceRules {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone(identifier: "UTC")
            formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
            occurrence = formatter.string(from: event.startDate) + "/"
        }
        return URL(string: "ical://ekevent/\(occurrence)\(identifier)?method=show&options=more")
    }

    static func openCalendarPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Resolves the best meeting to join for `⌘J`: the most recently started live meeting, else the
    /// next one starting within the configured lookahead window. A live meeting wins even when
    /// another starts in a few minutes.
    static func quickJoinEvent(in store: YoteiStore) -> CalendarEvent? {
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

        if let live = states.last(where: { $0.state == .inProgress }) {
            return live.event
        }
        return states.first(where: { $0.state != .past && $0.event.startDate <= lookaheadEnd })?.event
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

    /// Returns up to `limit` distinct colors sampled evenly across a Calendar Set's calendars, so
    /// sets that share their first few calendars still get different color stacks.
    static func indicatorColors(
        for set: CalendarSet,
        calendars: [YoteiCalendar],
        limit: Int = 3
    ) -> [CalendarColor] {
        var seen = Set<CalendarColor>()
        let colors = calendars
            .filter { set.includes(calendarID: $0.id) }
            .map(\.color)
            .filter { seen.insert($0).inserted }
        guard limit > 1, colors.count > limit else {
            return Array(colors.prefix(limit))
        }
        return (0..<limit).map { colors[$0 * (colors.count - 1) / (limit - 1)] }
    }
}
