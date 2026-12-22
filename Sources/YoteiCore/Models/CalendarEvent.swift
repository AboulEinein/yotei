import Foundation

/// RSVP status of an event attendee.
public enum AttendeeStatus: String, Sendable, Hashable, Codable, CaseIterable {
    case accepted
    case tentative
    case declined
    case pending
    case unknown
}

/// Participant on a calendar event.
public struct EventAttendee: Identifiable, Sendable, Hashable, Codable {
    public let id: String
    public let name: String
    public let email: String?
    public let status: AttendeeStatus
    public let isCurrentUser: Bool

    public init(
        id: String,
        name: String,
        email: String? = nil,
        status: AttendeeStatus = .unknown,
        isCurrentUser: Bool = false
    ) {
        self.id = id
        self.name = name
        self.email = email
        self.status = status
        self.isCurrentUser = isCurrentUser
    }
}

/// Video conferencing provider detected from an event's URL, location, or notes.
public enum MeetingProvider: String, Sendable, Hashable, Codable, CaseIterable {
    case zoom
    case googleMeet
    case teams
    case webex
    case facetime
    case slack
    case whereby
    case jitsi
    case chime
    case goToMeeting
    case other

    public var displayLabel: String {
        switch self {
        case .zoom: "Zoom"
        case .googleMeet: "Meet"
        case .teams: "Teams"
        case .webex: "Webex"
        case .facetime: "FaceTime"
        case .slack: "Slack"
        case .whereby: "Whereby"
        case .jitsi: "Jitsi"
        case .chime: "Chime"
        case .goToMeeting: "GoTo"
        case .other: "Join"
        }
    }
}

/// Parsed video call join link attached to an event.
public struct MeetingLink: Sendable, Hashable, Codable {
    public let url: URL
    public let provider: MeetingProvider
    public let displayLabel: String

    public init(url: URL, provider: MeetingProvider, displayLabel: String? = nil) {
        self.url = url
        self.provider = provider
        self.displayLabel = displayLabel ?? provider.displayLabel
    }
}

/// Relative timing state of an event against the current clock.
public enum EventTimeState: String, Sendable, Hashable, Codable, CaseIterable {
    case past
    case inProgress
    case imminent
    case upcoming
}

/// Domain model for a single calendar event occurrence.
public struct CalendarEvent: Identifiable, Sendable, Hashable, Codable {
    public let id: String
    public let eventIdentifier: String
    public let calendarID: String
    public let calendarTitle: String
    public let accountTitle: String
    public let calendarColor: CalendarColor
    public let title: String
    public let startDate: Date
    public let endDate: Date
    public let isAllDay: Bool
    public let location: String?
    public let notes: String?
    public let url: URL?
    public let meetingLink: MeetingLink?
    public let attendees: [EventAttendee]
    public let currentUserStatus: AttendeeStatus
    public let isFreeAvailability: Bool
    public let isBirthday: Bool
    public let isReminder: Bool

    public init(
        id: String,
        eventIdentifier: String,
        calendarID: String,
        calendarTitle: String,
        accountTitle: String,
        calendarColor: CalendarColor,
        title: String,
        startDate: Date,
        endDate: Date,
        isAllDay: Bool = false,
        location: String? = nil,
        notes: String? = nil,
        url: URL? = nil,
        meetingLink: MeetingLink? = nil,
        attendees: [EventAttendee] = [],
        currentUserStatus: AttendeeStatus = .unknown,
        isFreeAvailability: Bool = false,
        isBirthday: Bool = false,
        isReminder: Bool = false
    ) {
        self.id = id
        self.eventIdentifier = eventIdentifier
        self.calendarID = calendarID
        self.calendarTitle = calendarTitle
        self.accountTitle = accountTitle
        self.calendarColor = calendarColor
        self.title = title
        self.startDate = startDate
        self.endDate = endDate
        self.isAllDay = isAllDay
        self.location = location
        self.notes = notes
        self.url = url
        self.meetingLink = meetingLink
        self.attendees = attendees
        self.currentUserStatus = currentUserStatus
        self.isFreeAvailability = isFreeAvailability
        self.isBirthday = isBirthday
        self.isReminder = isReminder
    }

    /// True for events from a Birthdays calendar/contact or whose title mentions a birthday.
    public var isBirthdayEvent: Bool {
        if isBirthday {
            return true
        }
        return calendarTitle.localizedCaseInsensitiveContains("birthday")
            || title.localizedCaseInsensitiveContains("birthday")
    }

    /// True for reminder/task items synced into a calendar (e.g. Apple/Google Reminders or Tasks).
    public var isReminderEvent: Bool {
        if isReminder {
            return true
        }
        let normalizedCalendar = calendarTitle.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if normalizedCalendar == "reminders"
            || normalizedCalendar == "reminder"
            || normalizedCalendar == "tasks"
            || normalizedCalendar == "task"
            || normalizedCalendar.contains("reminder") {
            return true
        }
        return false
    }

    /// Produces a deterministic occurrence identifier for an event.
    ///
    /// Uses `eventIdentifier` plus the occurrence's `startDate` timestamp when available so
    /// recurring event occurrences remain distinct. When `eventIdentifier` is `nil` or empty,
    /// deterministically derives a stable fallback key from `calendarID`, `title`, and `startDate`
    /// so open event detail sheets stay synced across refreshes.
    public static func makeOccurrenceID(
        eventIdentifier: String?,
        startDate: Date,
        calendarID: String,
        title: String
    ) -> String {
        let timestamp = Int(startDate.timeIntervalSince1970)
        if let rawID = eventIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines), !rawID.isEmpty {
            return "\(rawID)@\(timestamp)"
        }
        let normalizedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return "fallback|\(calendarID)|\(normalizedTitle)@\(timestamp)"
    }
}
