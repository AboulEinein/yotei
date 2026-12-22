import SwiftUI
import YoteiCore

struct PopoverHeaderView: View {
    let store: YoteiStore

    @State private var isHoveringToday = false

    private var monthName: String {
        YoteiDateFormatting.monthName(for: store.displayedMonth, calendar: store.calendar)
    }

    private var yearString: String {
        YoteiDateFormatting.yearString(for: store.displayedMonth, calendar: store.calendar)
    }

    private var isViewingToday: Bool {
        store.calendar.isDate(store.selectedDate, inSameDayAs: store.now)
            && store.calendar.isDate(store.displayedMonth, equalTo: store.now, toGranularity: .month)
    }

    var body: some View {
        HStack(alignment: .center, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(monthName)
                    .font(.system(size: 17, weight: .semibold))
                    .tracking(-0.35)
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(yearString)
                    .font(.system(size: 17, weight: .regular))
                    .tracking(-0.35)
                    .monospacedDigit()
                    .foregroundStyle(YoteiPalette.textSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            if !isViewingToday {
                Button {
                    store.jumpToToday()
                } label: {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(YoteiPalette.today)
                            .frame(width: 5, height: 5)

                        Text("Today")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(isHoveringToday ? Color.primary : YoteiPalette.textSecondary)
                    }
                    .padding(.horizontal, 8)
                    .frame(height: 22)
                    .background(
                        Capsule()
                            .fill(isHoveringToday ? YoteiPalette.controlFillHover : YoteiPalette.controlFill)
                    )
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .onHover { isHoveringToday = $0 }
                .help("Jump to Today (T)")
                .padding(.trailing, 4)
            }

            YoteiIconButton(systemName: "chevron.left", label: "Previous Month") {
                store.navigateMonth(by: -1)
            }
            .help("Previous Month (⌘←)")

            YoteiIconButton(systemName: "chevron.right", label: "Next Month") {
                store.navigateMonth(by: 1)
            }
            .help("Next Month (⌘→)")
        }
        .padding(.leading, 14)
        .padding(.trailing, 9)
        .padding(.top, 12)
        .padding(.bottom, 6)
    }
}
