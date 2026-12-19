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

    private var isLive: Bool { ticker.timeState == .inProgress }

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            HStack(alignment: .top, spacing: 9) {
                EventMarkerView(
                    color: markerColor,
                    symbolName: accountSymbolName,
                    isReminder: ticker.event.isReminderEvent
                )
                .padding(.top, 1)

                VStack(alignment: .leading, spacing: 1.5) {
                    HStack(spacing: 5) {
                        YoteiCapsLabel(
                            text: isLive ? "NOW" : "NEXT UP",
                            color: isLive ? YoteiPalette.live : .secondary
                        )

                        Text(ticker.countdownText)
                            .font(.system(size: 10.5, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .lineLimit(1)

                        if let meetingLink = ticker.event.meetingLink {
                            Image(systemName: "video.fill")
                                .font(.system(size: 9, weight: .regular))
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
                JoinCapsuleButton(isLive: isLive) {
                    onJoin(meetingLink)
                }
                .help("Join \(meetingLink.displayLabel)")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(isHovering ? 0.085 : 0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.5)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            onSelect()
        }
        .onHover { isHovering = $0 }
        .help("\(ticker.event.calendarTitle) · \(ticker.event.accountTitle)")
        .padding(.horizontal, 8)
        .padding(.bottom, 6)
    }
}
