import SwiftUI
import YoteiCore

struct PopoverRootView: View {
    let store: YoteiStore
    let isMockMode: Bool
    let onOpenSettings: (SettingsTab) -> Void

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
        .frame(width: 320, height: 580)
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
