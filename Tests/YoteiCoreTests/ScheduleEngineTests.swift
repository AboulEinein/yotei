import Foundation
import Testing
@testable import YoteiCore

@Suite("ScheduleEngine")
struct ScheduleEngineTests {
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
        minute: Int = 0
    ) -> Date {
        let cal = utcCalendar()
        return cal.date(
            from: DateComponents(
                timeZone: cal.timeZone,
                year: year,
                month: month,
                day: day,
                hour: hour,
                minute: minute
            )
        )!
    }

    private static func makeEvent(
        id: String = UUID().uuidString,
        calendarID: String = "work",
        title: String,
        start: Date,
        end: Date,
        isAllDay: Bool = false,
        status: AttendeeStatus = .accepted
    ) -> CalendarEvent {
        CalendarEvent(
            id: id,
            eventIdentifier: id,
            calendarID: calendarID,
            calendarTitle: calendarID.capitalized,
            accountTitle: "Account",
            calendarColor: .indigo,
            title: title,
            startDate: start,
            endDate: end,
            isAllDay: isAllDay,
            currentUserStatus: status
        )
    }

    @Test("Computes past, inProgress, imminent, and upcoming event time states accurately")
    func computesEventTimeStates() {
        let cal = Self.utcCalendar()
        let now = Self.makeDate(2026, 12, 13, hour: 10, minute: 0)

        let past = Self.makeEvent(title: "Past", start: Self.makeDate(2026, 12, 13, hour: 8, minute: 0), end: Self.makeDate(2026, 12, 13, hour: 9, minute: 30))
        let inProgress = Self.makeEvent(title: "Now", start: Self.makeDate(2026, 12, 13, hour: 9, minute: 45), end: Self.makeDate(2026, 12, 13, hour: 10, minute: 30))
        let imminent = Self.makeEvent(title: "Soon", start: Self.makeDate(2026, 12, 13, hour: 10, minute: 20), end: Self.makeDate(2026, 12, 13, hour: 11, minute: 0))
        let upcoming = Self.makeEvent(title: "Later", start: Self.makeDate(2026, 12, 13, hour: 11, minute: 0), end: Self.makeDate(2026, 12, 13, hour: 12, minute: 0))

        #expect(ScheduleEngine.eventTimeState(for: past, now: now, calendar: cal) == .past)
        #expect(ScheduleEngine.eventTimeState(for: inProgress, now: now, calendar: cal) == .inProgress)
        #expect(ScheduleEngine.eventTimeState(for: imminent, now: now, calendar: cal) == .imminent)
        #expect(ScheduleEngine.eventTimeState(for: upcoming, now: now, calendar: cal) == .upcoming)
    }

    @Test("Deduplicates multi-day all-day events across upcoming days while showing them when a spanned day is selected")
    func deduplicatesMultiDayAllDayEvents() {
        let cal = Self.utcCalendar()
        let now = Self.makeDate(2026, 12, 13, hour: 9, minute: 0)

        let offsite = Self.makeEvent(
            id: "offsite",
            title: "Offsite",
            start: Self.makeDate(2026, 12, 13),
            end: Self.makeDate(2026, 12, 16), // Dec 13, 14, 15
            isAllDay: true
        )
        let dec14Meeting = Self.makeEvent(
            id: "m14",
            title: "Sync",
            start: Self.makeDate(2026, 12, 14, hour: 11, minute: 0),
            end: Self.makeDate(2026, 12, 14, hour: 12, minute: 0)
        )
        let dec15Meeting = Self.makeEvent(
            id: "m15",
            title: "Demo",
            start: Self.makeDate(2026, 12, 15, hour: 15, minute: 0),
            end: Self.makeDate(2026, 12, 15, hour: 16, minute: 0)
        )

        // Starting from Dec 13: Offsite appears ONLY on Dec 13 with range label "Dec 13–15".
        let sectionsFrom13 = ScheduleEngine.buildSections(
            selectedDate: Self.makeDate(2026, 12, 13),
            now: now,
            horizonDays: 5,
            events: [offsite, dec14Meeting, dec15Meeting],
            calendar: cal
        )
        #expect(sectionsFrom13.count == 3)
        #expect(sectionsFrom13[0].allDayItems.count == 1)
        #expect(sectionsFrom13[0].allDayItems[0].multiDayRangeLabel == "Dec 13–15")
        #expect(sectionsFrom13[1].allDayItems.isEmpty)
        #expect(sectionsFrom13[2].allDayItems.isEmpty)

        // Clicking directly on Dec 14: Offsite DOES appear on Dec 14 with its range label, and NOT on Dec 15.
        let sectionsFrom14 = ScheduleEngine.buildSections(
            selectedDate: Self.makeDate(2026, 12, 14),
            now: now,
            horizonDays: 5,
            events: [offsite, dec14Meeting, dec15Meeting],
            calendar: cal
        )
        #expect(sectionsFrom14.count == 2)
        #expect(sectionsFrom14[0].allDayItems.count == 1)
        #expect(sectionsFrom14[0].allDayItems[0].multiDayRangeLabel == "Dec 13–15")
        #expect(sectionsFrom14[1].allDayItems.isEmpty)
    }

    @Test("STRICT PRIVACY: Pinned menu bar set with no events NEVER falls back to other calendars")
    func strictMenuBarPrivacyNeverFallsBack() {
        let cal = Self.utcCalendar()
        let now = Self.makeDate(2026, 12, 13, hour: 10, minute: 0)

        let workSet = CalendarSet(name: "Work", calendarIDs: ["work"])
        let personalSet = CalendarSet(name: "Personal", calendarIDs: ["personal"])
        let allSet = CalendarSet.makeAllCalendars()

        let personalEvent = Self.makeEvent(
            id: "therapy",
            calendarID: "personal",
            title: "Private Appointment",
            start: Self.makeDate(2026, 12, 13, hour: 10, minute: 10),
            end: Self.makeDate(2026, 12, 13, hour: 11, minute: 0)
        )

        // Menu bar follows the active set (Work) and never falls back to Personal calendars outside the active set.
        let prefs = YoteiPreferences(menuBarDisplayMode: .dateAndNextEvent)
        let state = ScheduleEngine.selectMenuBarNextEvent(
            events: [personalEvent],
            sets: [workSet, personalSet, allSet],
            activeSetID: workSet.id,
            preferences: prefs,
            now: now,
            isScreenSharing: false,
            calendar: cal
        )

        #expect(state == .noUpcomingEvent)
    }

    @Test("Excludes specific calendars per Calendar Set from menu bar upcoming events while keeping them visible in the popover")
    func excludesSpecificCalendarsFromMenuBarOnly() {
        let cal = Self.utcCalendar()
        let now = Self.makeDate(2026, 12, 13, hour: 10, minute: 0)

        let workAndFamilySet = CalendarSet(
            name: "Work + Family",
            calendarIDs: ["work", "shared-trainings"],
            menuBarExcludedCalendarIDs: ["shared-trainings"]
        )
        let weekendSet = CalendarSet(
            name: "Weekend",
            calendarIDs: ["shared-trainings"],
            menuBarExcludedCalendarIDs: []
        )
        let allSet = CalendarSet.makeAllCalendars()

        let trainingEvent = Self.makeEvent(
            id: "training",
            calendarID: "shared-trainings",
            title: "Daughter's Training",
            start: Self.makeDate(2026, 12, 13, hour: 10, minute: 10),
            end: Self.makeDate(2026, 12, 13, hour: 11, minute: 0)
        )
        let workEvent = Self.makeEvent(
            id: "standup",
            calendarID: "work",
            title: "Design Review",
            start: Self.makeDate(2026, 12, 13, hour: 10, minute: 18),
            end: Self.makeDate(2026, 12, 13, hour: 11, minute: 0)
        )

        let prefs = YoteiPreferences(menuBarDisplayMode: .dateAndNextEvent)

        // In Work + Family, shared-trainings is excluded -> menu bar surfaces Design Review instead.
        let workTicker = ScheduleEngine.selectMenuBarNextEvent(
            events: [trainingEvent, workEvent],
            sets: [workAndFamilySet, weekendSet, allSet],
            activeSetID: workAndFamilySet.id,
            preferences: prefs,
            now: now,
            isScreenSharing: false,
            calendar: cal
        )
        #expect(workTicker.tickerEvent?.event.id == "standup")
        #expect(workTicker.tickerEvent?.formattedLabel == "Design Review · in 18m")

        // In Weekend, shared-trainings is NOT excluded -> menu bar surfaces Daughter's Training!
        let weekendTicker = ScheduleEngine.selectMenuBarNextEvent(
            events: [trainingEvent, workEvent],
            sets: [workAndFamilySet, weekendSet, allSet],
            activeSetID: weekendSet.id,
            preferences: prefs,
            now: now,
            isScreenSharing: false,
            calendar: cal
        )
        #expect(weekendTicker.tickerEvent?.event.id == "training")

        // If only excluded calendar events exist in the active set, menu bar shows no upcoming event.
        let onlyExcluded = ScheduleEngine.selectMenuBarNextEvent(
            events: [trainingEvent],
            sets: [workAndFamilySet, weekendSet, allSet],
            activeSetID: workAndFamilySet.id,
            preferences: prefs,
            now: now,
            isScreenSharing: false,
            calendar: cal
        )
        #expect(onlyExcluded == .noUpcomingEvent)

        // Popover schedule sections STILL show the excluded calendar's event!
        let sections = ScheduleEngine.buildSections(
            selectedDate: now,
            now: now,
            horizonDays: 1,
            events: [trainingEvent, workEvent],
            calendarSet: workAndFamilySet,
            calendar: cal
        )
        let popoverEventIDs = sections.flatMap { $0.timedItems.map(\.event.id) }
        #expect(popoverEventIDs.contains("training"))
        #expect(popoverEventIDs.contains("standup"))
    }

    @Test("Prioritizes upcoming event within 15m over currently in-progress event")
    func prioritizesSoonUpcomingOverInProgress() {
        let cal = Self.utcCalendar()
        let now = Self.makeDate(2026, 12, 13, hour: 10, minute: 0)
        let allSet = CalendarSet.makeAllCalendars()

        let active = Self.makeEvent(
            id: "active",
            title: "Current Sync",
            start: Self.makeDate(2026, 12, 13, hour: 9, minute: 30),
            end: Self.makeDate(2026, 12, 13, hour: 10, minute: 20)
        )
        let startingSoon = Self.makeEvent(
            id: "soon",
            title: "Next Call",
            start: Self.makeDate(2026, 12, 13, hour: 10, minute: 12),
            end: Self.makeDate(2026, 12, 13, hour: 11, minute: 0)
        )
        let startingLater = Self.makeEvent(
            id: "later",
            title: "Later Call",
            start: Self.makeDate(2026, 12, 13, hour: 10, minute: 45),
            end: Self.makeDate(2026, 12, 13, hour: 11, minute: 30)
        )

        // With event in 12m (<= 15m): chooses upcoming.
        let soonState = ScheduleEngine.selectMenuBarNextEvent(
            events: [active, startingSoon],
            sets: [allSet],
            activeSetID: allSet.id,
            preferences: YoteiPreferences(),
            now: now,
            isScreenSharing: false,
            calendar: cal
        )
        #expect(soonState.tickerEvent?.event.id == "soon")
        #expect(soonState.tickerEvent?.countdownText == "in 12m")

        // With next event in 45m (> 15m): chooses currently in-progress event.
        let liveState = ScheduleEngine.selectMenuBarNextEvent(
            events: [active, startingLater],
            sets: [allSet],
            activeSetID: allSet.id,
            preferences: YoteiPreferences(),
            now: now,
            isScreenSharing: false,
            calendar: cal
        )
        #expect(liveState.tickerEvent?.event.id == "active")
        #expect(liveState.tickerEvent?.countdownText == "now · 20m left")
    }

    @Test("Honors screen sharing auto-hide, countdown-only privacy mode, date-only mode, skip filters, and lookahead")
    func honorsPrivacyAndFilterPreferences() {
        let cal = Self.utcCalendar()
        let now = Self.makeDate(2026, 12, 13, hour: 10, minute: 0)
        let allSet = CalendarSet.makeAllCalendars()

        let allDay = Self.makeEvent(
            id: "allday",
            title: "All Day Summit",
            start: Self.makeDate(2026, 12, 13),
            end: Self.makeDate(2026, 12, 14),
            isAllDay: true
        )
        let declined = Self.makeEvent(
            id: "declined",
            title: "Skipped Meeting",
            start: Self.makeDate(2026, 12, 13, hour: 10, minute: 10),
            end: Self.makeDate(2026, 12, 13, hour: 10, minute: 40),
            status: .declined
        )
        let longTitleEvent = Self.makeEvent(
            id: "real",
            title: "Quarterly Architecture Planning and Review Session",
            start: Self.makeDate(2026, 12, 13, hour: 10, minute: 18),
            end: Self.makeDate(2026, 12, 13, hour: 11, minute: 0)
        )
        let farFuture = Self.makeEvent(
            id: "far",
            title: "Late Evening Call",
            start: Self.makeDate(2026, 12, 13, hour: 19, minute: 0), // 9h away
            end: Self.makeDate(2026, 12, 13, hour: 20, minute: 0)
        )

        // Screen sharing auto-hide.
        let screenShareHidden = ScheduleEngine.selectMenuBarNextEvent(
            events: [longTitleEvent],
            sets: [allSet],
            activeSetID: allSet.id,
            preferences: YoteiPreferences(hideEventWhenScreenSharing: true),
            now: now,
            isScreenSharing: true,
            calendar: cal
        )
        #expect(screenShareHidden == .hiddenForPrivacy)

        // Countdown-only privacy mode hides event title.
        let countdownOnly = ScheduleEngine.selectMenuBarNextEvent(
            events: [allDay, declined, longTitleEvent],
            sets: [allSet],
            activeSetID: allSet.id,
            preferences: YoteiPreferences(privacyCountdownOnly: true),
            now: now,
            isScreenSharing: false,
            calendar: cal
        )
        #expect(countdownOnly.tickerEvent?.event.id == "real")
        #expect(countdownOnly.tickerEvent?.displayTitle == "Next")
        #expect(countdownOnly.tickerEvent?.formattedLabel == "Next · 18m")

        // Date-only mode.
        let dateOnly = ScheduleEngine.selectMenuBarNextEvent(
            events: [longTitleEvent],
            sets: [allSet],
            activeSetID: allSet.id,
            preferences: YoteiPreferences(menuBarDisplayMode: .dateOnly),
            now: now,
            isScreenSharing: false,
            calendar: cal
        )
        #expect(dateOnly == .dateOnly)

        // Title truncation to maxMenuBarTitleLength.
        let truncated = ScheduleEngine.selectMenuBarNextEvent(
            events: [longTitleEvent],
            sets: [allSet],
            activeSetID: allSet.id,
            preferences: YoteiPreferences(maxMenuBarTitleLength: 16),
            now: now,
            isScreenSharing: false,
            calendar: cal
        )
        #expect((truncated.tickerEvent?.displayTitle.count ?? 0) <= 16)
        #expect(truncated.tickerEvent?.displayTitle.hasSuffix("…") == true)

        // Lookahead window excludes 9h-away event when lookahead is 8h, includes when 24h.
        let outside8h = ScheduleEngine.selectMenuBarNextEvent(
            events: [farFuture],
            sets: [allSet],
            activeSetID: allSet.id,
            preferences: YoteiPreferences(menuBarLookaheadHours: 8),
            now: now,
            isScreenSharing: false,
            calendar: cal
        )
        #expect(outside8h == .noUpcomingEvent)

        let inside24h = ScheduleEngine.selectMenuBarNextEvent(
            events: [farFuture],
            sets: [allSet],
            activeSetID: allSet.id,
            preferences: YoteiPreferences(menuBarLookaheadHours: 24),
            now: now,
            isScreenSharing: false,
            calendar: cal
        )
        #expect(inside24h.tickerEvent?.event.id == "far")
        #expect(inside24h.tickerEvent?.countdownText == "in 9h")
    }

    @Test("Computes compact ticker metadata, proximity thresholds, and backward-compatible default style")
    func compactTickerStylesAndProximityThresholds() throws {
        let cal = Self.utcCalendar()
        let now = Self.makeDate(2026, 6, 15, hour: 10, minute: 0)
        let allSet = CalendarSet.makeAllCalendars()

        // Default style should be .stacked (Option 1) and legacy JSON without key should decode to .stacked.
        #expect(YoteiPreferences().menuBarTickerStyle == .stacked)
        let legacyJSON = Data("{\"menuBarDisplayMode\":\"dateAndNextEvent\"}".utf8)
        let decoded = try JSONDecoder().decode(YoteiPreferences.self, from: legacyJSON)
        #expect(decoded.menuBarTickerStyle == .stacked)

        // 1. Live event (25m left): imminent + within proximity + clean stacked subtitle & terse countdown.
        let liveEvent = Self.makeEvent(
            id: "live",
            calendarID: "cal-work",
            title: "Architecture Deep Dive",
            start: Self.makeDate(2026, 6, 15, hour: 9, minute: 45),
            end: Self.makeDate(2026, 6, 15, hour: 10, minute: 25)
        )
        let liveState = ScheduleEngine.selectMenuBarNextEvent(
            events: [liveEvent],
            sets: [allSet],
            activeSetID: allSet.id,
            preferences: YoteiPreferences(menuBarTickerStyle: .autoCompact, maxMenuBarTitleLength: 16),
            now: now,
            isScreenSharing: false,
            calendar: cal
        )
        let livePayload = try #require(liveState.tickerEvent)
        #expect(livePayload.tickerStyle == .autoCompact)
        #expect(livePayload.isWithinProximityWindow == true)
        #expect(livePayload.isImminentOrLive == true)
        #expect(livePayload.shortCountdownText == "25m")
        #expect(livePayload.stackedSubtitle == "Now · 25m left")
        #expect(livePayload.compactLabel == "\(livePayload.displayTitle) · 25m")

        // 2. Event 20m away: within 30m proximity (expands autoCompact), NOT imminent (> 15m).
        let midEvent = Self.makeEvent(
            id: "mid",
            calendarID: "cal-work",
            title: "Design Review",
            start: Self.makeDate(2026, 6, 15, hour: 10, minute: 20),
            end: Self.makeDate(2026, 6, 15, hour: 11, minute: 0)
        )
        let midState = ScheduleEngine.selectMenuBarNextEvent(
            events: [midEvent],
            sets: [allSet],
            activeSetID: allSet.id,
            preferences: YoteiPreferences(menuBarTickerStyle: .dotBadge),
            now: now,
            isScreenSharing: false,
            calendar: cal
        )
        let midPayload = try #require(midState.tickerEvent)
        #expect(midPayload.isWithinProximityWindow == true)
        #expect(midPayload.isImminentOrLive == false)
        #expect(midPayload.shortCountdownText == "20m")
        #expect(midPayload.stackedSubtitle == "in 20m")

        // 3. Event 2h 10m away: outside 30m proximity, terse countdown drops minutes at >= 2h.
        let laterEvent = Self.makeEvent(
            id: "later",
            calendarID: "cal-work",
            title: "Client Roadmap Sync",
            start: Self.makeDate(2026, 6, 15, hour: 12, minute: 10),
            end: Self.makeDate(2026, 6, 15, hour: 13, minute: 0)
        )
        let laterState = ScheduleEngine.selectMenuBarNextEvent(
            events: [laterEvent],
            sets: [allSet],
            activeSetID: allSet.id,
            preferences: YoteiPreferences(menuBarTickerStyle: .autoCompact),
            now: now,
            isScreenSharing: false,
            calendar: cal
        )
        let laterPayload = try #require(laterState.tickerEvent)
        #expect(laterPayload.isWithinProximityWindow == false)
        #expect(laterPayload.isImminentOrLive == false)
        #expect(laterPayload.shortCountdownText == "2h")
        #expect(laterPayload.stackedSubtitle == "in 2h 10m")

        // 4. Event 1h 15m away keeps compact "1h15m".
        #expect(ScheduleEngine.formatTerseDurationMinutes(75 * 60) == "1h15m")
        #expect(ScheduleEngine.formatTerseDurationMinutes(60 * 60) == "1h")
        #expect(ScheduleEngine.formatTerseDurationMinutes(14 * 60) == "14m")
    }

    @Test("popoverTransparency defaults to 10%, decodes backward-compatibly, and clamps out-of-range values")
    func popoverTransparencyDefaultsAndClamping() throws {
        #expect(YoteiPreferences().popoverTransparency == 0.10)
        #expect(YoteiPreferences(popoverTransparency: -0.4).popoverTransparency == 0.0)
        #expect(YoteiPreferences(popoverTransparency: 1.8).popoverTransparency == 1.0)

        let legacyJSON = Data("{\"menuBarDisplayMode\":\"dateAndNextEvent\"}".utf8)
        let decodedLegacy = try JSONDecoder().decode(YoteiPreferences.self, from: legacyJSON)
        #expect(decodedLegacy.popoverTransparency == 0.10)

        let outOfRangeJSON = Data("{\"popoverTransparency\":2.5}".utf8)
        let decodedClamped = try JSONDecoder().decode(YoteiPreferences.self, from: outOfRangeJSON)
        #expect(decodedClamped.popoverTransparency == 1.0)

        let roundTripped = try JSONDecoder().decode(
            YoteiPreferences.self,
            from: JSONEncoder().encode(YoteiPreferences(popoverTransparency: 0.35))
        )
        #expect(roundTripped.popoverTransparency == 0.35)
    }
}
