@preconcurrency import EventKit
import Foundation

/// Thread-safe actor confining all `EKEventStore` access under Swift 6 strict concurrency.
private actor EventKitStoreActor {
    private let store = EKEventStore()

    func requestFullAccess() async -> Bool {
        do {
            let granted = try await store.requestFullAccessToEvents()
            if granted {
                store.reset()
            }
            return granted
        } catch {
            return false
        }
    }

    func prepareForRefresh(pullRemoteSources: Bool) {
        // Always flush EKEventStore's in-memory object cache so external deletions/edits
        // never linger as stale occurrences on subsequent events(matching:) queries.
        store.reset()
        if pullRemoteSources {
            store.refreshSourcesIfNecessary()
        }
    }

    func fetchAccounts() -> [CalendarAccount] {
        store.sources
            .map { source in
                CalendarAccount(
                    id: source.sourceIdentifier,
                    title: source.title.isEmpty ? "Other" : source.title,
                    type: Self.mapSourceType(source.sourceType)
                )
            }
            .sorted { lhs, rhs in
                lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
            }
    }

    func fetchCalendars() -> [YoteiCalendar] {
        store.calendars(for: .event)
            .map { ekCal in
                let accountID = ekCal.source?.sourceIdentifier ?? "unknown"
                let accountTitle = ekCal.source?.title ?? "Other"
                let color: CalendarColor
                if let cgColor = ekCal.cgColor {
                    color = CalendarColor(cgColor: cgColor)
                } else {
                    color = .blue
                }
                return YoteiCalendar(
                    id: ekCal.calendarIdentifier,
                    title: ekCal.title,
                    accountID: accountID,
                    accountTitle: accountTitle,
                    color: color,
                    isSubscribed: ekCal.type == .subscription,
                    isImmutable: ekCal.isImmutable
                )
            }
            .sorted { lhs, rhs in
                if lhs.accountTitle != rhs.accountTitle {
                    return lhs.accountTitle.localizedCaseInsensitiveCompare(rhs.accountTitle) == .orderedAscending
                }
                return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
            }
    }

    func fetchEvents(from startDate: Date, to endDate: Date) -> [CalendarEvent] {
        guard startDate < endDate else { return [] }
        let calendars = store.calendars(for: .event)
        guard !calendars.isEmpty else { return [] }

        let predicate = store.predicateForEvents(
            withStart: startDate,
            end: endDate,
            calendars: calendars
        )
        let ekEvents = store.events(matching: predicate)
        return ekEvents.compactMap(Self.mapEvent)
    }

    // MARK: - Mapping Helpers

    private static func mapSourceType(_ type: EKSourceType) -> AccountType {
        switch type {
        case .local: .local
        case .calDAV: .calDAV
        case .exchange: .exchange
        case .subscribed: .subscribed
        case .birthdays: .birthdays
        case .mobileMe: .calDAV
        @unknown default: .other
        }
    }

    private static func mapParticipantStatus(_ status: EKParticipantStatus) -> AttendeeStatus {
        switch status {
        case .accepted: .accepted
        case .tentative: .tentative
        case .declined: .declined
        case .pending, .delegated, .inProcess: .pending
        case .unknown, .completed: .unknown
        @unknown default: .unknown
        }
    }

    private static func mapEvent(_ ekEvent: EKEvent) -> CalendarEvent? {
        guard ekEvent.status != .canceled else {
            return nil
        }
        guard let startDate = ekEvent.startDate, let endDate = ekEvent.endDate else {
            return nil
        }

        let ekCal = ekEvent.calendar
        let calendarID = ekCal?.calendarIdentifier ?? "unknown"
        let calendarTitle = ekCal?.title ?? "Calendar"
        let accountTitle = ekCal?.source?.title ?? "Other"
        let calendarColor: CalendarColor
        if let cgColor = ekCal?.cgColor {
            calendarColor = CalendarColor(cgColor: cgColor)
        } else {
            calendarColor = .blue
        }

        let resolvedTitle = ekEvent.title?.isEmpty == false ? ekEvent.title! : "(No Title)"
        let occurrenceID = CalendarEvent.makeOccurrenceID(
            eventIdentifier: ekEvent.eventIdentifier,
            startDate: startDate,
            calendarID: calendarID,
            title: resolvedTitle
        )
        let eventIdentifier: String
        if let rawID = ekEvent.eventIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines), !rawID.isEmpty {
            eventIdentifier = rawID
        } else {
            eventIdentifier = occurrenceID
        }

        let attendees: [EventAttendee] = (ekEvent.attendees ?? []).enumerated().map { index, participant in
            let rawURL = participant.url.absoluteString
            let email: String?
            if rawURL.lowercased().hasPrefix("mailto:") {
                email = String(rawURL.dropFirst("mailto:".count))
            } else {
                email = nil
            }
            let displayName = participant.name?.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedName = (displayName?.isEmpty == false ? displayName! : nil) ?? email ?? "Guest"
            let attendeeID = "\(index)-\(email ?? resolvedName)"
            return EventAttendee(
                id: attendeeID,
                name: resolvedName,
                email: email,
                status: mapParticipantStatus(participant.participantStatus),
                isCurrentUser: participant.isCurrentUser
            )
        }

        let currentUserStatus = attendees.first(where: \.isCurrentUser)?.status ?? .unknown
        let location = ekEvent.location?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedLocation = location?.isEmpty == true ? nil : location
        let notes = ekEvent.notes?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedNotes = notes?.isEmpty == true ? nil : notes

        let meetingLink = MeetingLinkParser.detect(
            url: ekEvent.url,
            location: normalizedLocation,
            notes: normalizedNotes
        )

        let isBirthday = ekCal?.type == .birthday
            || ekCal?.source?.sourceType == .birthdays
            || ekEvent.birthdayContactIdentifier != nil

        return CalendarEvent(
            id: occurrenceID,
            eventIdentifier: eventIdentifier,
            calendarID: calendarID,
            calendarTitle: calendarTitle,
            accountTitle: accountTitle,
            calendarColor: calendarColor,
            title: resolvedTitle,
            startDate: startDate,
            endDate: endDate,
            isAllDay: ekEvent.isAllDay,
            location: normalizedLocation,
            notes: normalizedNotes,
            url: ekEvent.url,
            meetingLink: meetingLink,
            attendees: attendees,
            currentUserStatus: currentUserStatus,
            isFreeAvailability: ekEvent.availability == .free,
            isBirthday: isBirthday
        )
    }
}

/// Real macOS `EventKit` calendar provider backed by `EKEventStore`.
public final class EventKitCalendarProvider: CalendarProvider, Sendable {
    private let storeActor = EventKitStoreActor()

    public init() {}

    public var authorizationStatus: CalendarAuthorizationStatus {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .notDetermined:
            return .notDetermined
        case .fullAccess, .authorized:
            return .authorized
        case .denied, .writeOnly:
            return .denied
        case .restricted:
            return .restricted
        @unknown default:
            return .denied
        }
    }

    public func requestAccess() async -> Bool {
        await storeActor.requestFullAccess()
    }

    public func prepareForRefresh(pullRemoteSources: Bool) async {
        guard authorizationStatus == .authorized else { return }
        await storeActor.prepareForRefresh(pullRemoteSources: pullRemoteSources)
    }

    public func fetchAccounts() async -> [CalendarAccount] {
        guard authorizationStatus == .authorized else { return [] }
        return await storeActor.fetchAccounts()
    }

    public func fetchCalendars() async -> [YoteiCalendar] {
        guard authorizationStatus == .authorized else { return [] }
        return await storeActor.fetchCalendars()
    }

    public func fetchEvents(from startDate: Date, to endDate: Date) async -> [CalendarEvent] {
        guard authorizationStatus == .authorized else { return [] }
        return await storeActor.fetchEvents(from: startDate, to: endDate)
    }

    public var changesStream: AsyncStream<Void> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let task = Task {
                for await _ in NotificationCenter.default.notifications(named: .EKEventStoreChanged) {
                    continuation.yield(())
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }
}
