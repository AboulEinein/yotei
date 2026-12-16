import Foundation
import Testing
@testable import YoteiCore

@Suite("CalendarSetStore & YoteiStore")
@MainActor
struct CalendarSetStoreTests {
    private static func makeTempStorageURL() -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("yotei-tests-\(UUID().uuidString)", isDirectory: true)
        return dir.appendingPathComponent("state.json", isDirectory: false)
    }

    @Test("Starts with built-in All Calendars and protects it from deletion")
    func protectsBuiltInAllCalendars() {
        let store = CalendarSetStore(storageURL: nil)
        #expect(store.sets.count == 1)
        #expect(store.activeSet.isAllCalendars)
        #expect(store.activeSetID == CalendarSet.allCalendarsID)

        store.deleteSet(id: CalendarSet.allCalendarsID)
        #expect(store.sets.count == 1)
        #expect(store.sets.first?.isAllCalendars == true)
    }

    @Test("Persists sets, active selection, and preferences across JSON reload")
    func persistsStateRoundTrip() {
        let url = Self.makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        let store1 = CalendarSetStore(storageURL: url)
        let work = store1.createSet(
            name: "Work",
            calendarIDs: ["cal-w1", "cal-w2"],
            menuBarExcludedCalendarIDs: ["cal-w2"]
        )
        let personal = store1.createSet(name: "Personal", calendarIDs: ["cal-p1"])
        store1.selectSet(id: personal.id)
        store1.updatePreferences { prefs in
            prefs.firstWeekday = .monday
            prefs.menuBarLookaheadHours = 4
            prefs.privacyCountdownOnly = true
        }

        let store2 = CalendarSetStore(storageURL: url)
        #expect(store2.sets.count == 3)
        #expect(store2.activeSetID == personal.id)
        #expect(store2.preferences.menuBarSource == .followActiveSet)
        #expect(store2.set(withID: work.id)?.menuBarExcludedCalendarIDs == ["cal-w2"])
        #expect(store2.set(withID: personal.id)?.menuBarExcludedCalendarIDs.isEmpty == true)
        #expect(store2.preferences.firstWeekday == .monday)
        #expect(store2.preferences.menuBarLookaheadHours == 4)
        #expect(store2.preferences.privacyCountdownOnly == true)
    }

    @Test("Deleting active set falls back to All Calendars and deleting pinned menu bar set reverts to followActiveSet")
    func enforcesDeletionSafetyInvariants() {
        let store = CalendarSetStore(storageURL: nil)
        let work = store.createSet(name: "Work", calendarIDs: ["cal-work"])
        let personal = store.createSet(name: "Personal", calendarIDs: ["cal-personal"])

        // Activate and pin the Work set.
        store.selectSet(id: work.id)
        store.updatePreferences { $0.menuBarSource = .set(work.id) }

        store.deleteSet(id: work.id)

        #expect(store.activeSetID == store.allCalendarsSet.id)
        #expect(store.preferences.menuBarSource == .followActiveSet)
        #expect(store.sets.contains(where: { $0.id == personal.id }))
    }

    @Test("Supports CRUD, reordering, and keyboard shortcut index selection")
    func supportsCRUDReorderingAndShortcuts() {
        let store = CalendarSetStore(storageURL: nil)
        var work = store.createSet(name: "Work", calendarIDs: ["c1"])
        let personal = store.createSet(name: "Personal", calendarIDs: ["c2"])

        work.name = "Deep Work"
        work.calendarIDs = ["c1", "c3"]
        store.updateSet(work)
        #expect(store.set(withID: work.id)?.name == "Deep Work")
        #expect(store.set(withID: work.id)?.calendarIDs == ["c1", "c3"])

        // Initial order: [Deep Work, Personal, All Calendars]
        store.selectSet(shortcutNumber: 2)
        #expect(store.activeSetID == personal.id)

        store.selectSet(atIndex: 0)
        #expect(store.activeSetID == work.id)

        // Move Personal (index 1) to index 0.
        store.moveSet(fromOffsets: IndexSet(integer: 1), toOffset: 0)
        #expect(store.sets[0].id == personal.id)
        #expect(store.sets[1].id == work.id)

        // Out-of-bounds index safely ignored.
        store.selectSet(atIndex: 99)
        #expect(store.activeSetID == work.id)
    }

    @Test("YoteiStore integrates MockCalendarProvider, seeding, active-set ticker, and per-calendar menu bar exclusions")
    func integratesYoteiStoreEndToEnd() async throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let anchor = cal.date(from: DateComponents(timeZone: cal.timeZone, year: 2026, month: 12, day: 13, hour: 10, minute: 0))!

        let provider = MockCalendarProvider(referenceDate: anchor, calendar: cal)
        let setStore = CalendarSetStore(storageURL: nil)
        let monitor = ScreenSharingMonitor(detector: { false })
        let yotei = YoteiStore(
            calendarProvider: provider,
            setStore: setStore,
            screenSharingMonitor: monitor,
            calendar: cal,
            initialDate: anchor
        )

        await yotei.refresh()

        #expect(yotei.accounts.count == 3)
        #expect(yotei.calendars.count == 8)
        #expect(!yotei.events.isEmpty)
        #expect(yotei.monthGrid.days.count == 42)
        // Mock seeding creates Work + Personal, Work, Personal, All Calendars.
        #expect(setStore.sets.count == 4)

        let workSet = setStore.sets.first { $0.name == "Work" }!
        setStore.selectSet(id: workSet.id)
        #expect(yotei.isMenuBarDecoupled == false)
        let initialTicker = try #require(yotei.menuBarTicker.tickerEvent)
        #expect(initialTicker.event.title == "Design Review")

        // Excluding that event's calendar in Work hides "Design Review" from the menu bar
        // while keeping it in the popover and leaving other sets (e.g. Work + Personal) unaffected!
        let excludedCalID = initialTicker.event.calendarID
        yotei.setExcludedFromMenuBar(true, forCalendarID: excludedCalID, inSetID: workSet.id)
        #expect(yotei.isExcludedFromMenuBar(calendarID: excludedCalID, in: yotei.activeSet) == true)
        #expect(yotei.menuBarTicker.tickerEvent?.event.title != "Design Review")
        let popoverTitles = yotei.scheduleSections.flatMap { $0.timedItems.map(\.event.title) }
        #expect(popoverTitles.contains("Design Review"))

        let combinedSet = setStore.sets.first { $0.name == "Work + Personal" }!
        setStore.selectSet(id: combinedSet.id)
        #expect(yotei.isExcludedFromMenuBar(calendarID: excludedCalID, in: yotei.activeSet) == false)
        #expect(yotei.menuBarTicker.tickerEvent?.event.title == "Design Review")
    }
}
