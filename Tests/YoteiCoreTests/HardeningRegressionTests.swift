import AppKit
import Foundation
import Testing
@testable import YoteiCore

// MARK: - Test Doubles

private actor FetchRecorder {
    struct Request: Sendable {
        let start: Date
        let end: Date
    }

    private(set) var requests: [Request] = []

    func record(start: Date, end: Date) {
        requests.append(Request(start: start, end: end))
    }

    func reset() {
        requests.removeAll()
    }
}

private final class RecordingCalendarProvider: CalendarProvider, Sendable {
    let recorder = FetchRecorder()
    private let eventsToReturn: [CalendarEvent]
    private let calendarsToReturn: [YoteiCalendar]
    private let accountsToReturn: [CalendarAccount]

    init(
        accounts: [CalendarAccount] = [],
        calendars: [YoteiCalendar] = [],
        events: [CalendarEvent] = []
    ) {
        self.accountsToReturn = accounts
        self.calendarsToReturn = calendars
        self.eventsToReturn = events
    }

    var authorizationStatus: CalendarAuthorizationStatus { .authorized }

    func requestAccess() async -> Bool { true }

    func fetchAccounts() async -> [CalendarAccount] { accountsToReturn }

    func fetchCalendars() async -> [YoteiCalendar] { calendarsToReturn }

    func fetchEvents(from startDate: Date, to endDate: Date) async -> [CalendarEvent] {
        await recorder.record(start: startDate, end: endDate)
        return eventsToReturn
    }

    var changesStream: AsyncStream<Void> {
        AsyncStream { $0.finish() }
    }
}

private actor ControlledRefreshGate {
    private var nextCallIndex = 0
    private var pendingContinuations: [Int: CheckedContinuation<[CalendarEvent], Never>] = [:]
    private var waitForArrivalContinuations: [Int: CheckedContinuation<Void, Never>] = [:]
    private var arrivedCalls = Set<Int>()

    func beginFetch() async -> [CalendarEvent] {
        nextCallIndex += 1
        let callID = nextCallIndex
        arrivedCalls.insert(callID)
        if let waiter = waitForArrivalContinuations.removeValue(forKey: callID) {
            waiter.resume()
        }
        return await withCheckedContinuation { continuation in
            pendingContinuations[callID] = continuation
        }
    }

    func waitUntilArrived(call callID: Int) async {
        if arrivedCalls.contains(callID) {
            return
        }
        await withCheckedContinuation { continuation in
            waitForArrivalContinuations[callID] = continuation
        }
    }

    func finish(call callID: Int, returning events: [CalendarEvent]) {
        pendingContinuations.removeValue(forKey: callID)?.resume(returning: events)
    }
}

private final class ControllableCalendarProvider: CalendarProvider, Sendable {
    let gate = ControlledRefreshGate()

    var authorizationStatus: CalendarAuthorizationStatus { .authorized }

    func requestAccess() async -> Bool { true }

    func fetchAccounts() async -> [CalendarAccount] { [] }

    func fetchCalendars() async -> [YoteiCalendar] { [] }

    func fetchEvents(from startDate: Date, to endDate: Date) async -> [CalendarEvent] {
        await gate.beginFetch()
    }

    var changesStream: AsyncStream<Void> {
        AsyncStream { $0.finish() }
    }
}

// MARK: - Regression Test Suite

private actor MutableCalendarState {
    var events: [CalendarEvent]
    var prepareCalls: [Bool] = []

    init(events: [CalendarEvent]) {
        self.events = events
    }

    func setEvents(_ newEvents: [CalendarEvent]) {
        events = newEvents
    }

    func recordPrepare(pullRemoteSources: Bool) {
        prepareCalls.append(pullRemoteSources)
    }

    func currentEvents() -> [CalendarEvent] {
        events
    }

    func recordedPrepareCalls() -> [Bool] {
        prepareCalls
    }
}

private final class MutableCalendarProvider: CalendarProvider, Sendable {
    let state: MutableCalendarState

    init(events: [CalendarEvent]) {
        self.state = MutableCalendarState(events: events)
    }

    var authorizationStatus: CalendarAuthorizationStatus { .authorized }
    func requestAccess() async -> Bool { true }
    func fetchAccounts() async -> [CalendarAccount] { [] }
    func fetchCalendars() async -> [YoteiCalendar] { [] }

    func prepareForRefresh(pullRemoteSources: Bool) async {
        await state.recordPrepare(pullRemoteSources: pullRemoteSources)
    }

    func fetchEvents(from startDate: Date, to endDate: Date) async -> [CalendarEvent] {
        await state.currentEvents()
    }

    var changesStream: AsyncStream<Void> {
        AsyncStream { $0.finish() }
    }
}

@Suite("Hardening & QA Regression Tests")
struct HardeningRegressionTests {
    private static func makeCalendar(identifier: String = "UTC") -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: identifier) ?? TimeZone(secondsFromGMT: 0)!
        cal.locale = Locale(identifier: "en_US_POSIX")
        return cal
    }

    private static func makeDate(
        _ year: Int,
        _ month: Int,
        _ day: Int,
        hour: Int = 0,
        minute: Int = 0,
        second: Int = 0,
        calendar: Calendar
    ) -> Date {
        calendar.date(
            from: DateComponents(
                timeZone: calendar.timeZone,
                year: year,
                month: month,
                day: day,
                hour: hour,
                minute: minute,
                second: second
            )
        )!
    }

    private static func makeEvent(
        id: String,
        calendarID: String = "work",
        color: CalendarColor = .indigo,
        title: String = "Event",
        start: Date,
        end: Date,
        isAllDay: Bool = false
    ) -> CalendarEvent {
        CalendarEvent(
            id: id,
            eventIdentifier: id,
            calendarID: calendarID,
            calendarTitle: "Work",
            accountTitle: "Account",
            calendarColor: color,
            title: title,
            startDate: start,
            endDate: end,
            isAllDay: isAllDay
        )
    }

    // MARK: - 1. Fetch Window & 4-Year Guard (I2)

    @Test("Splits disjoint fetch windows for distant months and never requests a single range exceeding 4 years")
    @MainActor
    func splitsDisjointFetchWindowsAndRespectsFourYearGuard() async {
        let cal = Self.makeCalendar()
        let anchor = Self.makeDate(2026, 12, 13, hour: 10, calendar: cal)
        let dupEvent = Self.makeEvent(
            id: "dup-1",
            title: "Shared Event",
            start: Self.makeDate(2026, 12, 13, hour: 11, calendar: cal),
            end: Self.makeDate(2026, 12, 13, hour: 12, calendar: cal)
        )
        let provider = RecordingCalendarProvider(events: [dupEvent])
        let store = YoteiStore(
            calendarProvider: provider,
            setStore: CalendarSetStore(storageURL: nil),
            screenSharingMonitor: ScreenSharingMonitor(detector: { false }),
            calendar: cal,
            initialDate: anchor
        )

        let fourYearsSeconds: TimeInterval = 4 * 365 * 86_400

        // +1 month: close enough to merge into 1 request.
        await provider.recorder.reset()
        store.navigateMonth(by: 1)
        await store.waitForScheduledRefresh()
        let plus1Requests = await provider.recorder.requests
        #expect(plus1Requests.count == 1)
        #expect(plus1Requests.allSatisfy { $0.end.timeIntervalSince($0.start) < fourYearsSeconds })

        // +12 months from Jan 2027 (now Jan 2028): disjoint -> 2 parallel requests, deduplicated events.
        await provider.recorder.reset()
        store.navigateMonth(by: 12)
        await store.waitForScheduledRefresh()
        let plus12Requests = await provider.recorder.requests
        #expect(plus12Requests.count == 2)
        #expect(plus12Requests.allSatisfy { $0.end.timeIntervalSince($0.start) < fourYearsSeconds })
        #expect(store.events.count == 1)

        // +60 months (5+ years away): MUST split into 2 narrow windows, NEVER > 4 years!
        await provider.recorder.reset()
        store.navigateMonth(by: 60)
        await store.waitForScheduledRefresh()
        let plus60Requests = await provider.recorder.requests
        #expect(plus60Requests.count == 2)
        for req in plus60Requests {
            let span = req.end.timeIntervalSince(req.start)
            #expect(span > 0)
            #expect(span < 65 * 86_400) // Each split window is <= ~55 days, nowhere near 4 years
            #expect(span < fourYearsSeconds)
        }
        #expect(store.events.count == 1)
    }

    // MARK: - 2. Overlapping refresh() Race (I4)

    @Test("Overlapping refresh() discards stale older response and keeps isLoading accurate")
    @MainActor
    func overlappingRefreshRaceKeepsNewestResultAndAccurateLoadingState() async {
        let cal = Self.makeCalendar()
        let anchor = Self.makeDate(2026, 12, 13, hour: 10, calendar: cal)
        let provider = ControllableCalendarProvider()
        let store = YoteiStore(
            calendarProvider: provider,
            setStore: CalendarSetStore(storageURL: nil),
            screenSharingMonitor: ScreenSharingMonitor(detector: { false }),
            calendar: cal,
            initialDate: anchor
        )

        let staleEvent = Self.makeEvent(
            id: "stale",
            title: "Stale Refresh 1",
            start: Self.makeDate(2026, 12, 13, hour: 11, calendar: cal),
            end: Self.makeDate(2026, 12, 13, hour: 12, calendar: cal)
        )
        let freshEvent = Self.makeEvent(
            id: "fresh",
            title: "Fresh Refresh 2",
            start: Self.makeDate(2026, 12, 13, hour: 14, calendar: cal),
            end: Self.makeDate(2026, 12, 13, hour: 15, calendar: cal)
        )

        let refresh1 = Task { await store.refresh() }
        await provider.gate.waitUntilArrived(call: 1)
        #expect(store.isLoading == true)

        let refresh2 = Task { await store.refresh() }
        await provider.gate.waitUntilArrived(call: 2)
        #expect(store.isLoading == true)

        // Finish refresh #2 FIRST -> commits freshEvent and sets isLoading = false.
        await provider.gate.finish(call: 2, returning: [freshEvent])
        await refresh2.value
        #expect(store.events.map(\.id) == ["fresh"])
        #expect(store.isLoading == false)

        // Now finish stale refresh #1 AFTER refresh #2 -> MUST NOT overwrite freshEvent!
        await provider.gate.finish(call: 1, returning: [staleEvent])
        await refresh1.value
        #expect(store.events.map(\.id) == ["fresh"])
        #expect(store.isLoading == false)

        // Also verify reverse order: older refresh finishing first must NOT clear isLoading while newer is in flight.
        let refresh3 = Task { await store.refresh() }
        await provider.gate.waitUntilArrived(call: 3)
        let refresh4 = Task { await store.refresh() }
        await provider.gate.waitUntilArrived(call: 4)
        #expect(store.isLoading == true)

        await provider.gate.finish(call: 3, returning: [staleEvent])
        await refresh3.value
        #expect(store.isLoading == true)
        #expect(store.events.map(\.id) == ["fresh"])

        await provider.gate.finish(call: 4, returning: [staleEvent, freshEvent])
        await refresh4.value
        #expect(store.isLoading == false)
        #expect(store.events.map(\.id) == ["stale", "fresh"])
    }

    // MARK: - 3. Backward-Compatible JSON Decode (I8)

    @Test("Backward-compatible state.json decode preserves Calendar Sets when newer preference keys are missing")
    @MainActor
    func backwardCompatibleJSONDecodePreservesCalendarSets() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("yotei-legacy-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let workID = UUID()
        let personalID = UUID()

        // Case A: Legacy JSON where preferences only contains 2 old keys (missing 8 newer keys).
        let partialPrefsURL = dir.appendingPathComponent("legacy-partial.json")
        let partialJSON = """
        {
          "sets": [
            {
              "id": "\(workID.uuidString)",
              "name": "Work",
              "calendarIDs": ["cal-w1", "cal-w2"],
              "isAllCalendars": false
            },
            {
              "id": "\(personalID.uuidString)",
              "name": "Personal",
              "calendarIDs": ["cal-p1"],
              "isAllCalendars": false
            },
            {
              "id": "\(CalendarSet.allCalendarsID.uuidString)",
              "name": "All Calendars",
              "calendarIDs": [],
              "isAllCalendars": true
            }
          ],
          "activeSetID": "\(workID.uuidString)",
          "preferences": {
            "firstWeekday": 2,
            "menuBarLookaheadHours": 4
          }
        }
        """
        try Data(partialJSON.utf8).write(to: partialPrefsURL)

        let defaults = YoteiPreferences()
        let storeA = CalendarSetStore(storageURL: partialPrefsURL)
        #expect(storeA.sets.count == 3)
        #expect(storeA.activeSetID == workID)
        #expect(storeA.set(withID: workID)?.calendarIDs == ["cal-w1", "cal-w2"])
        #expect(storeA.set(withID: personalID)?.name == "Personal")
        #expect(storeA.preferences.firstWeekday == .monday)
        #expect(storeA.preferences.menuBarLookaheadHours == 4)
        // Missing keys cleanly populated with defaults.
        #expect(storeA.preferences.menuBarDisplayMode == defaults.menuBarDisplayMode)
        #expect(storeA.preferences.menuBarSource == defaults.menuBarSource)
        #expect(storeA.preferences.hideEventWhenScreenSharing == defaults.hideEventWhenScreenSharing)
        #expect(storeA.preferences.privacyCountdownOnly == defaults.privacyCountdownOnly)
        #expect(storeA.preferences.skipAllDayInMenuBar == defaults.skipAllDayInMenuBar)
        #expect(storeA.preferences.skipDeclinedInMenuBar == defaults.skipDeclinedInMenuBar)
        #expect(storeA.preferences.maxMenuBarTitleLength == defaults.maxMenuBarTitleLength)
        #expect(storeA.preferences.launchAtLogin == defaults.launchAtLogin)

        // Case B: Legacy JSON missing the preferences object completely.
        let missingPrefsURL = dir.appendingPathComponent("legacy-no-prefs.json")
        let noPrefsJSON = """
        {
          "sets": [
            {
              "id": "\(workID.uuidString)",
              "name": "Work",
              "calendarIDs": ["cal-w1"],
              "isAllCalendars": false
            }
          ],
          "activeSetID": "\(workID.uuidString)"
        }
        """
        try Data(noPrefsJSON.utf8).write(to: missingPrefsURL)

        let storeB = CalendarSetStore(storageURL: missingPrefsURL)
        #expect(storeB.sets.contains(where: { $0.id == workID }))
        #expect(storeB.sets.contains(where: { $0.isAllCalendars }))
        #expect(storeB.activeSetID == workID)
        #expect(storeB.preferences == YoteiPreferences())
    }

    // MARK: - 4. Deterministic Recurring & Nil-Identifier Occurrence IDs (I5)

    @Test("Produces distinct recurring occurrence IDs and deterministic fallback IDs when eventIdentifier is nil")
    func deterministicOccurrenceIDsForRecurringAndNilIdentifier() {
        let cal = Self.makeCalendar()
        let occurrence1Date = Self.makeDate(2026, 12, 13, hour: 9, calendar: cal)
        let occurrence2Date = Self.makeDate(2026, 12, 20, hour: 9, calendar: cal)

        let recurringID1 = CalendarEvent.makeOccurrenceID(
            eventIdentifier: "EK-RECUR-42",
            startDate: occurrence1Date,
            calendarID: "cal-work",
            title: "Weekly Sync"
        )
        let recurringID2 = CalendarEvent.makeOccurrenceID(
            eventIdentifier: "EK-RECUR-42",
            startDate: occurrence2Date,
            calendarID: "cal-work",
            title: "Weekly Sync"
        )
        #expect(recurringID1 != recurringID2)
        #expect(recurringID1.hasPrefix("EK-RECUR-42@"))
        #expect(recurringID2.hasPrefix("EK-RECUR-42@"))

        // Nil eventIdentifier must be 100% deterministic across repeated calls / refreshes.
        let fallback1 = CalendarEvent.makeOccurrenceID(
            eventIdentifier: nil,
            startDate: occurrence1Date,
            calendarID: "cal-sub",
            title: "Holiday"
        )
        let fallback1Again = CalendarEvent.makeOccurrenceID(
            eventIdentifier: nil,
            startDate: occurrence1Date,
            calendarID: "cal-sub",
            title: "Holiday"
        )
        let fallbackDifferentDate = CalendarEvent.makeOccurrenceID(
            eventIdentifier: nil,
            startDate: occurrence2Date,
            calendarID: "cal-sub",
            title: "Holiday"
        )
        let fallbackDifferentTitle = CalendarEvent.makeOccurrenceID(
            eventIdentifier: "",
            startDate: occurrence1Date,
            calendarID: "cal-sub",
            title: "Other Holiday"
        )

        #expect(fallback1 == fallback1Again)
        #expect(fallback1 != fallbackDifferentDate)
        #expect(fallback1 != fallbackDifferentTitle)
    }

    // MARK: - 5. Timed Event Crossing Midnight

    @Test("Timed event crossing midnight appears in both day grid cells and both schedule sections")
    func timedEventCrossingMidnightSpansBothDays() {
        let cal = Self.makeCalendar()
        let dec13 = Self.makeDate(2026, 12, 13, calendar: cal)
        let dec14 = Self.makeDate(2026, 12, 14, calendar: cal)
        let dec15 = Self.makeDate(2026, 12, 15, calendar: cal)

        let overnight = Self.makeEvent(
            id: "overnight-deploy",
            color: .purple,
            title: "Overnight Deploy Window",
            start: Self.makeDate(2026, 12, 13, hour: 23, minute: 0, calendar: cal),
            end: Self.makeDate(2026, 12, 14, hour: 1, minute: 30, calendar: cal)
        )

        let grid = MonthGridBuilder.build(
            monthDate: dec13,
            selectedDate: dec13,
            today: dec13,
            events: [overnight],
            calendar: cal
        )
        let cell13 = grid.days.first { $0.date == dec13 }!
        let cell14 = grid.days.first { $0.date == dec14 }!
        let cell15 = grid.days.first { $0.date == dec15 }!

        #expect(cell13.eventCount == 1)
        #expect(cell13.indicatorColors == [.purple])
        #expect(cell14.eventCount == 1)
        #expect(cell14.indicatorColors == [.purple])
        #expect(cell15.eventCount == 0)

        let sections = ScheduleEngine.buildSections(
            selectedDate: dec13,
            now: Self.makeDate(2026, 12, 13, hour: 20, calendar: cal),
            horizonDays: 3,
            events: [overnight],
            calendar: cal
        )
        #expect(sections.count == 2)
        #expect(sections[0].date == dec13)
        #expect(sections[0].timedItems.map(\.event.id) == ["overnight-deploy"])
        #expect(sections[1].date == dec14)
        #expect(sections[1].timedItems.map(\.event.id) == ["overnight-deploy"])
    }

    // MARK: - 6. Multi-Day All-Day, Year-Boundary, and DST Formatting

    @Test("Formats multi-day all-day ranges across year boundary and non-UTC DST transition weeks, and handles EventKit 23:59:59 end in ticker")
    func multiDayAllDayYearBoundaryDSTAndMenuBarTicker() {
        let utc = Self.makeCalendar(identifier: "UTC")

        // Year-boundary Dec 30, 2026 – Jan 2, 2027 (EventKit 23:59:59 inclusive end).
        let yearBoundaryEvent = Self.makeEvent(
            id: "nye-trip",
            title: "New Year Trip",
            start: Self.makeDate(2026, 12, 30, hour: 0, calendar: utc),
            end: Self.makeDate(2027, 1, 2, hour: 23, minute: 59, second: 59, calendar: utc),
            isAllDay: true
        )
        #expect(EventDateSpan.allDaySpanDays(for: yearBoundaryEvent, calendar: utc) == 4)
        #expect(
            ScheduleEngine.formatMultiDayRange(for: yearBoundaryEvent, calendar: utc)
                == "Dec 30, 2026 – Jan 2, 2027"
        )

        // Non-UTC DST transition week: America/New_York spring forward on Sun Mar 8, 2026 (23h day).
        let nyCal = Self.makeCalendar(identifier: "America/New_York")
        let dstSpringEvent = Self.makeEvent(
            id: "dst-spring",
            title: "Spring Conference",
            start: Self.makeDate(2026, 3, 7, hour: 0, calendar: nyCal),
            end: Self.makeDate(2026, 3, 9, hour: 23, minute: 59, second: 59, calendar: nyCal),
            isAllDay: true
        )
        #expect(EventDateSpan.allDaySpanDays(for: dstSpringEvent, calendar: nyCal) == 3)
        #expect(
            ScheduleEngine.formatMultiDayRange(for: dstSpringEvent, calendar: nyCal)
                == "Mar 7–9"
        )

        let nyGrid = MonthGridBuilder.build(
            monthDate: Self.makeDate(2026, 3, 8, calendar: nyCal),
            selectedDate: Self.makeDate(2026, 3, 8, calendar: nyCal),
            today: Self.makeDate(2026, 3, 8, calendar: nyCal),
            events: [dstSpringEvent],
            calendar: nyCal
        )
        let mar7 = Self.makeDate(2026, 3, 7, calendar: nyCal)
        let mar8 = Self.makeDate(2026, 3, 8, calendar: nyCal)
        let mar9 = Self.makeDate(2026, 3, 9, calendar: nyCal)
        let mar10 = Self.makeDate(2026, 3, 10, calendar: nyCal)
        #expect(nyGrid.days.first { $0.date == mar7 }?.eventCount == 1)
        #expect(nyGrid.days.first { $0.date == mar8 }?.eventCount == 1)
        #expect(nyGrid.days.first { $0.date == mar9 }?.eventCount == 1)
        #expect(nyGrid.days.first { $0.date == mar10 }?.eventCount == 0)

        // Multi-day all-day event (EventKit 23:59:59 end) across days 2–3 in menu bar ticker.
        let threeDayAllDay = Self.makeEvent(
            id: "summit",
            title: "Team Summit",
            start: Self.makeDate(2026, 12, 13, hour: 0, calendar: utc),
            end: Self.makeDate(2026, 12, 15, hour: 23, minute: 59, second: 59, calendar: utc),
            isAllDay: true
        )
        let allSet = CalendarSet.makeAllCalendars()
        let prefs = YoteiPreferences(skipAllDayInMenuBar: false)

        // Day 2 (Dec 14 10:00): still in progress in ticker.
        let day2Ticker = ScheduleEngine.selectMenuBarNextEvent(
            events: [threeDayAllDay],
            sets: [allSet],
            activeSetID: allSet.id,
            preferences: prefs,
            now: Self.makeDate(2026, 12, 14, hour: 10, calendar: utc),
            isScreenSharing: false,
            calendar: utc
        )
        #expect(day2Ticker.tickerEvent?.event.id == "summit")
        #expect(day2Ticker.tickerEvent?.timeState == .inProgress)
        #expect(day2Ticker.tickerEvent?.countdownText == "now")

        // Day 3 (Dec 15 18:00): still in progress in ticker.
        let day3Ticker = ScheduleEngine.selectMenuBarNextEvent(
            events: [threeDayAllDay],
            sets: [allSet],
            activeSetID: allSet.id,
            preferences: prefs,
            now: Self.makeDate(2026, 12, 15, hour: 18, calendar: utc),
            isScreenSharing: false,
            calendar: utc
        )
        #expect(day3Ticker.tickerEvent?.event.id == "summit")
        #expect(day3Ticker.tickerEvent?.timeState == .inProgress)

        // Day 4 (Dec 16 00:01): ended, no longer shown.
        let day4Ticker = ScheduleEngine.selectMenuBarNextEvent(
            events: [threeDayAllDay],
            sets: [allSet],
            activeSetID: allSet.id,
            preferences: prefs,
            now: Self.makeDate(2026, 12, 16, hour: 0, minute: 1, calendar: utc),
            isScreenSharing: false,
            calendar: utc
        )
        #expect(day4Ticker == .noUpcomingEvent)
    }

    // MARK: - 7. Privacy Consistency (I7)

    @Test("isMenuBarHiddenForPrivacy stays in lockstep with menuBarTicker across screen sharing and preference toggles")
    @MainActor
    func privacySingleSourceOfTruthMatchesMenuBarTicker() async {
        let cal = Self.makeCalendar()
        let anchor = Self.makeDate(2026, 12, 13, hour: 10, calendar: cal)
        let event = Self.makeEvent(
            id: "sync",
            title: "Design Review",
            start: Self.makeDate(2026, 12, 13, hour: 10, minute: 15, calendar: cal),
            end: Self.makeDate(2026, 12, 13, hour: 11, minute: 0, calendar: cal)
        )
        let provider = RecordingCalendarProvider(events: [event])
        let setStore = CalendarSetStore(storageURL: nil)
        let monitor = ScreenSharingMonitor(detector: { true })
        let store = YoteiStore(
            calendarProvider: provider,
            setStore: setStore,
            screenSharingMonitor: monitor,
            calendar: cal,
            initialDate: anchor
        )
        await store.refresh()

        // Screen sharing detected + auto-hide OFF -> NOT hidden, event IS shown.
        setStore.updatePreferences { $0.hideEventWhenScreenSharing = false }
        #expect(monitor.isSystemScreenSharing == true)
        #expect(store.isMenuBarHiddenForPrivacy == false)
        #expect(store.menuBarTicker.tickerEvent?.event.id == "sync")

        // Screen sharing detected + auto-hide ON -> hidden.
        setStore.updatePreferences { $0.hideEventWhenScreenSharing = true }
        #expect(store.isMenuBarHiddenForPrivacy == true)
        #expect(store.menuBarTicker == .hiddenForPrivacy)

        // Auto-hide OFF + manual privacy ON -> hidden.
        setStore.updatePreferences { $0.hideEventWhenScreenSharing = false }
        monitor.manualPrivacyMode = true
        #expect(store.isMenuBarHiddenForPrivacy == true)
        #expect(store.menuBarTicker == .hiddenForPrivacy)
    }

    // MARK: - 8. Arrow-Key Modifier Flag Resolver (C1)

    @Test("Resolves arrow keys, Command+arrow month navigation, and keypad Enter despite .function and .numericPad flags")
    func arrowKeyModifierFlagResolverHandlesHardwareFlags() {
        let arrowHardwareFlags: NSEvent.ModifierFlags = [.function, .numericPad]
        let cmdArrowFlags: NSEvent.ModifierFlags = [.command, .function, .numericPad]

        // All 4 unmodified arrow keys with macOS hardware flags (.function + .numericPad).
        #expect(
            PopoverKeyCommand.resolve(keyCode: 123, charactersIgnoringModifiers: nil, modifierFlags: arrowHardwareFlags)
                == .moveSelectedDate(days: -1)
        )
        #expect(
            PopoverKeyCommand.resolve(keyCode: 124, charactersIgnoringModifiers: nil, modifierFlags: arrowHardwareFlags)
                == .moveSelectedDate(days: 1)
        )
        #expect(
            PopoverKeyCommand.resolve(keyCode: 125, charactersIgnoringModifiers: nil, modifierFlags: arrowHardwareFlags)
                == .moveSelectedDate(days: 7)
        )
        #expect(
            PopoverKeyCommand.resolve(keyCode: 126, charactersIgnoringModifiers: nil, modifierFlags: arrowHardwareFlags)
                == .moveSelectedDate(days: -7)
        )

        // ⌘← and ⌘→ month navigation with .command + .function + .numericPad.
        #expect(
            PopoverKeyCommand.resolve(keyCode: 123, charactersIgnoringModifiers: nil, modifierFlags: cmdArrowFlags)
                == .previousMonth
        )
        #expect(
            PopoverKeyCommand.resolve(keyCode: 124, charactersIgnoringModifiers: nil, modifierFlags: cmdArrowFlags)
                == .nextMonth
        )

        // Keypad Enter (keyCode 76 with .numericPad).
        #expect(
            PopoverKeyCommand.resolve(keyCode: 76, charactersIgnoringModifiers: "\r", modifierFlags: [.numericPad])
                == .openPrimaryEvent
        )

        // Arrow day navigation suppressed when an event detail view is open, while Esc still dismisses.
        #expect(
            PopoverKeyCommand.resolve(
                keyCode: 123,
                charactersIgnoringModifiers: nil,
                modifierFlags: arrowHardwareFlags,
                hasSelectedEvent: true
            ) == nil
        )
        #expect(
            PopoverKeyCommand.resolve(
                keyCode: 53,
                charactersIgnoringModifiers: nil,
                modifierFlags: [],
                hasSelectedEvent: true
            ) == .dismissDetailOrClosePopover
        )
    }

    // MARK: - Bonus: Day Rollover Advances Selected Date When Tracking Today (I3)

    @Test("Day rollover advances selectedDate and displayedMonth when user was viewing today, but preserves custom date")
    @MainActor
    func dayRolloverAdvancesTodaySelection() {
        let cal = Self.makeCalendar()
        let dec31 = Self.makeDate(2026, 12, 31, hour: 23, minute: 55, calendar: cal)
        let jan1 = Self.makeDate(2027, 1, 1, hour: 0, minute: 5, calendar: cal)

        let store = YoteiStore(
            calendarProvider: RecordingCalendarProvider(),
            setStore: CalendarSetStore(storageURL: nil),
            screenSharingMonitor: ScreenSharingMonitor(detector: { false }),
            calendar: cal,
            initialDate: dec31
        )

        // User is on "today" (Dec 31) -> rolls over smoothly to Jan 1, 2027!
        store.handleClockOrDayUpdate(currentDate: jan1, forceRefresh: false)
        #expect(store.selectedDate == Self.makeDate(2027, 1, 1, calendar: cal))
        #expect(store.displayedMonth == Self.makeDate(2027, 1, 1, calendar: cal))

        // User explicitly selects Jan 15 -> next day rollover to Jan 2 does NOT override their selection.
        let jan15 = Self.makeDate(2027, 1, 15, calendar: cal)
        store.selectDate(jan15)
        let jan2 = Self.makeDate(2027, 1, 2, hour: 0, minute: 5, calendar: cal)
        store.handleClockOrDayUpdate(currentDate: jan2, forceRefresh: false)
        #expect(store.selectedDate == jan15)
    }

    @Test("Popover open and periodic ticks reset EventKit cache, throttle remote sync, and drop deleted events")
    @MainActor
    func popoverOpenAndPeriodicRefreshDropDeletedEvents() async {
        let cal = Self.makeCalendar()
        let start = Self.makeDate(2026, 12, 18, hour: 10, minute: 0, calendar: cal)
        let pickupEvent = Self.makeEvent(
            id: "aramex-pickup",
            title: "prepareNext return for Aramex pickup",
            start: Self.makeDate(2026, 12, 18, hour: 14, minute: 0, calendar: cal),
            end: Self.makeDate(2026, 12, 18, hour: 15, minute: 0, calendar: cal)
        )
        let provider = MutableCalendarProvider(events: [pickupEvent])
        let store = YoteiStore(
            calendarProvider: provider,
            setStore: CalendarSetStore(storageURL: nil),
            screenSharingMonitor: ScreenSharingMonitor(detector: { false }),
            calendar: cal,
            initialDate: start
        )

        await store.refresh()
        #expect(store.events.map(\.id) == ["aramex-pickup"])

        // Delete the event externally without firing .EKEventStoreChanged.
        await provider.state.setEvents([])

        // Opening the popover immediately resets cache, pulls remote sources, and drops the deleted event.
        store.handlePopoverOpened(currentDate: start.addingTimeInterval(5))
        await store.waitForScheduledRefresh()
        #expect(store.events.isEmpty)

        // Rapid second popover open 10s later still resets local cache, but throttles remote source pull.
        store.handlePopoverOpened(currentDate: start.addingTimeInterval(15))
        await store.waitForScheduledRefresh()

        // Popover open 40s after the first remote sync pulls remote sources again.
        store.handlePopoverOpened(currentDate: start.addingTimeInterval(45))
        await store.waitForScheduledRefresh()

        let prepareCallsAfterPopover = await provider.state.recordedPrepareCalls()
        #expect(prepareCallsAfterPopover == [false, true, false, true])

        // Re-add an event, then delete it and verify periodic clock tick (3 min later) drops it automatically.
        await provider.state.setEvents([pickupEvent])
        await store.refresh()
        #expect(store.events.count == 1)

        await provider.state.setEvents([])
        store.handleClockOrDayUpdate(currentDate: start.addingTimeInterval(45 + 60), forceRefresh: false)
        await store.waitForScheduledRefresh()
        #expect(store.events.count == 1) // < 3 min: not due yet

        store.handleClockOrDayUpdate(currentDate: start.addingTimeInterval(45 + 185), forceRefresh: false)
        await store.waitForScheduledRefresh()
        #expect(store.events.isEmpty) // >= 3 min: periodic refresh pulled and dropped it
    }
}
