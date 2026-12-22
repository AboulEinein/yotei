import Foundation
import YoteiCore

@MainActor
enum YoteiDateFormatting {
    private static let monthNameFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "LLLL"
        return formatter
    }()

    private static let yearFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy"
        return formatter
    }()

    private static let shortDayDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE, MMM d"
        return formatter
    }()

    private static let weekdayOnlyFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE"
        return formatter
    }()

    private static let monthDayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return formatter
    }()

    private static let detailDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE, MMM d, yyyy"
        return formatter
    }()

    private static let accessibilityDayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("EEEEMMMMd")
        return formatter
    }()

    static func monthName(for date: Date, calendar: Calendar = .current) -> String {
        monthNameFormatter.calendar = calendar
        monthNameFormatter.timeZone = calendar.timeZone
        return monthNameFormatter.string(from: date)
    }

    static func yearString(for date: Date, calendar: Calendar = .current) -> String {
        yearFormatter.calendar = calendar
        yearFormatter.timeZone = calendar.timeZone
        return yearFormatter.string(from: date)
    }

    /// Returns a structured Fantastical-style day section header:
    /// - Today: `("TODAY", "Sun, Dec 13", isToday: true)`
    /// - Tomorrow: `("TOMORROW", "Mon, Dec 14", isToday: false)`
    /// - Yesterday: `("YESTERDAY", "Sat, Dec 12", isToday: false)`
    /// - Other days: `("TUESDAY", "Dec 15", isToday: false)`
    static func sectionHeaderParts(
        for date: Date,
        today: Date,
        calendar: Calendar = .current
    ) -> (lead: String, dateText: String, isToday: Bool) {
        shortDayDateFormatter.calendar = calendar
        shortDayDateFormatter.timeZone = calendar.timeZone
        weekdayOnlyFormatter.calendar = calendar
        weekdayOnlyFormatter.timeZone = calendar.timeZone
        monthDayFormatter.calendar = calendar
        monthDayFormatter.timeZone = calendar.timeZone

        let dayStart = calendar.startOfDay(for: date)
        let todayStart = calendar.startOfDay(for: today)

        if dayStart == todayStart {
            return ("TODAY", shortDayDateFormatter.string(from: dayStart), true)
        }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: todayStart), dayStart == tomorrow {
            return ("TOMORROW", shortDayDateFormatter.string(from: dayStart), false)
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: todayStart), dayStart == yesterday {
            return ("YESTERDAY", shortDayDateFormatter.string(from: dayStart), false)
        }
        return (
            weekdayOnlyFormatter.string(from: dayStart).uppercased(),
            monthDayFormatter.string(from: dayStart),
            false
        )
    }

    static func compactTime(_ date: Date, calendar: Calendar = .current) -> String {
        EventFormatting.compactTime(
            date,
            calendar: calendar,
            locale: calendar.locale ?? .autoupdatingCurrent
        )
    }

    static func timeRange(for event: CalendarEvent, calendar: Calendar = .current) -> String {
        EventFormatting.timeRange(
            startDate: event.startDate,
            endDate: event.endDate,
            calendar: calendar,
            locale: calendar.locale ?? .autoupdatingCurrent
        )
    }

    static func timeRange(for event: CalendarEvent, onDay day: Date, calendar: Calendar = .current) -> String {
        EventFormatting.timeRange(
            for: event,
            onDay: day,
            calendar: calendar,
            locale: calendar.locale ?? .autoupdatingCurrent
        )
    }

    static func detailDateLine(for event: CalendarEvent, calendar: Calendar = .current) -> String {
        detailDateFormatter.calendar = calendar
        detailDateFormatter.timeZone = calendar.timeZone

        if event.isAllDay {
            let spanDays = EventDateSpan.allDaySpanDays(for: event, calendar: calendar)
            if spanDays >= 2 {
                let range = ScheduleEngine.formatMultiDayRange(for: event, calendar: calendar)
                return "\(range) · All-day (\(spanDays) days)"
            }
            return "\(detailDateFormatter.string(from: event.startDate)) · All-day"
        }

        if spansMultipleDays(event, calendar: calendar) {
            shortDayDateFormatter.calendar = calendar
            shortDayDateFormatter.timeZone = calendar.timeZone
            let start = "\(shortDayDateFormatter.string(from: event.startDate)), \(compactTime(event.startDate, calendar: calendar))"
            let end = "\(shortDayDateFormatter.string(from: event.endDate)), \(compactTime(event.endDate, calendar: calendar))"
            return "\(start) –\n\(end) (\(humanDuration(from: event.startDate, to: event.endDate)))"
        }

        let dateText = detailDateFormatter.string(from: event.startDate)
        let startText = compactTime(event.startDate, calendar: calendar)
        if abs(event.endDate.timeIntervalSince(event.startDate)) < 60 {
            return "\(dateText)\n\(startText)"
        }
        let endText = compactTime(event.endDate, calendar: calendar)
        let duration = humanDuration(from: event.startDate, to: event.endDate)
        return "\(dateText)\n\(startText) – \(endText) (\(duration))"
    }

    /// Whether a timed event ends on a later day. Ending exactly at the next midnight does not count.
    private static func spansMultipleDays(_ event: CalendarEvent, calendar: Calendar) -> Bool {
        guard event.endDate > event.startDate else { return false }
        return !calendar.isDate(event.startDate, inSameDayAs: event.endDate.addingTimeInterval(-1))
    }

    /// Spoken date for a month grid cell (e.g. `"Tuesday, December 22"`).
    static func accessibilityDay(for date: Date, calendar: Calendar) -> String {
        accessibilityDayFormatter.calendar = calendar
        accessibilityDayFormatter.timeZone = calendar.timeZone
        return accessibilityDayFormatter.string(from: date)
    }

    static func humanDuration(from startDate: Date, to endDate: Date) -> String {
        let totalMinutes = max(1, Int(round(endDate.timeIntervalSince(startDate) / 60.0)))
        if totalMinutes < 60 {
            return "\(totalMinutes) min"
        }
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        let hourUnit = hours == 1 ? "hr" : "hrs"
        if minutes == 0 {
            return "\(hours) \(hourUnit)"
        }
        return "\(hours) \(hourUnit) \(minutes) min"
    }

    static func imminentCountdown(for event: CalendarEvent, now: Date) -> String {
        let remaining = max(60, event.startDate.timeIntervalSince(now))
        return "in \(ScheduleEngine.formatDurationMinutes(remaining))"
    }

    static func eventLocation(for event: CalendarEvent) -> String? {
        EventFormatting.filteredLocation(
            location: event.location,
            hasMeetingLink: event.meetingLink != nil
        )
    }
}
