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
            Color(nsColor: .windowBackgroundColor)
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

            Divider()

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

            Divider()

            PopoverFooterView(
                store: store,
                onOpenSettings: onOpenSettings
            )
        }
    }
}
