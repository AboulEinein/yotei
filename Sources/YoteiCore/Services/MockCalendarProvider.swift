import Foundation

/// Well-known calendar identifiers used by `MockCalendarProvider` for predictable seeding and previews.
public enum MockCalendarIDs {
    public static let personal = "mock-cal-personal"
    public static let family = "mock-cal-family"
    public static let birthdays = "mock-cal-birthdays"
    public static let reminders = "mock-cal-reminders"
    public static let work = "mock-cal-work"
    public static let productTeam = "mock-cal-product"
    public static let engineering = "mock-cal-engineering"
    public static let clientSyncs = "mock-cal-clients"
}

/// Deterministic mock calendar provider with 3 accounts, 8 calendars, and realistic events across the month.
public final class MockCalendarProvider: CalendarProvider, Sendable {
    public let referenceDate: Date
    public let calendar: Calendar
    private let simulatedAuthStatus: CalendarAuthorizationStatus

    public init(
        referenceDate: Date = Date(),
        calendar: Calendar = .current,
        authorizationStatus: CalendarAuthorizationStatus = .authorized
    ) {
        self.referenceDate = referenceDate
        self.calendar = calendar
        self.simulatedAuthStatus = authorizationStatus
    }

    public var authorizationStatus: CalendarAuthorizationStatus {
        simulatedAuthStatus
    }

    public func requestAccess() async -> Bool {
        simulatedAuthStatus == .authorized || simulatedAuthStatus == .notDetermined
    }

    public func fetchAccounts() async -> [CalendarAccount] {
        Self.mockAccounts
    }

    public func fetchCalendars() async -> [YoteiCalendar] {
        Self.mockCalendars
    }

    public func fetchEvents(from startDate: Date, to endDate: Date) async -> [CalendarEvent] {
        let all = buildEvents()
        return all.filter { event in
            if event.endDate <= event.startDate {
                return event.startDate >= startDate && event.startDate < endDate
            }
            return event.startDate < endDate && event.endDate > startDate
        }
    }

    public var changesStream: AsyncStream<Void> {
        AsyncStream { continuation in
            continuation.onTermination = { _ in }
        }
    }

    // MARK: - Static Accounts & Calendars

    public static let mockAccounts: [CalendarAccount] = [
        CalendarAccount(id: "mock-acc-icloud", title: "iCloud", type: .calDAV),
        CalendarAccount(id: "mock-acc-google", title: "Google (Work)", type: .calDAV),
        CalendarAccount(id: "mock-acc-exchange", title: "Exchange", type: .exchange)
    ]

    public static let mockCalendars: [YoteiCalendar] = [
        YoteiCalendar(
            id: MockCalendarIDs.personal,
            title: "Personal",
            accountID: "mock-acc-icloud",
            accountTitle: "iCloud",
            color: .blue
        ),
        YoteiCalendar(
            id: MockCalendarIDs.family,
            title: "Family",
            accountID: "mock-acc-icloud",
            accountTitle: "iCloud",
            color: .green
        ),
        YoteiCalendar(
            id: MockCalendarIDs.birthdays,
            title: "Birthdays",
            accountID: "mock-acc-icloud",
            accountTitle: "iCloud",
            color: .pink,
            isSubscribed: false,
            isImmutable: true
        ),
        YoteiCalendar(
            id: MockCalendarIDs.reminders,
            title: "Reminders",
            accountID: "mock-acc-icloud",
            accountTitle: "iCloud",
            color: .red
        ),
        YoteiCalendar(
            id: MockCalendarIDs.work,
            title: "Work",
            accountID: "mock-acc-google",
            accountTitle: "Google (Work)",
            color: .indigo
        ),
        YoteiCalendar(
            id: MockCalendarIDs.productTeam,
            title: "Product Team",
            accountID: "mock-acc-google",
            accountTitle: "Google (Work)",
            color: .purple
        ),
        YoteiCalendar(
            id: MockCalendarIDs.engineering,
            title: "Engineering",
            accountID: "mock-acc-google",
            accountTitle: "Google (Work)",
            color: .teal
        ),
        YoteiCalendar(
            id: MockCalendarIDs.clientSyncs,
            title: "Client Syncs",
            accountID: "mock-acc-exchange",
            accountTitle: "Exchange",
            color: .orange
        )
    ]

    // MARK: - Event Generation

    private func buildEvents() -> [CalendarEvent] {
        let calMap = Dictionary(uniqueKeysWithValues: Self.mockCalendars.map { ($0.id, $0) })
        let todayStart = calendar.startOfDay(for: referenceDate)

        func makeEvent(
            id: String,
            calendarID: String,
            title: String,
            start: Date,
            end: Date,
            isAllDay: Bool = false,
            location: String? = nil,
            notes: String? = nil,
            url: URL? = nil,
            attendees: [EventAttendee] = [],
            currentUserStatus: AttendeeStatus = .accepted,
            isFree: Bool = false,
            isBirthday: Bool = false,
            isReminder: Bool = false
        ) -> CalendarEvent {
            let cal = calMap[calendarID]!
            let link = MeetingLinkParser.detect(url: url, location: location, notes: notes)
            return CalendarEvent(
                id: id,
                eventIdentifier: id,
                calendarID: cal.id,
                calendarTitle: cal.title,
                accountTitle: cal.accountTitle,
                calendarColor: cal.color,
                title: title,
                startDate: start,
                endDate: end,
                isAllDay: isAllDay,
                location: location,
                notes: notes,
                url: url,
                meetingLink: link,
                attendees: attendees,
                currentUserStatus: currentUserStatus,
                isFreeAvailability: isFree,
                isBirthday: isBirthday,
                isReminder: isReminder
            )
        }

        func dayOffset(_ days: Int, hour: Int = 0, minute: Int = 0) -> Date {
            let shifted = calendar.date(byAdding: .day, value: days, to: todayStart) ?? todayStart
            return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: shifted) ?? shifted
        }

        let zoomDesignURL = URL(string: "https://acme.zoom.us/j/94827163542?pwd=yotei")!
        let meetArchURL = URL(string: "https://meet.google.com/kqp-mvwx-zrb")!
        let teamsClientURL = URL(string: "https://teams.microsoft.com/l/meetup-join/19%3ameeting_yotei42/0")!
        let webexKickoffURL = URL(string: "https://acmecorp.webex.com/meet/sarah.chen")!
        let facetimeMomURL = URL(string: "https://facetime.apple.com/join#v=1&p=yotei-family")!

        var items: [CalendarEvent] = [
            // Today: Multi-day all-day event (3 days: today, +1, +2; exclusive midnight end)
            makeEvent(
                id: "mock-evt-offsite",
                calendarID: MockCalendarIDs.work,
                title: "Q4 Offsite Planning",
                start: dayOffset(0),
                end: dayOffset(3),
                isAllDay: true,
                location: "San Francisco HQ",
                notes: "Annual roadmap alignment across product and engineering."
            ),

            // Today: Past event
            makeEvent(
                id: "mock-evt-standup",
                calendarID: MockCalendarIDs.engineering,
                title: "Morning Standup",
                start: referenceDate.addingTimeInterval(-90 * 60),
                end: referenceDate.addingTimeInterval(-60 * 60),
                location: "Google Meet",
                notes: "Daily sync: https://meet.google.com/abc-defg-hij",
                attendees: [
                    EventAttendee(id: "u-me", name: "You", email: "you@company.com", status: .accepted, isCurrentUser: true),
                    EventAttendee(id: "u-1", name: "Marcus Chen", email: "marcus@company.com", status: .accepted),
                    EventAttendee(id: "u-2", name: "Priya Patel", email: "priya@company.com", status: .accepted)
                ]
            ),

            // Today: In-progress event
            makeEvent(
                id: "mock-evt-arch",
                calendarID: MockCalendarIDs.engineering,
                title: "Architecture Deep Dive",
                start: referenceDate.addingTimeInterval(-20 * 60),
                end: referenceDate.addingTimeInterval(25 * 60),
                location: meetArchURL.absoluteString,
                notes: "Reviewing EventKit sync pipeline and caching invariants.",
                url: meetArchURL,
                attendees: [
                    EventAttendee(id: "u-me", name: "You", email: "you@company.com", status: .accepted, isCurrentUser: true),
                    EventAttendee(id: "u-3", name: "Elena Rostova", email: "elena@company.com", status: .accepted),
                    EventAttendee(id: "u-4", name: "Devon Brooks", email: "devon@company.com", status: .tentative),
                    EventAttendee(id: "u-5", name: "Kenji Sato", email: "kenji@company.com", status: .accepted)
                ]
            ),

            // Today: Imminent event (14 min away, Zoom)
            makeEvent(
                id: "mock-evt-design",
                calendarID: MockCalendarIDs.productTeam,
                title: "Design Review",
                start: referenceDate.addingTimeInterval(14 * 60),
                end: referenceDate.addingTimeInterval(59 * 60),
                location: "Zoom",
                notes: "Agenda:\n1. Popover spacing & typography\n2. Menu bar privacy mode\n\nJoin: \(zoomDesignURL.absoluteString)",
                url: zoomDesignURL,
                attendees: [
                    EventAttendee(id: "u-me", name: "You", email: "you@company.com", status: .accepted, isCurrentUser: true),
                    EventAttendee(id: "u-6", name: "Maya Lin", email: "maya@company.com", status: .accepted),
                    EventAttendee(id: "u-7", name: "Liam O'Connor", email: "liam@company.com", status: .accepted),
                    EventAttendee(id: "u-8", name: "Sofia Morales", email: "sofia@company.com", status: .pending)
                ]
            ),

            // Today: Declined event
            makeEvent(
                id: "mock-evt-declined",
                calendarID: MockCalendarIDs.work,
                title: "Optional Company Town Hall",
                start: referenceDate.addingTimeInterval(65 * 60),
                end: referenceDate.addingTimeInterval(125 * 60),
                notes: "Recording will be shared afterward.",
                attendees: [
                    EventAttendee(id: "u-me", name: "You", email: "you@company.com", status: .declined, isCurrentUser: true)
                ],
                currentUserStatus: .declined
            ),

            // Today: Upcoming client call (Teams)
            makeEvent(
                id: "mock-evt-client",
                calendarID: MockCalendarIDs.clientSyncs,
                title: "Client Roadmap Sync",
                start: referenceDate.addingTimeInterval(135 * 60),
                end: referenceDate.addingTimeInterval(180 * 60),
                location: "Microsoft Teams",
                notes: "Quarterly milestone review.\n\(teamsClientURL.absoluteString)",
                url: teamsClientURL,
                attendees: [
                    EventAttendee(id: "u-me", name: "You", email: "you@company.com", status: .accepted, isCurrentUser: true),
                    EventAttendee(id: "u-9", name: "Claire Bennett", email: "claire@client.io", status: .accepted),
                    EventAttendee(id: "u-10", name: "Noah Alvarez", email: "noah@client.io", status: .accepted)
                ]
            ),

            // Today: Reminder (zero-duration point-in-time task at 1:00 PM)
            makeEvent(
                id: "mock-evt-reminder",
                calendarID: MockCalendarIDs.reminders,
                title: "Renew passport appointment",
                start: dayOffset(0, hour: 13, minute: 0),
                end: dayOffset(0, hour: 13, minute: 0),
                notes: "Bring old passport and confirmation number.",
                isReminder: true
            ),

            // Today: Personal evening event
            makeEvent(
                id: "mock-evt-dinner",
                calendarID: MockCalendarIDs.personal,
                title: "Dinner with Sarah",
                start: referenceDate.addingTimeInterval(240 * 60),
                end: referenceDate.addingTimeInterval(330 * 60),
                location: "Nopa, 560 Divisadero St",
                notes: "Reservation under Alex for 2."
            ),

            // Tomorrow (+1)
            makeEvent(
                id: "mock-evt-1on1",
                calendarID: MockCalendarIDs.work,
                title: "1:1 with Elena",
                start: dayOffset(1, hour: 10, minute: 0),
                end: dayOffset(1, hour: 10, minute: 30),
                url: URL(string: "https://zoom.us/j/81234567890")
            ),
            makeEvent(
                id: "mock-evt-dentist",
                calendarID: MockCalendarIDs.family,
                title: "Pediatrician Checkup",
                start: dayOffset(1, hour: 14, minute: 30),
                end: dayOffset(1, hour: 15, minute: 30),
                location: "UCSF Mission Bay"
            ),

            // +2 days
            makeEvent(
                id: "mock-evt-sprint",
                calendarID: MockCalendarIDs.productTeam,
                title: "Sprint Planning",
                start: dayOffset(2, hour: 11, minute: 0),
                end: dayOffset(2, hour: 12, minute: 0),
                url: URL(string: "https://meet.google.com/xyz-abcd-efg")
            ),
            makeEvent(
                id: "mock-evt-birthday",
                calendarID: MockCalendarIDs.birthdays,
                title: "Maya's Birthday",
                start: dayOffset(2),
                end: dayOffset(3),
                isAllDay: true,
                isBirthday: true
            ),
            makeEvent(
                id: "mock-evt-birthday-2",
                calendarID: MockCalendarIDs.birthdays,
                title: "Liam's Birthday",
                start: dayOffset(2),
                end: dayOffset(3),
                isAllDay: true,
                isBirthday: true
            ),

            // +3 days
            makeEvent(
                id: "mock-evt-webex",
                calendarID: MockCalendarIDs.clientSyncs,
                title: "Acme Corp Kickoff",
                start: dayOffset(3, hour: 9, minute: 30),
                end: dayOffset(3, hour: 10, minute: 30),
                url: webexKickoffURL
            ),
            makeEvent(
                id: "mock-evt-facetime",
                calendarID: MockCalendarIDs.personal,
                title: "FaceTime with Mom",
                start: dayOffset(3, hour: 18, minute: 0),
                end: dayOffset(3, hour: 18, minute: 45),
                url: facetimeMomURL
            ),

            // +5 days (4 distinct calendars on one day to exercise 3-dot cap)
            makeEvent(
                id: "mock-evt-busy-1",
                calendarID: MockCalendarIDs.work,
                title: "Quarterly Review",
                start: dayOffset(5, hour: 9, minute: 0),
                end: dayOffset(5, hour: 10, minute: 0)
            ),
            makeEvent(
                id: "mock-evt-busy-2",
                calendarID: MockCalendarIDs.engineering,
                title: "Release Readiness",
                start: dayOffset(5, hour: 11, minute: 0),
                end: dayOffset(5, hour: 12, minute: 0)
            ),
            makeEvent(
                id: "mock-evt-busy-3",
                calendarID: MockCalendarIDs.clientSyncs,
                title: "Enterprise Demo",
                start: dayOffset(5, hour: 14, minute: 0),
                end: dayOffset(5, hour: 15, minute: 0)
            ),
            makeEvent(
                id: "mock-evt-busy-4",
                calendarID: MockCalendarIDs.personal,
                title: "Climbing Gym",
                start: dayOffset(5, hour: 18, minute: 30),
                end: dayOffset(5, hour: 20, minute: 0)
            )
        ]

        // Add distributed events earlier and later in the month for rich month-grid indicators.
        let extraDays: [(Int, String, String, Int)] = [
            (-9, MockCalendarIDs.work, "Roadmap Kickoff", 10),
            (-7, MockCalendarIDs.personal, "Coffee with Alex", 9),
            (-5, MockCalendarIDs.productTeam, "UX Crit", 15),
            (-3, MockCalendarIDs.family, "Family Brunch", 11),
            (-2, MockCalendarIDs.engineering, "Incident Retro", 14),
            (-1, MockCalendarIDs.clientSyncs, "Partner Check-in", 13),
            (7, MockCalendarIDs.work, "All Hands", 10),
            (9, MockCalendarIDs.family, "School Recital", 17),
            (11, MockCalendarIDs.productTeam, "Beta Launch Go/No-Go", 11),
            (14, MockCalendarIDs.personal, "Flight to Tokyo", 13)
        ]

        for (offset, calID, title, hour) in extraDays {
            items.append(
                makeEvent(
                    id: "mock-evt-spread-\(offset)",
                    calendarID: calID,
                    title: title,
                    start: dayOffset(offset, hour: hour, minute: 0),
                    end: dayOffset(offset, hour: hour + 1, minute: 0)
                )
            )
        }

        return items
    }
}
