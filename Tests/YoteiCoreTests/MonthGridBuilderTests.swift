import Foundation
import Testing
@testable import YoteiCore

@Suite("MonthGridBuilder")
struct MonthGridBuilderTests {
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
        let comps = DateComponents(
            timeZone: cal.timeZone,
            year: year,
            month: month,
            day: day,
            hour: hour,
            minute: minute,
            second: second
        )
        return cal.date(from: comps)!
    }

    private static func makeEvent(
        id: String = UUID().uuidString,
        calendarID: String = "cal-1",
        color: CalendarColor = .blue,
        title: String = "Event",
        start: Date,
        end: Date,
        isAllDay: Bool = false
    ) -> CalendarEvent {
        CalendarEvent(
            id: id,
            eventIdentifier: id,
            calendarID: calendarID,
            calendarTitle: "Cal",
            accountTitle: "iCloud",
            calendarColor: color,
            title: title,
            startDate: start,
            endDate: end,
            isAllDay: isAllDay
        )
    }

    @Test("Always returns exactly 42 cells (6x7) across 4-row, 5-row, and 6-row months")
    func alwaysReturns42Cells() {
        let cal = Self.utcCalendar()
        let months = [
            Self.makeDate(2026, 2, 1),  // Feb 2026: starts Sun, 28 days (4-row natural month)
            Self.makeDate(2026, 12, 1), // Dec 2026: starts Tue, 31 days (5-row natural month)
            Self.makeDate(2026, 5, 1),  // May 2026: starts Fri, 31 days (6-row on Sunday start)
            Self.makeDate(2026, 8, 1)   // Aug 2026: starts Sat, 31 days (6-row on Monday start)
        ]

        for firstWeekday in FirstWeekday.allCases {
            for month in months {
                let grid = MonthGridBuilder.build(
                    monthDate: month,
                    selectedDate: month,
                    today: month,
                    firstWeekday: firstWeekday,
                    events: [],
                    calendar: cal
                )
                #expect(grid.days.count == 42)
                #expect(grid.weeks.count == 6)
                #expect(grid.weeks.allSatisfy { $0.count == 7 })
                #expect(grid.weekdaySymbols.count == 7)
            }
        }
    }

    @Test("Respects Sunday vs Monday first weekday and leading out-of-month days")
    func respectsFirstWeekday() {
        let cal = Self.utcCalendar()
        // Dec 1, 2026 is a Tuesday (weekday = 3).
        let dec2026 = Self.makeDate(2026, 12, 13)

        let sundayGrid = MonthGridBuilder.build(
            monthDate: dec2026,
            selectedDate: dec2026,
            today: dec2026,
            firstWeekday: .sunday,
            events: [],
            calendar: cal
        )
        #expect(sundayGrid.weekdaySymbols.first == "Sun")
        // Sun Nov 29, Mon Nov 30, Tue Dec 1
        #expect(sundayGrid.days[0].dayNumber == 29)
        #expect(!sundayGrid.days[0].isInDisplayedMonth)
        #expect(sundayGrid.days[1].dayNumber == 30)
        #expect(!sundayGrid.days[1].isInDisplayedMonth)
        #expect(sundayGrid.days[2].dayNumber == 1)
        #expect(sundayGrid.days[2].isInDisplayedMonth)

        let mondayGrid = MonthGridBuilder.build(
            monthDate: dec2026,
            selectedDate: dec2026,
            today: dec2026,
            firstWeekday: .monday,
            events: [],
            calendar: cal
        )
        #expect(mondayGrid.weekdaySymbols.first == "Mon")
        // Mon Nov 30, Tue Dec 1
        #expect(mondayGrid.days[0].dayNumber == 30)
        #expect(!mondayGrid.days[0].isInDisplayedMonth)
        #expect(mondayGrid.days[1].dayNumber == 1)
        #expect(mondayGrid.days[1].isInDisplayedMonth)
    }

    @Test("Deduplicates calendar colors and caps indicator dots at 3 while preserving eventCount")
    func capsIndicatorDotsAtThree() {
        let cal = Self.utcCalendar()
        let day = Self.makeDate(2026, 12, 13)
        let events = [
            Self.makeEvent(id: "e1", calendarID: "c1", color: .blue, start: Self.makeDate(2026, 12, 13, hour: 9), end: Self.makeDate(2026, 12, 13, hour: 10)),
            Self.makeEvent(id: "e2", calendarID: "c1", color: .blue, start: Self.makeDate(2026, 12, 13, hour: 10), end: Self.makeDate(2026, 12, 13, hour: 11)),
            Self.makeEvent(id: "e3", calendarID: "c2", color: .green, start: Self.makeDate(2026, 12, 13, hour: 11), end: Self.makeDate(2026, 12, 13, hour: 12)),
            Self.makeEvent(id: "e4", calendarID: "c3", color: .orange, start: Self.makeDate(2026, 12, 13, hour: 12), end: Self.makeDate(2026, 12, 13, hour: 13)),
            Self.makeEvent(id: "e5", calendarID: "c4", color: .purple, start: Self.makeDate(2026, 12, 13, hour: 13), end: Self.makeDate(2026, 12, 13, hour: 14))
        ]

        let grid = MonthGridBuilder.build(
            monthDate: day,
            selectedDate: day,
            today: day,
            events: events,
            calendar: cal
        )

        let cell = grid.days.first { $0.date == day }!
        #expect(cell.eventCount == 5)
        #expect(cell.indicatorColors == [.blue, .green, .orange])
        #expect(cell.isToday)
        #expect(cell.isSelected)
    }

    @Test("Handles all-day exclusive midnight end dates and EventKit 23:59:59 end dates without bleeding into next day")
    func handlesAllDayEndDateBoundaries() {
        let cal = Self.utcCalendar()
        let dec13 = Self.makeDate(2026, 12, 13)
        let dec14 = Self.makeDate(2026, 12, 14)
        let dec15 = Self.makeDate(2026, 12, 15)
        let dec16 = Self.makeDate(2026, 12, 16)

        let exclusiveSingleDay = Self.makeEvent(
            id: "allday-exclusive",
            color: .blue,
            start: Self.makeDate(2026, 12, 13, hour: 0),
            end: Self.makeDate(2026, 12, 14, hour: 0),
            isAllDay: true
        )
        let eventKitSingleDay = Self.makeEvent(
            id: "allday-ek",
            color: .green,
            start: Self.makeDate(2026, 12, 13, hour: 0),
            end: Self.makeDate(2026, 12, 13, hour: 23, minute: 59, second: 59),
            isAllDay: true
        )
        let multiDay = Self.makeEvent(
            id: "allday-multi",
            color: .orange,
            start: Self.makeDate(2026, 12, 13, hour: 0),
            end: Self.makeDate(2026, 12, 16, hour: 0),
            isAllDay: true
        )

        let grid = MonthGridBuilder.build(
            monthDate: dec13,
            selectedDate: dec13,
            today: dec13,
            events: [exclusiveSingleDay, eventKitSingleDay, multiDay],
            calendar: cal
        )

        let cell13 = grid.days.first { $0.date == dec13 }!
        let cell14 = grid.days.first { $0.date == dec14 }!
        let cell15 = grid.days.first { $0.date == dec15 }!
        let cell16 = grid.days.first { $0.date == dec16 }!

        #expect(cell13.eventCount == 3)
        #expect(cell14.eventCount == 1)
        #expect(cell14.indicatorColors == [.orange])
        #expect(cell15.eventCount == 1)
        #expect(cell16.eventCount == 0)
    }

    @Test("Filters month indicators by active Calendar Set")
    func filtersByCalendarSet() {
        let cal = Self.utcCalendar()
        let day = Self.makeDate(2026, 12, 13)
        let workSet = CalendarSet(name: "Work", calendarIDs: ["work"])

        let events = [
            Self.makeEvent(id: "w", calendarID: "work", color: .indigo, start: Self.makeDate(2026, 12, 13, hour: 10), end: Self.makeDate(2026, 12, 13, hour: 11)),
            Self.makeEvent(id: "p", calendarID: "personal", color: .blue, start: Self.makeDate(2026, 12, 13, hour: 12), end: Self.makeDate(2026, 12, 13, hour: 13))
        ]

        let grid = MonthGridBuilder.build(
            monthDate: day,
            selectedDate: day,
            today: day,
            events: events,
            calendarSet: workSet,
            calendar: cal
        )

        let cell = grid.days.first { $0.date == day }!
        #expect(cell.eventCount == 1)
        #expect(cell.indicatorColors == [.indigo])
    }
}
