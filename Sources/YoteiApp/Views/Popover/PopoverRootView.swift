import AppKit
import SwiftUI
import YoteiCore

enum PopoverLayout {
    static let width: CGFloat = 320
    static let preferredHeight: CGFloat = 740
    static let minHeight: CGFloat = 520
    static let screenVerticalMargin: CGFloat = 64

    @MainActor
    static func height(forScreen screen: NSScreen?) -> CGFloat {
        guard let visibleHeight = screen?.visibleFrame.height else {
            return preferredHeight
        }
        return min(preferredHeight, max(minHeight, floor(visibleHeight - screenVerticalMargin)))
    }
}

struct PopoverRootView: View {
    let store: YoteiStore
    var updateController: UpdateController? = nil
    let isMockMode: Bool
    let onOpenSettings: (SettingsTab) -> Void

    private var popoverBackdropOpacity: Double {
        1.0 - store.setStore.preferences.clampedPopoverTransparency
    }

    var body: some View {
        Group {
            if let selectedEvent = store.selectedEvent {
                EventDetailView(
                    event: selectedEvent,
                    calendar: store.calendar,
                    colorStyle: store.setStore.preferences.calendarColorStyle,
                    onBack: {
                        store.selectedEvent = nil
                    },
                    onJoin: { link in
                        YoteiActions.openMeetingLink(link)
                    },
                    onOpenInCalendar: {
                        YoteiActions.openInDefaultCalendar(
                            event: selectedEvent,
                            preferences: store.setStore.preferences,
                            calendar: store.calendar
                        )
                    },
                    openInCalendarLabel: "Open in \(YoteiActions.defaultCalendarAppDisplayName(for: store.setStore.preferences))"
                )
            } else {
                mainCalendarView
            }
        }
        .frame(width: PopoverLayout.width)
        .frame(minHeight: PopoverLayout.minHeight, maxHeight: .infinity)
        .background(
            YoteiPalette.surface
                .opacity(popoverBackdropOpacity)
                .ignoresSafeArea()
        )
    }

    private var mainCalendarView: some View {
        VStack(spacing: 0) {
            PopoverHeaderView(store: store)

            if let pinnedTicker = store.pinnedNextUpEvent {
                PinnedNextUpBanner(
                    ticker: pinnedTicker,
                    accountSymbolName: store.eventSymbolName(for: pinnedTicker.event),
                    colorStyle: store.setStore.preferences.calendarColorStyle,
                    onSelect: {
                        store.selectedEvent = pinnedTicker.event
                    },
                    onJoin: { link in
                        YoteiActions.openMeetingLink(link)
                    }
                )
            }

            MonthGridView(
                grid: store.monthGrid,
                colorStyle: store.setStore.preferences.calendarColorStyle,
                onSelectDate: { date in
                    store.selectDate(date)
                }
            )

            YoteiHairline()

            ScheduleListView(
                store: store,
                isMockMode: isMockMode,
                onSelectEvent: { event in
                    store.selectedEvent = event
                },
                onJoinMeeting: { link in
                    YoteiActions.openMeetingLink(link)
                }
            )

            if let updateController,
               updateController.shouldShowUpdateBanner,
               let available = updateController.availableUpdate {
                PopoverUpdateBannerView(
                    update: available,
                    onInstall: {
                        updateController.installOrCheckForUpdates()
                    },
                    onDismiss: {
                        updateController.dismissUpdateBanner()
                    }
                )
            }

            YoteiHairline()

            PopoverFooterView(
                store: store,
                onOpenSettings: onOpenSettings
            )
        }
    }
}

private struct PopoverUpdateBannerView: View {
    let update: AvailableUpdate
    let onInstall: () -> Void
    let onDismiss: () -> Void

    @State private var isHoveringInstall = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.down.circle.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.accentColor)

            Text(
                update.isDownloadedReadyToInstall
                    ? "Yotei \(update.version) is ready to install"
                    : "Yotei \(update.version) is available"
            )
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(.primary)
            .lineLimit(1)
            .truncationMode(.tail)

            Spacer(minLength: 4)

            Button(action: onInstall) {
                Text(update.isDownloadedReadyToInstall ? "Install" : "Update")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 11)
                    .frame(height: 22)
                    .background(
                        Capsule().fill(Color.accentColor.opacity(isHoveringInstall ? 0.86 : 1.0))
                    )
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .onHover { isHoveringInstall = $0 }

            YoteiIconButton(systemName: "xmark", pointSize: 9, side: 20, action: onDismiss)
                .help("Dismiss until next check")
        }
        .padding(.leading, 10)
        .padding(.trailing, 6)
        .frame(height: 36)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.accentColor.opacity(0.13))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.accentColor.opacity(0.22), lineWidth: 0.5)
        )
        .padding(.horizontal, 8)
        .padding(.top, 6)
        .padding(.bottom, 8)
    }
}
