import Foundation
import Testing
@testable import YoteiCore

/// Returns only the events overlapping each requested window, like EventKit does.
private actor WindowedCalendarProvider: CalendarProvider {
    private let events: [CalendarEvent]
    private var calendars: [YoteiCalendar]
    private(set) var requests: [DateInterval] = []
    private var heldFetches: [CheckedContinuation<Void, Never>] = []
    private var isHolding = false

    init(events: [CalendarEvent] = [], calendars: [YoteiCalendar] = []) {
        self.events = events
        self.calendars = calendars
    }

    func setCalendars(_ newCalendars: [YoteiCalendar]) { calendars = newCalendars }
    func resetRequests() { requests = [] }
    func holdFetches() { isHolding = true }
    func releaseFetches() {
        isHolding = false
        heldFetches.forEach { $0.resume() }
        heldFetches = []
    }

    nonisolated var authorizationStatus: CalendarAuthorizationStatus { .authorized }
    func requestAccess() async -> Bool { true }
    func fetchAccounts() async -> [CalendarAccount] { [] }
    func fetchCalendars() async -> [YoteiCalendar] { calendars }
    func fetchEvents(from startDate: Date, to endDate: Date) async -> [CalendarEvent] {
        requests.append(DateInterval(start: startDate, end: endDate))
        if isHolding {
            await withCheckedContinuation { heldFetches.append($0) }
        }
        return events.filter { $0.startDate < endDate && $0.endDate > startDate }
    }
    nonisolated var changesStream: AsyncStream<Void> { AsyncStream { $0.finish() } }
}

@Suite("Core Reliability & Lifecycle")
@MainActor
struct CoreReliabilityTests {
    private static let usEnglish = Locale(identifier: "en_US")

    private static func makeCalendar(_ timeZone: String = "UTC") -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: timeZone)!
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }

    private static func date(
        _ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0,
        in calendar: Calendar
    ) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private static func makeEvent(
        _ id: String,
        from start: Date,
        to end: Date,
        isAllDay: Bool = false,
        calendarID: String = "work",
        color: CalendarColor = .indigo
    ) -> CalendarEvent {
        CalendarEvent(
            id: id, eventIdentifier: id, calendarID: calendarID, calendarTitle: "Work", accountTitle: "Account",
            calendarColor: color, title: id, startDate: start, endDate: end, isAllDay: isAllDay
        )
    }

    private static func makeYoteiCalendar(_ id: String, title: String, account: String = "Google") -> YoteiCalendar {
        YoteiCalendar(id: id, title: title, accountID: account, accountTitle: account, color: .blue)
    }

    private static func makeStore(
        provider: any CalendarProvider = WindowedCalendarProvider(),
        setStore: CalendarSetStore = CalendarSetStore(storageURL: nil),
        calendar: Calendar?,
        now: Date
    ) -> YoteiStore {
        YoteiStore(
            calendarProvider: provider,
            setStore: setStore,
            screenSharingMonitor: ScreenSharingMonitor(detector: { false }),
            calendar: calendar,
            initialDate: now
        )
    }

    /// Creates a temporary directory holding `state.json` with the given contents.
    private static func makeStateFile(_ json: String) throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("yotei-reliability-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("state.json")
        try Data(json.utf8).write(to: url)
        return url
    }

    private static func backups(nextTo url: URL) throws -> [URL] {
        try FileManager.default
            .contentsOfDirectory(at: url.deletingLastPathComponent(), includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("state.corrupt-") && $0.pathExtension == "json" }
    }

    // MARK: - Time Zone Changes

    @Test("Time zone change moves a today selection to today in the new zone and refetches")
    func timeZoneChangeFollowsToday() async {
        let tokyo = Self.makeCalendar("Asia/Tokyo")
        let newYork = Self.makeCalendar("America/New_York")
        // Jan 1 08:00 in Tokyo is still Dec 31 in New York.
        let now = Self.date(2027, 1, 1, 8, in: tokyo)
        let provider = WindowedCalendarProvider()
        let store = Self.makeStore(provider: provider, calendar: tokyo, now: now)

        store.handleTimeZoneChange(newCalendar: newYork, currentDate: now)
        await store.waitForScheduledRefresh()

        #expect(store.calendar.timeZone == newYork.timeZone)
        #expect(store.selectedDate == Self.date(2026, 12, 31, in: newYork))
        #expect(store.displayedMonth == Self.date(2026, 12, 1, in: newYork))
        #expect(store.monthGrid.days.first(where: \.isToday)?.date == Self.date(2026, 12, 31, in: newYork))
        #expect(await !provider.requests.isEmpty)

        // `lastKnownToday` moved too: the next New York midnight still counts as a rollover of "today".
        store.handleClockOrDayUpdate(currentDate: Self.date(2027, 1, 1, 0, 1, in: newYork))
        #expect(store.selectedDate == Self.date(2027, 1, 1, in: newYork))
    }

    @Test("Time zone change keeps the calendar day of a custom selection, month, and scroll highlight")
    func timeZoneChangePreservesCustomDates() {
        let tokyo = Self.makeCalendar("Asia/Tokyo")
        let newYork = Self.makeCalendar("America/New_York")
        let now = Self.date(2026, 12, 13, 12, in: tokyo)
        let store = Self.makeStore(calendar: tokyo, now: now)
        store.selectDate(Self.date(2027, 3, 14, in: tokyo))
        store.updateScrollHighlightedDate(Self.date(2027, 3, 16, in: tokyo))

        store.handleTimeZoneChange(newCalendar: newYork, currentDate: now)

        #expect(store.selectedDate == Self.date(2027, 3, 14, in: newYork))
        #expect(store.scrollHighlightedDate == Self.date(2027, 3, 16, in: newYork))
        #expect(store.displayedMonth == Self.date(2027, 3, 1, in: newYork))
    }

    @Test("System time zone notification refreshes a store using the system calendar but not one with a fixed calendar")
    func timeZoneNotificationOnlyAffectsLiveCalendar() async throws {
        let now = Date()
        let liveProvider = WindowedCalendarProvider()
        let fixedProvider = WindowedCalendarProvider()
        let fixedCalendar = Self.makeCalendar("Pacific/Kiritimati")
        let live = Self.makeStore(provider: liveProvider, calendar: nil, now: now)
        let fixed = Self.makeStore(provider: fixedProvider, calendar: fixedCalendar, now: now)
        live.start()
        fixed.start()
        defer {
            live.stop()
            fixed.stop()
        }
        await live.waitForScheduledRefresh()
        await fixed.waitForScheduledRefresh()
        await liveProvider.resetRequests()
        await fixedProvider.resetRequests()

        // The observer subscribes asynchronously, so repeat the post until it is received.
        for _ in 0..<200 where await liveProvider.requests.isEmpty {
            NotificationCenter.default.post(name: .NSSystemTimeZoneDidChange, object: nil)
            try await Task.sleep(for: .milliseconds(10))
        }

        #expect(await !liveProvider.requests.isEmpty)
        #expect(await fixedProvider.requests.isEmpty)
        #expect(fixed.calendar == fixedCalendar)
    }

    // MARK: - Fetch Windows

    @Test("Browsing to distant months keeps the selected day's agenda loaded", arguments: [1, 5, 14, 72])
    func browsingMonthsKeepsSelectedAgenda(months: Int) async {
        let calendar = Self.makeCalendar()
        let selected = Self.date(2027, 6, 20, in: calendar)
        let agendaEvent = Self.makeEvent(
            "agenda",
            from: Self.date(2027, 7, 3, 9, in: calendar),
            to: Self.date(2027, 7, 3, 10, in: calendar)
        )
        let provider = WindowedCalendarProvider(events: [agendaEvent])
        let store = Self.makeStore(
            provider: provider, calendar: calendar, now: Self.date(2026, 12, 13, 10, in: calendar)
        )
        store.selectDate(selected)
        await store.waitForScheduledRefresh()
        await provider.resetRequests()

        store.navigateMonth(by: months)
        await store.waitForScheduledRefresh()

        #expect(store.selectedDate == selected)
        #expect(store.scheduleSections.flatMap(\.timedItems).map(\.event.id) == ["agenda"])

        let requests = await provider.requests
        #expect(requests.allSatisfy { $0.duration < 366 * 86_400 })
        for (index, request) in requests.enumerated() {
            #expect(!requests.dropFirst(index + 1).contains { $0.intersects(request) })
        }
    }

    @Test("Selecting a day while a refresh is in flight still loads that day's agenda")
    func navigationDuringRefreshIsNotLost() async {
        let calendar = Self.makeCalendar()
        let event = Self.makeEvent(
            "jan",
            from: Self.date(2027, 1, 20, 9, in: calendar),
            to: Self.date(2027, 1, 20, 10, in: calendar)
        )
        let provider = WindowedCalendarProvider(events: [event])
        let now = Self.date(2026, 12, 13, 10, in: calendar)
        let store = Self.makeStore(provider: provider, calendar: calendar, now: now)
        store.selectDate(Self.date(2027, 1, 20, in: calendar))
        await store.waitForScheduledRefresh()
        store.jumpToToday()

        // A refresh for a far month is in flight when the user returns to a day the old windows covered.
        await provider.resetRequests()
        await provider.holdFetches()
        store.navigateMonth(by: 24)
        let inFlight = Task { await store.refresh() }
        while await provider.requests.isEmpty { await Task.yield() }
        store.selectDate(Self.date(2027, 1, 20, in: calendar))
        await provider.releaseFetches()
        await inFlight.value
        await store.waitForScheduledRefresh()

        #expect(store.scheduleSections.first?.timedItems.map(\.event.id) == ["jan"])
    }

    // MARK: - Popover Reopen

    @Test("Reopening the popover returns to today even when another day and month were being browsed")
    func popoverReopenReturnsToToday() {
        let calendar = Self.makeCalendar()
        let now = Self.date(2026, 12, 13, 10, in: calendar)
        let store = Self.makeStore(calendar: calendar, now: now)
        store.selectDate(Self.date(2027, 3, 14, in: calendar))
        store.updateScrollHighlightedDate(Self.date(2027, 3, 16, in: calendar))
        store.navigateMonth(by: 2)
        store.updateScrollHighlightedDate(Self.date(2027, 3, 16, in: calendar))
        let token = store.scrollToTopToken

        store.handlePopoverOpened()

        #expect(store.selectedDate == Self.date(2026, 12, 13, in: calendar))
        #expect(store.displayedMonth == Self.date(2026, 12, 1, in: calendar))
        #expect(store.scrollHighlightedDate == nil)
        #expect(store.scrollToTopToken != token)
    }

    // MARK: - state.json Recovery

    @Test("Unreadable state.json is preserved as a backup before anything new is saved", arguments: [
        "{ not json", #"{"sets": "wrong type"}"#, ""
    ])
    func corruptStateIsBackedUp(contents: String) throws {
        let url = try Self.makeStateFile(contents)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        let store = CalendarSetStore(storageURL: url)
        #expect(store.sets.map(\.isAllCalendars) == [true])
        store.createSet(name: "New", calendarIDs: ["a"])

        let backups = try Self.backups(nextTo: url)
        #expect(backups.count == 1)
        #expect(try String(contentsOf: #require(backups.first), encoding: .utf8) == contents)
        #expect(CalendarSetStore(storageURL: url).sets.contains { $0.name == "New" })
    }

    @Test("One bad set entry is skipped, the valid sets survive, and the original file is backed up once")
    func badSetEntryDoesNotWipeValidSets() throws {
        let workID = UUID()
        let personalID = UUID()
        let json = """
        {
          "sets": [
            {"id": "\(workID)", "name": "Work", "calendarIDs": ["w"], "isAllCalendars": false},
            {"id": "not-a-uuid", "name": "Broken", "calendarIDs": 7},
            null,
            {"id": "\(personalID)", "name": "Personal", "calendarIDs": ["p"], "isAllCalendars": false}
          ],
          "activeSetID": "\(personalID)",
          "preferences": {"menuBarLookaheadHours": 4}
        }
        """
        let url = try Self.makeStateFile(json)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        for _ in 0..<2 {
            let store = CalendarSetStore(storageURL: url)
            #expect(store.sets.map(\.name) == ["Work", "Personal", "All Calendars"])
            #expect(store.activeSetID == personalID)
            #expect(store.preferences.menuBarLookaheadHours == 4)
        }
        let backups = try Self.backups(nextTo: url)
        #expect(backups.count == 1)
        #expect(try String(contentsOf: #require(backups.first), encoding: .utf8) == json)
    }

    @Test("state.json is left untouched when it can be neither read nor backed up")
    func failedBackupNeverOverwritesState() throws {
        let url = try Self.makeStateFile("{ not json")
        let directory = url.deletingLastPathComponent()
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: directory.path)
        let store = CalendarSetStore(storageURL: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        defer { try? FileManager.default.removeItem(at: directory) }

        store.createSet(name: "New", calendarIDs: ["a"])

        #expect(try String(contentsOf: url, encoding: .utf8) == "{ not json")
    }

    // MARK: - Calendar Identifier Healing

    @Test("A calendar that returns under a new identifier is put back into its sets, and the result persists")
    func healsSetsAfterIdentifierChange() async throws {
        let url = try Self.makeStateFile(#"{"sets": []}"#)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let calendar = Self.makeCalendar()
        let setStore = CalendarSetStore(storageURL: url)
        let work = setStore.createSet(
            name: "Work", calendarIDs: ["old", "other"], menuBarExcludedCalendarIDs: ["old"]
        )
        setStore.setMenuBarExcluded(true, calendarID: "old", inSetID: CalendarSet.allCalendarsID)

        let other = Self.makeYoteiCalendar("other", title: "Team")
        let provider = WindowedCalendarProvider(calendars: [Self.makeYoteiCalendar("old", title: "Work"), other])
        let store = Self.makeStore(
            provider: provider, setStore: setStore, calendar: calendar,
            now: Self.date(2026, 12, 13, in: calendar)
        )
        await store.refresh()

        // Mid-resync the calendar is missing entirely, then it returns next to a same-named one elsewhere.
        await provider.setCalendars([other])
        await store.refresh()
        #expect(setStore.set(withID: work.id)?.calendarIDs == ["old", "other"])
        await provider.setCalendars([
            other,
            Self.makeYoteiCalendar("new", title: "Work"),
            Self.makeYoteiCalendar("icloud", title: "Work", account: "iCloud")
        ])
        await store.refresh()

        for reader in [setStore, CalendarSetStore(storageURL: url)] {
            #expect(reader.set(withID: work.id)?.calendarIDs == ["new", "other"])
            #expect(reader.set(withID: work.id)?.menuBarExcludedCalendarIDs == ["new"])
            #expect(reader.allCalendarsSet.menuBarExcludedCalendarIDs == ["new"])
        }
    }

    @Test("Healing never guesses between same-named calendars")
    func healingRequiresUniqueMatch() {
        let store = CalendarSetStore(storageURL: nil)
        let set = store.createSet(name: "Work", calendarIDs: ["b"])

        // Deleting "b" must not pull in its twin "a", which the user left out of the set.
        store.reconcileCalendars(with: [
            Self.makeYoteiCalendar("a", title: "Work"), Self.makeYoteiCalendar("b", title: "Work")
        ])
        store.reconcileCalendars(with: [Self.makeYoteiCalendar("a", title: "Work")])
        #expect(store.set(withID: set.id)?.calendarIDs == ["b"])

        // Two candidates for a recorded calendar: keep the old identifier.
        let solo = store.createSet(name: "Solo", calendarIDs: ["c"])
        store.reconcileCalendars(with: [Self.makeYoteiCalendar("c", title: "Solo")])
        store.reconcileCalendars(with: [
            Self.makeYoteiCalendar("d", title: "Solo"), Self.makeYoteiCalendar("e", title: "Solo")
        ])
        #expect(store.set(withID: solo.id)?.calendarIDs == ["c"])
    }

    // MARK: - Multi-Day Timed Events

    @Test("Multi-day timed event reads Starts, All day, and Ends on its first, middle, and last days")
    func multiDayTimedEventFormatting() {
        let calendar = Self.makeCalendar()
        let trip = Self.makeEvent(
            "trip", from: Self.date(2026, 12, 13, 9, in: calendar), to: Self.date(2026, 12, 15, 21, in: calendar)
        )
        func text(_ event: CalendarEvent, _ day: Int) -> String {
            EventFormatting.timeRange(
                for: event, onDay: Self.date(2026, 12, day, 15, in: calendar), calendar: calendar, locale: Self.usEnglish
            ).replacingOccurrences(of: "\u{202F}", with: " ")
        }
        #expect(text(trip, 13) == "Starts 9:00 AM")
        #expect(text(trip, 14) == "All day")
        #expect(text(trip, 15) == "Ends 9:00 PM")

        // Ending at midnight: the 14th is the last day and is covered completely.
        let untilMidnight = Self.makeEvent(
            "until-midnight", from: Self.date(2026, 12, 13, 9, in: calendar), to: Self.date(2026, 12, 15, in: calendar)
        )
        #expect(text(untilMidnight, 13) == "Starts 9:00 AM")
        #expect(text(untilMidnight, 14) == "All day")
    }

    @Test("Single-day, cross-midnight, and midnight-ending events keep the plain time range on every day")
    func shortTimedEventsKeepPlainRange() {
        let calendar = Self.makeCalendar()
        for (start, end) in [
            (Self.date(2026, 12, 13, 9, in: calendar), Self.date(2026, 12, 13, 10, 30, in: calendar)),
            (Self.date(2026, 12, 13, 23, in: calendar), Self.date(2026, 12, 14, 1, in: calendar)),
            (Self.date(2026, 12, 13, 22, in: calendar), Self.date(2026, 12, 14, in: calendar)),
            (Self.date(2026, 12, 13, in: calendar), Self.date(2026, 12, 14, in: calendar))
        ] {
            let plain = EventFormatting.timeRange(
                startDate: start, endDate: end, calendar: calendar, locale: Self.usEnglish
            )
            for day in [13, 14] {
                #expect(EventFormatting.timeRange(
                    for: Self.makeEvent("short", from: start, to: end),
                    onDay: Self.date(2026, 12, day, in: calendar),
                    calendar: calendar,
                    locale: Self.usEnglish
                ) == plain)
            }
        }
    }

    // MARK: - Day Index

    @Test("Day index matches a full scan for every day, across DST changes and multi-year events", arguments: [
        "UTC", "America/New_York", "America/Sao_Paulo", "Asia/Beirut"
    ])
    func dayIndexMatchesFullScan(timeZone: String) {
        let calendar = Self.makeCalendar(timeZone)
        var generator = SeededGenerator(state: 42)
        let base = Self.date(2018, 1, 1, in: calendar)
        var events: [CalendarEvent] = (0..<400).map { index in
            let day = calendar.date(byAdding: .day, value: Int.random(in: 0..<365, using: &generator), to: base)!
            let isAllDay = index % 4 == 0
            let start = isAllDay
                ? calendar.startOfDay(for: day)
                : day.addingTimeInterval(Double(Int.random(in: 0..<96, using: &generator)) * 900)
            let length = [0, 1_800, 7_200, 86_399, 86_400, 200_000, 5_000_000].randomElement(using: &generator)!
            return Self.makeEvent(
                "e\(index)", from: start, to: start.addingTimeInterval(Double(length)), isAllDay: isAllDay,
                calendarID: index % 3 == 0 ? "home" : "work"
            )
        }
        events.append(Self.makeEvent(
            "years", from: Self.date(2000, 1, 1, in: calendar), to: Self.date(2040, 1, 1, in: calendar)
        ))
        let set = CalendarSet(name: "Work", calendarIDs: ["work"])
        let index = EventDayIndex(events: events, calendarSet: set, calendar: calendar)

        for offset in -5..<400 {
            let day = calendar.startOfDay(for: calendar.date(byAdding: .day, value: offset, to: base)!)
            let expected = events.filter {
                $0.calendarID == "work" && EventDateSpan.overlaps(event: $0, day: day, calendar: calendar)
            }
            #expect(Set(index.events(on: day).map(\.id)) == Set(expected.map(\.id)))
            #expect(index.events(on: day).count == expected.count)
        }
    }

    @Test("Grid and schedule update when events, the active set, or the calendar change, not only on first build")
    func cachedDayIndexIsInvalidated() async {
        let calendar = Self.makeCalendar()
        let now = Self.date(2026, 12, 13, 10, in: calendar)
        let provider = WindowedCalendarProvider(events: [
            Self.makeEvent("work", from: Self.date(2026, 12, 13, 23, in: calendar),
                           to: Self.date(2026, 12, 13, 23, 30, in: calendar), calendarID: "work"),
            Self.makeEvent("home", from: Self.date(2026, 12, 13, 12, in: calendar),
                           to: Self.date(2026, 12, 13, 13, in: calendar), calendarID: "home")
        ])
        let setStore = CalendarSetStore(storageURL: nil)
        let workSet = setStore.createSet(name: "Work", calendarIDs: ["work"])
        let store = Self.makeStore(provider: provider, setStore: setStore, calendar: calendar, now: now)
        func todayCount() -> Int? { store.monthGrid.days.first(where: \.isToday)?.eventCount }

        #expect(todayCount() == 0)
        await store.refresh()
        #expect(todayCount() == 2)
        setStore.selectSet(id: workSet.id)
        #expect(todayCount() == 1)
        #expect(store.scheduleSections.first?.timedItems.map(\.event.id) == ["work"])

        // 23:00 UTC on the 13th is the 14th in Tokyo.
        store.handleTimeZoneChange(newCalendar: Self.makeCalendar("Asia/Tokyo"), currentDate: now)
        #expect(todayCount() == 0)
    }

    @Test("A cached day index still notifies observers when events change")
    func cacheHitStillRegistersObservation() async {
        let calendar = Self.makeCalendar()
        let now = Self.date(2026, 12, 13, 10, in: calendar)
        let provider = WindowedCalendarProvider(events: [
            Self.makeEvent("new", from: now, to: now.addingTimeInterval(3_600))
        ])
        let store = Self.makeStore(provider: provider, calendar: calendar, now: now)
        _ = store.monthGrid

        await confirmation { confirm in
            withObservationTracking { _ = store.dayIndex } onChange: { confirm() }
            await store.refresh()
        }
    }
}

private struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return state ^ (state >> 32)
    }
}
