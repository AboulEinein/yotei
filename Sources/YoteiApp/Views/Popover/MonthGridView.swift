import SwiftUI
import YoteiCore

struct MonthGridView: View {
    let grid: MonthGrid
    var colorStyle: CalendarColorStyle = .vibrant
    let onSelectDate: (Date) -> Void

    private static let rowHeight: CGFloat = 29.5
    private static let dayCircle: CGFloat = 24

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
                                ? AnyShapeStyle(YoteiPalette.today)
                                : AnyShapeStyle(.tertiary)
                        )
                        .frame(maxWidth: .infinity)
                        .frame(height: 16)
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
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 5)
    }
}

private struct MonthGridDayCell: View {
    let day: MonthGridDay
    let circleSize: CGFloat
    let colorStyle: CalendarColorStyle
    let onSelect: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovering = false

    private var dayNumberColor: Color {
        if day.isToday {
            return day.isSelected ? .white : YoteiPalette.today
        }
        return .primary
    }

    private var dayNumberWeight: Font.Weight {
        if day.isToday {
            return .bold
        }
        return day.isSelected ? .semibold : .regular
    }

    private var circleFill: Color {
        if day.isToday && day.isSelected {
            return YoteiPalette.today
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
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .opacity(isDimmed ? 0.3 : 1.0)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .accessibilityLabel(accessibilitySummary)
    }

    private var accessibilitySummary: String {
        if day.eventCount == 0 {
            return "Day \(day.dayNumber), no events"
        }
        let suffix = day.eventCount == 1 ? "event" : "events"
        return "Day \(day.dayNumber), \(day.eventCount) \(suffix)"
    }
}
