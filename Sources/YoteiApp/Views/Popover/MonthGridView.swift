import SwiftUI
import YoteiCore

struct MonthGridView: View {
    let grid: MonthGrid
    let calendar: Calendar
    var colorStyle: CalendarColorStyle = .vibrant
    let onSelectDate: (Date) -> Void

    /// Leaves 4.5pt between a day's dots and the selected-week capsule on the row below.
    private static let rowHeight: CGFloat = 32
    private static let dayCircle: CGFloat = 22

    /// Column index (0...6) of today's weekday when today is visible in the displayed month.
    private var todayColumnIndex: Int? {
        guard let index = grid.days.firstIndex(where: { $0.isToday && $0.isInDisplayedMonth }) else {
            return nil
        }
        return index % 7
    }

    var body: some View {
        VStack(spacing: 3) {
            HStack(spacing: 0) {
                ForEach(Array(grid.weekdaySymbols.enumerated()), id: \.offset) { index, symbol in
                    Text(symbol.uppercased())
                        .font(.system(size: 9.5, weight: .semibold))
                        .tracking(0.6)
                        .foregroundStyle(
                            index == todayColumnIndex
                                ? YoteiPalette.today
                                : YoteiPalette.textSecondary
                        )
                        .frame(maxWidth: .infinity)
                        .frame(height: 16)
                        .accessibilityHidden(true)
                }
            }

            VStack(spacing: 0) {
                ForEach(Array(grid.weeks.enumerated()), id: \.offset) { _, week in
                    let isSelectedWeek = week.contains(where: \.isSelected)
                    ZStack(alignment: .top) {
                        if isSelectedWeek {
                            Capsule()
                                .fill(Color.primary.opacity(0.055))
                                .frame(height: Self.dayCircle)
                        }

                        HStack(spacing: 0) {
                            ForEach(week) { day in
                                MonthGridDayCell(
                                    day: day,
                                    calendar: calendar,
                                    circleSize: Self.dayCircle,
                                    colorStyle: colorStyle,
                                    onSelect: { onSelectDate(day.date) }
                                )
                            }
                        }
                    }
                    .frame(height: Self.rowHeight)
                }
            }
            // A new month replaces the cells outright, so hover state and color fades do not carry over.
            .id(grid.monthStart)
            .transition(.identity)
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 5)
    }
}

private struct MonthGridDayCell: View {
    let day: MonthGridDay
    let calendar: Calendar
    let circleSize: CGFloat
    let colorStyle: CalendarColorStyle
    let onSelect: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovering = false

    private var dayNumberColor: Color {
        if day.isToday {
            return day.isSelected ? .white : YoteiPalette.today
        }
        return isDimmed ? YoteiPalette.textSecondary : .primary
    }

    private var dayNumberWeight: Font.Weight {
        if day.isToday {
            return .bold
        }
        return day.isSelected ? .semibold : .regular
    }

    private var circleFill: Color {
        if day.isToday && day.isSelected {
            return YoteiPalette.todayFill
        }
        if day.isSelected {
            return Color.primary.opacity(0.15)
        }
        if isHovering {
            return Color.primary.opacity(0.08)
        }
        return .clear
    }

    private var isDimmed: Bool {
        !(day.isInDisplayedMonth || day.isToday || day.isSelected)
    }

    var body: some View {
        Button(action: onSelect) {
            VStack(spacing: 2) {
                Text("\(day.dayNumber)")
                    .font(.system(size: 12.5, weight: dayNumberWeight))
                    .monospacedDigit()
                    .foregroundStyle(dayNumberColor)
                    .frame(width: circleSize, height: circleSize)
                    .background(
                        Circle()
                            .fill(circleFill)
                    )

                HStack(spacing: 2.5) {
                    ForEach(day.indicatorColors, id: \.self) { color in
                        Circle()
                            .fill(color.swiftUIColor(for: colorStyle, colorScheme: colorScheme))
                            .frame(width: 3.5, height: 3.5)
                    }
                }
                .frame(height: 3.5)
                .opacity(isDimmed ? 0.45 : 1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .accessibilityLabel(accessibilitySummary)
    }

    private var accessibilitySummary: String {
        var parts = [YoteiDateFormatting.accessibilityDay(for: day.date, calendar: calendar)]
        if day.isToday {
            parts.append("Today")
        }
        if day.isSelected {
            parts.append("Selected")
        }
        switch day.eventCount {
        case 0: parts.append("no events")
        case 1: parts.append("1 event")
        default: parts.append("\(day.eventCount) events")
        }
        return parts.joined(separator: ", ")
    }
}
