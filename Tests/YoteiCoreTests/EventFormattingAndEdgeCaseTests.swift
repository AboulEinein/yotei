import Foundation
import Testing
@testable import YoteiCore

@Suite("EventFormatting & Edge Cases")
struct EventFormattingAndEdgeCaseTests {
    private static func utcCalendar() -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }

    private static func makeDate(
        _ year: Int,
        _ month: Int,
        _ day: Int,
        hour: Int = 0,
        minute: Int = 0,
        second: Int = 0
    ) -> Date {
        let cal = utcCalendar()
        return cal.date(
            from: DateComponents(
                timeZone: cal.timeZone,
                year: year,
                month: month,
                day: day,
                hour: hour,
                minute: minute,
                second: second
            )
        )!
    }

    private static func normalizeSpaces(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\u{202F}", with: " ")
            .replacingOccurrences(of: "\u{00A0}", with: " ")
    }

    private static func makeEvent(
        id: String = UUID().uuidString,
        calendarID: String = "work",
        calendarTitle: String = "Work",
        accountTitle: String = "Google (Work)",
        title: String,
        start: Date,
        end: Date,
        isAllDay: Bool = false
    ) -> CalendarEvent {
        CalendarEvent(
            id: id,
            eventIdentifier: id,
            calendarID: calendarID,
            calendarTitle: calendarTitle,
            accountTitle: accountTitle,
            calendarColor: .indigo,
            title: title,
            startDate: start,
            endDate: end,
            isAllDay: isAllDay
        )
    }

    // MARK: - EventFormatting.timeRange & compactTime

    @Test("timeRange collapses repeated AM/PM on same-day events in en_US")
    func timeRangeSameDayAMPMCollapse() {
        let cal = Self.utcCalendar()
        let usLocale = Locale(identifier: "en_US")

        let start = Self.makeDate(2026, 12, 14, hour: 9, minute: 0)
        let end = Self.makeDate(2026, 12, 14, hour: 10, minute: 30)
        let formatted = Self.normalizeSpaces(
            EventFormatting.timeRange(startDate: start, endDate: end, calendar: cal, locale: usLocale)
        )

        #expect(formatted.contains("9:00"))
        #expect(formatted.contains("10:30 AM"))
        #expect(formatted.components(separatedBy: "AM").count - 1 == 1)
        #expect(!formatted.contains("PM"))
    }

    @Test("timeRange keeps both AM and PM when spanning noon in en_US")
    func timeRangeCrossNoon() {
        let cal = Self.utcCalendar()
        let usLocale = Locale(identifier: "en_US")

        let start = Self.makeDate(2026, 12, 14, hour: 11, minute: 20)
        let end = Self.makeDate(2026, 12, 14, hour: 12, minute: 20)
        let formatted = Self.normalizeSpaces(
            EventFormatting.timeRange(startDate: start, endDate: end, calendar: cal, locale: usLocale)
        )

        #expect(formatted.contains("11:20 AM"))
        #expect(formatted.contains("12:20 PM"))
    }

    @Test("timeRange and compactTime honor 24-hour locales")
    func timeRange24HourLocales() {
        let cal = Self.utcCalendar()
        let start = Self.makeDate(2026, 12, 14, hour: 14, minute: 15)
        let end = Self.makeDate(2026, 12, 14, hour: 15, minute: 45)

        for localeID in ["en_GB", "de_DE"] {
            let locale = Locale(identifier: localeID)
            let range = Self.normalizeSpaces(
                EventFormatting.timeRange(startDate: start, endDate: end, calendar: cal, locale: locale)
            )
            let compact = Self.normalizeSpaces(
                EventFormatting.compactTime(start, calendar: cal, locale: locale)
            )
            #expect(range.contains("14:15"))
            #expect(range.contains("15:45"))
            #expect(!range.contains("AM") && !range.contains("PM"))
            #expect(compact == "14:15")
        }
    }

    @Test("timeRange formats cross-midnight events without injecting dates")
    func timeRangeCrossMidnight() {
        let cal = Self.utcCalendar()
        let usLocale = Locale(identifier: "en_US")

        let start = Self.makeDate(2026, 12, 14, hour: 23, minute: 0)
        let end = Self.makeDate(2026, 12, 15, hour: 1, minute: 0)
        let formatted = Self.normalizeSpaces(
            EventFormatting.timeRange(startDate: start, endDate: end, calendar: cal, locale: usLocale)
        )

        #expect(formatted == "11:00 PM – 1:00 AM")
        #expect(!formatted.contains("Dec"))
        #expect(!formatted.contains("2026"))
        #expect(!formatted.contains("14"))
        #expect(!formatted.contains("15"))
    }

    // MARK: - EventFormatting.filteredLocation

    @Test("filteredLocation suppresses boilerplate video labels only when a meeting link is present")
    func filteredLocationBoilerplateBehavior() {
        let boilerplateSamples = [
            "Microsoft Teams Meeting",
            "  microsoft teams  ",
            "Zoom",
            "Zoom Meeting",
            "Google Meet",
            "Webex",
            "FaceTime"
        ]

        for sample in boilerplateSamples {
            #expect(EventFormatting.filteredLocation(location: sample, hasMeetingLink: true) == nil)
            #expect(
                EventFormatting.filteredLocation(location: sample, hasMeetingLink: false)
                    == sample.trimmingCharacters(in: .whitespacesAndNewlines)
            )
        }
    }

    @Test("filteredLocation strips raw URLs and empty text while preserving trimmed physical addresses")
    func filteredLocationURLsAndPhysicalAddresses() {
        #expect(EventFormatting.filteredLocation(location: nil, hasMeetingLink: false) == nil)
        #expect(EventFormatting.filteredLocation(location: "   \n\t  ", hasMeetingLink: false) == nil)
        #expect(EventFormatting.filteredLocation(location: "https://meet.google.com/abc-defg-hij", hasMeetingLink: true) == nil)
        #expect(EventFormatting.filteredLocation(location: "http://zoom.us/j/123456", hasMeetingLink: false) == nil)
        #expect(EventFormatting.filteredLocation(location: "  HTTPS://teams.microsoft.com/l/meetup-join/xyz ", hasMeetingLink: false) == nil)

        #expect(
            EventFormatting.filteredLocation(location: "  Nopa, 560 Divisadero St  ", hasMeetingLink: true)
                == "Nopa, 560 Divisadero St"
        )
        #expect(
            EventFormatting.filteredLocation(location: "Conference Room 4B", hasMeetingLink: false)
                == "Conference Room 4B"
        )
        #expect(
            EventFormatting.filteredLocation(location: "Zoom HQ, San Jose", hasMeetingLink: true)
                == "Zoom HQ, San Jose"
        )
    }

    // MARK: - ScheduleEngine Lookahead & Boundary Edge Cases

    @Test("ScheduleEngine includes event starting at exact now + lookaheadHours and excludes +1s past boundary")
    func lookaheadExactBoundary() {
        let cal = Self.utcCalendar()
        let now = Self.makeDate(2026, 12, 14, hour: 10, minute: 0, second: 0)
        let allSet = CalendarSet.makeAllCalendars()
        let prefs = YoteiPreferences(menuBarLookaheadHours: 8)

        let exactBoundaryEvent = Self.makeEvent(
            id: "exact-boundary",
            title: "Exact 8h Event",
            start: Self.makeDate(2026, 12, 14, hour: 18, minute: 0, second: 0),
            end: Self.makeDate(2026, 12, 14, hour: 19, minute: 0, second: 0)
        )
        let oneSecondPastEvent = Self.makeEvent(
            id: "past-boundary",
            title: "8h + 1s Event",
            start: Self.makeDate(2026, 12, 14, hour: 18, minute: 0, second: 1),
            end: Self.makeDate(2026, 12, 14, hour: 19, minute: 0, second: 1)
        )

        let exactState = ScheduleEngine.selectMenuBarNextEvent(
            events: [exactBoundaryEvent],
            sets: [allSet],
            activeSetID: allSet.id,
            preferences: prefs,
            now: now,
            isScreenSharing: false,
            calendar: cal
        )
        #expect(exactState.tickerEvent?.event.id == "exact-boundary")
        #expect(exactState.tickerEvent?.countdownText == "in 8h")

        let pastBoundaryState = ScheduleEngine.selectMenuBarNextEvent(
            events: [oneSecondPastEvent],
            sets: [allSet],
            activeSetID: allSet.id,
            preferences: prefs,
            now: now,
            isScreenSharing: false,
            calendar: cal
        )
        #expect(pastBoundaryState == .noUpcomingEvent)
    }

    @Test("Event ending at exact now is treated as past and not in progress")
    func eventEndingAtExactNowIsPast() {
        let cal = Self.utcCalendar()
        let now = Self.makeDate(2026, 12, 14, hour: 10, minute: 0, second: 0)
        let allSet = CalendarSet.makeAllCalendars()

        let endingNow = Self.makeEvent(
            id: "ending-now",
            title: "Finished Standup",
            start: Self.makeDate(2026, 12, 14, hour: 9, minute: 30, second: 0),
            end: now
        )

        #expect(ScheduleEngine.eventTimeState(for: endingNow, now: now, calendar: cal) == .past)

        let tickerState = ScheduleEngine.selectMenuBarNextEvent(
            events: [endingNow],
            sets: [allSet],
            activeSetID: allSet.id,
            preferences: YoteiPreferences(),
            now: now,
            isScreenSharing: false,
            calendar: cal
        )
        #expect(tickerState == .noUpcomingEvent)
    }

    // MARK: - YoteiStore Resilience

    private final class StubCalendarProvider: CalendarProvider, Sendable {
        let stubAccounts: [CalendarAccount]
        let stubCalendars: [YoteiCalendar]
        let stubEvents: [CalendarEvent]

        init(
            accounts: [CalendarAccount],
            calendars: [YoteiCalendar],
            events: [CalendarEvent]
        ) {
            self.stubAccounts = accounts
            self.stubCalendars = calendars
            self.stubEvents = events
        }

        var authorizationStatus: CalendarAuthorizationStatus { .authorized }

        func requestAccess() async -> Bool { true }
        func fetchAccounts() async -> [CalendarAccount] { stubAccounts }
        func fetchCalendars() async -> [YoteiCalendar] { stubCalendars }
        func fetchEvents(from startDate: Date, to endDate: Date) async -> [CalendarEvent] { stubEvents }
        var changesStream: AsyncStream<Void> {
            AsyncStream { continuation in
                continuation.onTermination = { _ in }
            }
        }
    }

    @Test("eventSymbolName falls back cleanly when an event belongs to a deleted or missing calendar")
    @MainActor
    func deletedCalendarFallback() async {
        let cal = Self.utcCalendar()
        let anchor = Self.makeDate(2026, 12, 14, hour: 10, minute: 0)

        let accounts = [
            CalendarAccount(id: "acc-icloud", title: "iCloud", type: .calDAV),
            CalendarAccount(id: "acc-work", title: "Acme Corp", type: .calDAV)
        ]
        let calendars = [
            YoteiCalendar(id: "cal-icloud", title: "Personal", accountID: "acc-icloud", accountTitle: "iCloud", color: .blue),
            YoteiCalendar(id: "cal-work", title: "Work", accountID: "acc-work", accountTitle: "Acme Corp", color: .indigo)
        ]

        let provider = StubCalendarProvider(accounts: accounts, calendars: calendars, events: [])
        let setStore = CalendarSetStore(storageURL: nil)
        let store = YoteiStore(
            calendarProvider: provider,
            setStore: setStore,
            screenSharingMonitor: ScreenSharingMonitor(detector: { false }),
            calendar: cal,
            initialDate: anchor
        )
        await store.refresh()
        #expect(store.shouldShowAccountIcons == true)

        // Event referencing a deleted calendar whose account title still matches an existing account
        let orphanKnownAccountEvent = Self.makeEvent(
            id: "orphan-1",
            calendarID: "cal-deleted-1",
            calendarTitle: "Old Work",
            accountTitle: "Acme Corp",
            title: "Legacy Meeting",
            start: anchor,
            end: anchor.addingTimeInterval(3600)
        )
        #expect(store.eventSymbolName(for: orphanKnownAccountEvent) == "briefcase.fill")

        // Account override still applies when matched by account title
        store.setAccountIcon("building.2.fill", forAccountID: "acc-work")
        #expect(store.eventSymbolName(for: orphanKnownAccountEvent) == "building.2.fill")

        // Event referencing both a deleted calendar AND an unknown account falls back to smart default
        let orphanUnknownAccountEvent = Self.makeEvent(
            id: "orphan-2",
            calendarID: "cal-deleted-2",
            calendarTitle: "Deleted",
            accountTitle: "Unknown Account",
            title: "Orphan Event",
            start: anchor,
            end: anchor.addingTimeInterval(3600)
        )
        #expect(store.eventSymbolName(for: orphanUnknownAccountEvent) == "calendar")
    }

    @Test("Duplicate calendar names across different accounts keep independent calendarIcons overrides by calendarID")
    @MainActor
    func duplicateCalendarNamesKeepIndependentOverrides() async {
        let cal = Self.utcCalendar()
        let anchor = Self.makeDate(2026, 12, 14, hour: 10, minute: 0)

        let accounts = [
            CalendarAccount(id: "acc-icloud", title: "iCloud", type: .calDAV),
            CalendarAccount(id: "acc-work", title: "Google (Work)", type: .calDAV)
        ]
        let calendars = [
            YoteiCalendar(id: "cal-icloud-shared", title: "Shared", accountID: "acc-icloud", accountTitle: "iCloud", color: .blue),
            YoteiCalendar(id: "cal-work-shared", title: "Shared", accountID: "acc-work", accountTitle: "Google (Work)", color: .indigo)
        ]

        let icloudEvent = Self.makeEvent(
            id: "evt-icloud",
            calendarID: "cal-icloud-shared",
            calendarTitle: "Shared",
            accountTitle: "iCloud",
            title: "Family Errands",
            start: anchor,
            end: anchor.addingTimeInterval(3600)
        )
        let workEvent = Self.makeEvent(
            id: "evt-work",
            calendarID: "cal-work-shared",
            calendarTitle: "Shared",
            accountTitle: "Google (Work)",
            title: "Partner Sync",
            start: anchor,
            end: anchor.addingTimeInterval(3600)
        )

        let provider = StubCalendarProvider(
            accounts: accounts,
            calendars: calendars,
            events: [icloudEvent, workEvent]
        )
        let setStore = CalendarSetStore(storageURL: nil)
        let store = YoteiStore(
            calendarProvider: provider,
            setStore: setStore,
            screenSharingMonitor: ScreenSharingMonitor(detector: { false }),
            calendar: cal,
            initialDate: anchor
        )
        await store.refresh()

        // Initially inherit each account's smart default icon
        #expect(store.eventSymbolName(for: icloudEvent) == "house.fill")
        #expect(store.eventSymbolName(for: workEvent) == "briefcase.fill")

        // Override only the iCloud "Shared" calendar
        store.setCalendarIcon("heart.fill", forCalendarID: "cal-icloud-shared")
        #expect(store.eventSymbolName(for: icloudEvent) == "heart.fill")
        #expect(store.eventSymbolName(for: workEvent) == "briefcase.fill")

        // Set independent override on the Google (Work) "Shared" calendar
        store.setCalendarIcon("laptopcomputer", forCalendarID: "cal-work-shared")
        #expect(store.eventSymbolName(for: icloudEvent) == "heart.fill")
        #expect(store.eventSymbolName(for: workEvent) == "laptopcomputer")

        // Force dot-only on one without affecting the other
        store.setCalendarIcon("", forCalendarID: "cal-icloud-shared")
        #expect(store.eventSymbolName(for: icloudEvent) == nil)
        #expect(store.eventSymbolName(for: workEvent) == "laptopcomputer")
    }

    // MARK: - CalendarColor Vibrancy & Luminance

    private static func saturationAndBrightness(of color: CalendarColor) -> (s: Double, b: Double) {
        let maxVal = max(color.red, max(color.green, color.blue))
        let minVal = min(color.red, min(color.green, color.blue))
        let delta = maxVal - minVal
        let saturation = maxVal > 0 ? delta / maxVal : 0
        return (saturation, maxVal)
    }

    @Test("CalendarColor.adjusted boosts saturation/brightness for balanced & vibrant while leaving subtle unchanged, and relativeLuminance separates bright yellow from dark purple")
    func calendarColorAdjustedAndLuminance() {
        // Muted dusty blue (low-mid saturation, mid brightness)
        let mutedBlue = CalendarColor(red: 0.42, green: 0.50, blue: 0.62)
        let baseHSB = Self.saturationAndBrightness(of: mutedBlue)

        // Subtle returns exact same color
        #expect(mutedBlue.adjusted(for: .subtle, isDarkMode: true) == mutedBlue)
        #expect(mutedBlue.adjusted(for: .subtle, isDarkMode: false) == mutedBlue)

        // Dark mode: balanced and vibrant progressively boost saturation and brightness
        let balancedDark = mutedBlue.adjusted(for: .balanced, isDarkMode: true)
        let vibrantDark = mutedBlue.adjusted(for: .vibrant, isDarkMode: true)
        let balancedDarkHSB = Self.saturationAndBrightness(of: balancedDark)
        let vibrantDarkHSB = Self.saturationAndBrightness(of: vibrantDark)

        #expect(balancedDarkHSB.s > baseHSB.s)
        #expect(vibrantDarkHSB.s > balancedDarkHSB.s)
        #expect(balancedDarkHSB.b > baseHSB.b)
        #expect(vibrantDarkHSB.b > balancedDarkHSB.b)

        // Light mode: boosts saturation while keeping brightness rich/deep (capped for crisp white pill text)
        let lightPastel = CalendarColor(red: 0.65, green: 0.80, blue: 0.95)
        let balancedLight = lightPastel.adjusted(for: .balanced, isDarkMode: false)
        let vibrantLight = lightPastel.adjusted(for: .vibrant, isDarkMode: false)
        let balancedLightHSB = Self.saturationAndBrightness(of: balancedLight)
        let vibrantLightHSB = Self.saturationAndBrightness(of: vibrantLight)

        #expect(balancedLightHSB.s >= 0.579)
        #expect(vibrantLightHSB.s >= 0.739)
        #expect(balancedLightHSB.b <= 0.781)
        #expect(vibrantLightHSB.b <= 0.721)

        // Relative luminance distinguishes bright yellow from dark purple
        let brightYellow = CalendarColor(red: 0.99, green: 0.92, blue: 0.20)
        let darkPurple = CalendarColor(red: 0.35, green: 0.16, blue: 0.62)
        #expect(brightYellow.relativeLuminance > 0.72)
        #expect(darkPurple.relativeLuminance < 0.35)
    }

    @Test("Light Mode vibrant keeps orange and pink bright and on-hue instead of rust and maroon")
    func lightModeVibrantKeepsWarmColorsRecognizable() {
        for source in [CalendarColor.orange, .pink] {
            let adjusted = source.adjusted(for: .vibrant, isDarkMode: false)
            #expect(abs(Self.saturationAndBrightness(of: adjusted).b - 0.82) < 0.001)
            #expect(Self.saturationAndBrightness(of: adjusted).s >= Self.saturationAndBrightness(of: source).s)
            #expect(abs(adjusted.nsColor.hueComponent - source.nsColor.hueComponent) < 0.005)
        }
    }

    // MARK: - Reminder Detection & Single-Time Formatting

    @Test("CalendarEvent.isReminderEvent detects explicit flag and reminder/task calendars while ignoring regular calendars")
    func reminderEventDetection() {
        let t = Self.makeDate(2026, 12, 14, hour: 13, minute: 0)

        let explicitFlag = CalendarEvent(
            id: "r1",
            eventIdentifier: "r1",
            calendarID: "cal-1",
            calendarTitle: "Personal",
            accountTitle: "iCloud",
            calendarColor: .red,
            title: "Buy milk",
            startDate: t,
            endDate: t,
            isReminder: true
        )
        let remindersCal = Self.makeEvent(
            id: "r2",
            calendarTitle: "Reminders",
            title: "Renew passport",
            start: t,
            end: t
        )
        let tasksCal = Self.makeEvent(
            id: "r3",
            calendarTitle: "  Tasks  ",
            title: "Submit expense report",
            start: t,
            end: t
        )
        let googleRemindersCal = Self.makeEvent(
            id: "r4",
            calendarTitle: "Google Reminders",
            title: "Call dentist",
            start: t,
            end: t
        )
        let regularCal = Self.makeEvent(
            id: "e1",
            calendarTitle: "Work",
            title: "Design Review",
            start: t,
            end: t.addingTimeInterval(3600)
        )

        #expect(explicitFlag.isReminderEvent == true)
        #expect(remindersCal.isReminderEvent == true)
        #expect(tasksCal.isReminderEvent == true)
        #expect(googleRemindersCal.isReminderEvent == true)
        #expect(regularCal.isReminderEvent == false)
    }

    @Test("EventFormatting.timeRange formats zero-duration reminders as a single time without a dash range")
    func timeRangeZeroDurationSingleTime() {
        let cal = Self.utcCalendar()
        let usLocale = Locale(identifier: "en_US")
        let ukLocale = Locale(identifier: "en_GB")
        let t = Self.makeDate(2026, 12, 14, hour: 13, minute: 0)

        let usFormatted = Self.normalizeSpaces(
            EventFormatting.timeRange(startDate: t, endDate: t, calendar: cal, locale: usLocale)
        )
        #expect(usFormatted == "1:00 PM")
        #expect(!usFormatted.contains("–"))
        #expect(!usFormatted.contains("-"))

        // Sub-minute duration (< 60s) also collapses to a single timestamp
        let subMinute = Self.normalizeSpaces(
            EventFormatting.timeRange(
                startDate: t,
                endDate: t.addingTimeInterval(30),
                calendar: cal,
                locale: ukLocale
            )
        )
        #expect(subMinute == "13:00")
        #expect(!subMinute.contains("–"))
    }

    // MARK: - Grouped & Ordered Birthdays

    @Test("ScheduleEngine orders non-birthday all-day events alphabetically before grouped birthday events")
    func ordersNonBirthdayAllDayBeforeGroupedBirthdays() {
        let cal = Self.utcCalendar()
        let day = Self.makeDate(2026, 12, 15)
        let nextDay = Self.makeDate(2026, 12, 16)
        let now = Self.makeDate(2026, 12, 15, hour: 9, minute: 0)

        let birthdayZ = CalendarEvent(
            id: "b-z",
            eventIdentifier: "b-z",
            calendarID: "cal-b",
            calendarTitle: "Birthdays",
            accountTitle: "iCloud",
            calendarColor: .pink,
            title: "Zoe's Birthday",
            startDate: day,
            endDate: nextDay,
            isAllDay: true,
            isBirthday: true
        )
        let birthdayA = CalendarEvent(
            id: "b-a",
            eventIdentifier: "b-a",
            calendarID: "cal-b",
            calendarTitle: "Birthdays",
            accountTitle: "iCloud",
            calendarColor: .pink,
            title: "Alex's Birthday",
            startDate: day,
            endDate: nextDay,
            isAllDay: true,
            isBirthday: true
        )
        let regularZ = Self.makeEvent(
            id: "r-z",
            calendarTitle: "Work",
            title: "Year-End Freeze",
            start: day,
            end: nextDay,
            isAllDay: true
        )
        let regularA = Self.makeEvent(
            id: "r-a",
            calendarTitle: "Personal",
            title: "Annual Leave",
            start: day,
            end: nextDay,
            isAllDay: true
        )

        let sections = ScheduleEngine.buildSections(
            selectedDate: day,
            now: now,
            horizonDays: 0,
            events: [birthdayZ, regularZ, birthdayA, regularA],
            calendar: cal
        )

        #expect(sections.count == 1)
        #expect(sections[0].allDayItems.map(\.event.id) == ["r-a", "r-z", "b-a", "b-z"])
    }

    // MARK: - Backward-Compatible calendarColorStyle Persistence

    @Test("Backward-compatible state.json decode defaults calendarColorStyle to vibrant and round-trips subtle and balanced")
    @MainActor
    func calendarColorStyleBackwardCompatiblePersistence() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("yotei-color-style-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let url = dir.appendingPathComponent("state.json")
        let customSetID = UUID()
        let legacyJSON = """
        {
          "activeSetID": "\(customSetID.uuidString)",
          "preferences": {
            "firstWeekday": 1,
            "calendarNameDisplay": "onHover"
          },
          "sets": [
            {
              "id": "\(customSetID.uuidString)",
              "name": "Focus",
              "calendarIDs": ["cal-1"],
              "isAllCalendars": false
            },
            {
              "id": "\(CalendarSet.allCalendarsID.uuidString)",
              "name": "All Calendars",
              "calendarIDs": [],
              "isAllCalendars": true
            }
          ]
        }
        """
        try Data(legacyJSON.utf8).write(to: url, options: .atomic)

        // Legacy decode defaults to .vibrant and preserves Calendar Sets
        let store1 = CalendarSetStore(storageURL: url)
        #expect(store1.sets.count == 2)
        #expect(store1.activeSetID == customSetID)
        #expect(store1.preferences.calendarColorStyle == .vibrant)

        // Round-trip .subtle
        store1.updatePreferences { $0.calendarColorStyle = .subtle }
        let store2 = CalendarSetStore(storageURL: url)
        #expect(store2.preferences.calendarColorStyle == .subtle)

        // Round-trip .balanced
        store2.updatePreferences { $0.calendarColorStyle = .balanced }
        let store3 = CalendarSetStore(storageURL: url)
        #expect(store3.preferences.calendarColorStyle == .balanced)
    }

    // MARK: - Scroll-Synced Month Grid Highlight

    @Test("updateScrollHighlightedDate moves monthGrid selection without mutating selectedDate or re-anchoring sections, and selectDate resets it")
    @MainActor
    func scrollHighlightedDateSyncsMonthGridWithoutFeedbackLoop() async {
        let cal = Self.utcCalendar()
        let dec15 = Self.makeDate(2026, 12, 15, hour: 10, minute: 0)
        let dec17 = Self.makeDate(2026, 12, 17, hour: 14, minute: 30)
        let dec17Day = Self.makeDate(2026, 12, 17)
        let dec15Day = Self.makeDate(2026, 12, 15)

        let events = [
            Self.makeEvent(id: "e1", title: "Today Sync", start: dec15, end: dec15.addingTimeInterval(3600)),
            Self.makeEvent(id: "e2", title: "Thursday Demo", start: dec17, end: dec17.addingTimeInterval(3600))
        ]
        let provider = StubCalendarProvider(accounts: [], calendars: [], events: events)
        let store = YoteiStore(
            calendarProvider: provider,
            setStore: CalendarSetStore(storageURL: nil),
            screenSharingMonitor: ScreenSharingMonitor(detector: { false }),
            calendar: cal,
            initialDate: dec15
        )
        await store.refresh()

        #expect(store.selectedDate == dec15Day)
        #expect(store.scrollHighlightedDate == nil)
        #expect(store.scheduleSections.first?.date == dec15Day)
        #expect(store.monthGrid.days.first(where: \.isSelected)?.date == dec15Day)

        // Scrolling down to Dec 17 highlights Dec 17 in monthGrid without re-anchoring selectedDate or sections
        store.updateScrollHighlightedDate(dec17)
        #expect(store.scrollHighlightedDate == dec17Day)
        #expect(store.selectedDate == dec15Day)
        #expect(store.scheduleSections.first?.date == dec15Day)
        #expect(store.monthGrid.days.first(where: \.isSelected)?.date == dec17Day)

        // Scrolling back up to the anchored date clears scrollHighlightedDate cleanly
        store.updateScrollHighlightedDate(dec15Day)
        #expect(store.scrollHighlightedDate == nil)
        #expect(store.monthGrid.days.first(where: \.isSelected)?.date == dec15Day)

        // Explicit selectDate resets scrollHighlightedDate to nil and advances scrollToTopToken
        store.updateScrollHighlightedDate(dec17Day)
        #expect(store.scrollHighlightedDate == dec17Day)
        let tokenBefore = store.scrollToTopToken
        store.selectDate(dec15Day)
        #expect(store.scrollHighlightedDate == nil)
        #expect(store.scrollToTopToken == tokenBefore + 1)
        #expect(store.monthGrid.days.first(where: \.isSelected)?.date == dec15Day)
    }
}
