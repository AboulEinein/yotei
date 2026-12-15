import SwiftUI
import YoteiCore

struct PopoverHeaderView: View {
    let store: YoteiStore

    @State private var isHoveringPrev = false
    @State private var isHoveringNext = false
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
        HStack(alignment: .center, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(monthName)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(yearString)
                    .font(.system(size: 20, weight: .regular))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            if !isViewingToday {
                Button {
                    store.jumpToToday()
                } label: {
                    Text("Today")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(isHoveringToday ? .primary : .secondary)
                        .padding(.horizontal, 6)
                        .frame(height: 22)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(isHoveringToday ? Color.primary.opacity(0.08) : Color.clear)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { isHoveringToday = $0 }
                .help("Jump to Today (T)")
            }

            HStack(spacing: 1) {
                Button {
                    store.navigateMonth(by: -1)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(isHoveringPrev ? Color.primary.opacity(0.08) : Color.clear)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { isHoveringPrev = $0 }
                .help("Previous Month (⌘←)")

                Button {
                    store.navigateMonth(by: 1)
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(isHoveringNext ? Color.primary.opacity(0.08) : Color.clear)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { isHoveringNext = $0 }
                .help("Next Month (⌘→)")
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .padding(.bottom, 4)
    }
}
