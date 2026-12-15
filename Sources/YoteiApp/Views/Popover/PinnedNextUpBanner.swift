import SwiftUI
import YoteiCore

struct PinnedNextUpBanner: View {
    let ticker: MenuBarTickerEvent
    let accountSymbolName: String?
    var colorStyle: CalendarColorStyle = .vibrant
    let onSelect: () -> Void
    let onJoin: (MeetingLink) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovering = false

    private var markerColor: Color {
        ticker.event.calendarColor.swiftUIColor(for: colorStyle, colorScheme: colorScheme)
    }

    private var badgeText: String {
        switch ticker.timeState {
        case .inProgress:
            return "NOW"
        default:
            return "NEXT UP"
        }
    }

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                leadingMarker

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Text(badgeText)
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(ticker.timeState == .inProgress ? Color(nsColor: .systemGreen) : .secondary)

                        Text("·")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.tertiary)

                        Text(ticker.countdownText)
                            .font(.system(size: 10.5, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .lineLimit(1)

                        if let meetingLink = ticker.event.meetingLink {
                            Image(systemName: "video.fill")
                                .font(.system(size: 10, weight: .regular))
                                .foregroundStyle(.tertiary)
                                .help(meetingLink.displayLabel)
                        }
                    }
                    .frame(height: 14)

                    Text(ticker.event.title)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                        .truncationMode(.tail)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if let meetingLink = ticker.event.meetingLink {
                Button {
                    onJoin(meetingLink)
                } label: {
                    Text("Join")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .frame(height: 20)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(ticker.timeState == .inProgress ? Color(nsColor: .systemGreen) : Color.accentColor)
                        )
                }
                .buttonStyle(.plain)
                .help("Join \(meetingLink.displayLabel)")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isHovering ? Color.primary.opacity(0.08) : Color.primary.opacity(0.045))
        )
        .contentShape(Rectangle())
        .onTapGesture {
            onSelect()
        }
        .onHover { isHovering = $0 }
        .help("\(ticker.event.calendarTitle) · \(ticker.event.accountTitle)")
        .padding(.horizontal, 8)
        .padding(.bottom, 5)
    }

    @ViewBuilder
    private var leadingMarker: some View {
        Group {
            if ticker.event.isReminderEvent {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .strokeBorder(markerColor, lineWidth: 1.6)
                    .frame(width: 10.5, height: 10.5)
            } else if let accountSymbolName {
                Image(systemName: accountSymbolName)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(markerColor)
            } else {
                Circle()
                    .fill(markerColor)
                    .frame(width: 8, height: 8)
            }
        }
        .frame(width: 12, height: 14, alignment: .center)
    }
}
