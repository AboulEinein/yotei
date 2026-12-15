import SwiftUI
import YoteiCore

struct MonthGridView: View {
    let grid: MonthGrid
    var colorStyle: CalendarColorStyle = .vibrant
    let onSelectDate: (Date) -> Void

    private static let todayAccent = Color(nsColor: .systemRed)

    /// Column index (0...6) of today's weekday when today is visible in the displayed month.
    private var todayColumnIndex: Int? {
        guard let index = grid.days.firstIndex(where: { $0.isToday && $0.isInDisplayedMonth }) else {
            return nil
        }
        return index % 7
    }

    var body: some View {
        VStack(spacing: 2) {
            HStack(spacing: 0) {
                ForEach(Array(grid.weekdaySymbols.enumerated()), id: \.offset) { index, symbol in
                    Text(symbol.uppercased())
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(index == todayColumnIndex ? Self.todayAccent : .secondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 16)
                }
            }

            VStack(spacing: 0) {
                ForEach(Array(grid.weeks.enumerated()), id: \.offset) { _, week in
                    let isSelectedWeek = week.contains(where: \.isSelected)
                    ZStack(alignment: .top) {
                        if isSelectedWeek {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color.primary.opacity(0.06))
                                .frame(height: 22)
                        }

                        HStack(spacing: 0) {
                            ForEach(week) { day in
                                MonthGridDayCell(
                                    day: day,
                                    todayAccent: Self.todayAccent,
                                    colorStyle: colorStyle,
                                    onSelect: { onSelectDate(day.date) }
                                )
                            }
                        }
                    }
                    .frame(height: 28)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
    }
}

private struct MonthGridDayCell: View {
    let day: MonthGridDay
    let todayAccent: Color
    let colorStyle: CalendarColorStyle
    let onSelect: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovering = false

    private var dayNumberColor: Color {
        if day.isToday {
            return day.isSelected ? .white : todayAccent
        }
        if day.isSelected {
            return .primary
        }
        return .primary
    }

    private var dayNumberWeight: Font.Weight {
        if day.isToday || day.isSelected {
            return .semibold
        }
        return .medium
    }

    private var circleFill: Color {
        if day.isToday && day.isSelected {
            return todayAccent
        }
        if day.isSelected {
            return Color.primary.opacity(0.16)
        }
        if isHovering {
            return Color.primary.opacity(0.07)
        }
        return .clear
    }

    var body: some View {
        Button(action: onSelect) {
            VStack(spacing: 1) {
                Text("\(day.dayNumber)")
                    .font(.system(size: 12, weight: dayNumberWeight))
                    .monospacedDigit()
                    .foregroundStyle(dayNumberColor)
                    .frame(width: 22, height: 22)
                    .background(
                        Circle()
                            .fill(circleFill)
                    )

                HStack(spacing: 2) {
                    ForEach(day.indicatorColors, id: \.self) { color in
                        Circle()
                            .fill(color.swiftUIColor(for: colorStyle, colorScheme: colorScheme))
                            .frame(width: 3.5, height: 3.5)
                    }
                }
                .frame(height: 4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .opacity(day.isInDisplayedMonth || day.isToday || day.isSelected ? 1.0 : 0.35)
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
