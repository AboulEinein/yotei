import Foundation

/// Shared date-boundary calculations ensuring consistent day overlap semantics for all-day and timed events.
public enum EventDateSpan {
    /// Returns the half-open day interval `[startDay, exclusiveEndDay)` occupied by an all-day event.
    ///
    /// Handles both exclusive-midnight end dates (e.g. `Dec 13 00:00 -> Dec 14 00:00` = Dec 13 only)
    /// and EventKit's inclusive `23:59:59` end dates (e.g. `Dec 13 00:00 -> Dec 13 23:59:59` = Dec 13 only).
    public static func allDayDayBounds(
        for event: CalendarEvent,
        calendar: Calendar = .current
    ) -> (startDay: Date, exclusiveEndDay: Date) {
        let startDay = calendar.startOfDay(for: event.startDate)
        guard event.endDate > event.startDate else {
            let nextDay = calendar.date(byAdding: .day, value: 1, to: startDay) ?? startDay.addingTimeInterval(86_400)
            return (startDay, nextDay)
        }

        let endStartOfDay = calendar.startOfDay(for: event.endDate)
        if event.endDate == endStartOfDay {
            // Exclusive midnight boundary (e.g. Dec 13 00:00 -> Dec 14 00:00 belongs only to Dec 13).
            if endStartOfDay <= startDay {
                let nextDay = calendar.date(byAdding: .day, value: 1, to: startDay) ?? startDay.addingTimeInterval(86_400)
                return (startDay, nextDay)
            }
            return (startDay, endStartOfDay)
        } else {
            // Non-midnight end (e.g. EventKit 23:59:59): include the calendar day of `endDate`.
            let nextAfterEnd = calendar.date(byAdding: .day, value: 1, to: endStartOfDay)
                ?? endStartOfDay.addingTimeInterval(86_400)
            return (startDay, max(nextAfterEnd, startDay.addingTimeInterval(86_400)))
        }
    }

    /// Number of calendar days covered by an all-day event (at least 1).
    public static func allDaySpanDays(for event: CalendarEvent, calendar: Calendar = .current) -> Int {
        let bounds = allDayDayBounds(for: event, calendar: calendar)
        let days = calendar.dateComponents([.day], from: bounds.startDay, to: bounds.exclusiveEndDay).day ?? 1
        return max(1, days)
    }

    /// Returns `true` if `event` overlaps the calendar day containing `dayDate`.
    public static func overlaps(
        event: CalendarEvent,
        day dayDate: Date,
        calendar: Calendar = .current
    ) -> Bool {
        let dayStart = calendar.startOfDay(for: dayDate)

        if event.isAllDay {
            let bounds = allDayDayBounds(for: event, calendar: calendar)
            return bounds.startDay <= dayStart && dayStart < bounds.exclusiveEndDay
        }

        let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) ?? dayStart.addingTimeInterval(86_400)
        if event.endDate <= event.startDate {
            return event.startDate >= dayStart && event.startDate < dayEnd
        }
        return event.startDate < dayEnd && event.endDate > dayStart
    }
}

/// A single cell in the fixed 6×7 month grid.
public struct MonthGridDay: Identifiable, Sendable, Hashable {
    public var id: Date { date }
    public let date: Date
    public let dayNumber: Int
    public let isInDisplayedMonth: Bool
    public let isToday: Bool
    public let isSelected: Bool
    /// Distinct calendar colors active on this day, capped at 3.
    public let indicatorColors: [CalendarColor]
    public let eventCount: Int

    public init(
        date: Date,
        dayNumber: Int,
        isInDisplayedMonth: Bool,
        isToday: Bool,
        isSelected: Bool,
        indicatorColors: [CalendarColor],
        eventCount: Int
    ) {
        self.date = date
        self.dayNumber = dayNumber
        self.isInDisplayedMonth = isInDisplayedMonth
        self.isToday = isToday
        self.isSelected = isSelected
        self.indicatorColors = indicatorColors
        self.eventCount = eventCount
    }
}

/// Fixed 42-cell (6 rows × 7 columns) month grid ready for rendering.
public struct MonthGrid: Sendable, Hashable {
    public let monthStart: Date
    /// 7 weekday header symbols rotated to start at `firstWeekday`.
    public let weekdaySymbols: [String]
    /// Always contains exactly 42 `MonthGridDay` cells.
    public let days: [MonthGridDay]

    public init(monthStart: Date, weekdaySymbols: [String], days: [MonthGridDay]) {
        self.monthStart = monthStart
        self.weekdaySymbols = weekdaySymbols
        self.days = days
    }

    /// The 42 cells grouped into 6 rows of 7 days.
    public var weeks: [[MonthGridDay]] {
        stride(from: 0, to: days.count, by: 7).map { start in
            Array(days[start..<min(start + 7, days.count)])
        }
    }
}

/// Pure builder for fixed 42-cell month grids with per-day calendar color dots.
public enum MonthGridBuilder {
    public static let cellCount = 42
    public static let maxIndicatorDots = 3

    /// Builds a 42-cell (6×7) `MonthGrid` for `monthDate`.
    public static func build(
        monthDate: Date,
        selectedDate: Date,
        today: Date,
        firstWeekday: FirstWeekday = .sunday,
        events: [CalendarEvent],
        calendarSet: CalendarSet? = nil,
        calendar: Calendar = .current
    ) -> MonthGrid {
        let monthComponents = calendar.dateComponents([.year, .month], from: monthDate)
        let monthStart = calendar.startOfDay(
            for: calendar.date(from: monthComponents) ?? monthDate
        )

        let displayedYear = calendar.component(.year, from: monthStart)
        let displayedMonth = calendar.component(.month, from: monthStart)

        let selectedDay = calendar.startOfDay(for: selectedDate)
        let todayDay = calendar.startOfDay(for: today)

        let firstDayWeekday = calendar.component(.weekday, from: monthStart)
        let leadingOffset = (firstDayWeekday - firstWeekday.rawValue + 7) % 7
        let gridStart = calendar.startOfDay(
            for: calendar.date(byAdding: .day, value: -leadingOffset, to: monthStart) ?? monthStart
        )

        let filteredEvents: [CalendarEvent]
        if let calendarSet {
            filteredEvents = events.filter { calendarSet.includes(calendarID: $0.calendarID) }
        } else {
            filteredEvents = events
        }

        let sortedEvents = filteredEvents.sorted { lhs, rhs in
            if lhs.startDate != rhs.startDate {
                return lhs.startDate < rhs.startDate
            }
            return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
        }

        var cells: [MonthGridDay] = []
        cells.reserveCapacity(cellCount)

        for offset in 0..<cellCount {
            let rawDate = calendar.date(byAdding: .day, value: offset, to: gridStart) ?? gridStart
            let dayStart = calendar.startOfDay(for: rawDate)

            let cellYear = calendar.component(.year, from: dayStart)
            let cellMonth = calendar.component(.month, from: dayStart)
            let dayNumber = calendar.component(.day, from: dayStart)

            var colors: [CalendarColor] = []
            var seenColors = Set<CalendarColor>()
            var count = 0

            for event in sortedEvents {
                if EventDateSpan.overlaps(event: event, day: dayStart, calendar: calendar) {
                    count += 1
                    if colors.count < maxIndicatorDots && seenColors.insert(event.calendarColor).inserted {
                        colors.append(event.calendarColor)
                    }
                }
            }

            cells.append(
                MonthGridDay(
                    date: dayStart,
                    dayNumber: dayNumber,
                    isInDisplayedMonth: cellYear == displayedYear && cellMonth == displayedMonth,
                    isToday: dayStart == todayDay,
                    isSelected: dayStart == selectedDay,
                    indicatorColors: colors,
                    eventCount: count
                )
            )
        }

        let weekdaySymbols = rotatedWeekdaySymbols(firstWeekday: firstWeekday, calendar: calendar)
        return MonthGrid(monthStart: monthStart, weekdaySymbols: weekdaySymbols, days: cells)
    }

    private static func rotatedWeekdaySymbols(
        firstWeekday: FirstWeekday,
        calendar: Calendar
    ) -> [String] {
        let symbols = calendar.shortStandaloneWeekdaySymbols
        guard symbols.count == 7 else {
            return ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        }
        let startIndex = max(0, min(6, firstWeekday.rawValue - 1))
        return Array(symbols[startIndex...] + symbols[..<startIndex])
    }
}
