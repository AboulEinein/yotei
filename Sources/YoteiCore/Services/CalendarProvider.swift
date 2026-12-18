import Foundation

/// Authorization state for accessing macOS calendars.
public enum CalendarAuthorizationStatus: String, Sendable, Hashable, Codable {
    case notDetermined
    case authorized
    case denied
    case restricted
}

/// Abstraction over a calendar data backend (`EventKitCalendarProvider` or `MockCalendarProvider`).
public protocol CalendarProvider: Sendable {
    /// Current calendar authorization status.
    var authorizationStatus: CalendarAuthorizationStatus { get }

    /// Requests full read access to calendars from the user. Returns `true` when granted.
    func requestAccess() async -> Bool

    /// Fetches available calendar accounts (sources).
    func fetchAccounts() async -> [CalendarAccount]

    /// Fetches all visible calendars across accounts.
    func fetchCalendars() async -> [YoteiCalendar]

    /// Fetches all event occurrences overlapping `[startDate, endDate]`.
    func fetchEvents(from startDate: Date, to endDate: Date) async -> [CalendarEvent]

    /// Resets any cached provider state before fetching fresh accounts, calendars, and events.
    /// When `pullRemoteSources` is `true`, also nudges the OS to sync remote CalDAV/Google/Exchange/iCloud sources.
    func prepareForRefresh(pullRemoteSources: Bool) async

    /// Stream that emits whenever the underlying calendar store changes.
    var changesStream: AsyncStream<Void> { get }
}

public extension CalendarProvider {
    func prepareForRefresh(pullRemoteSources: Bool) async {}
}
