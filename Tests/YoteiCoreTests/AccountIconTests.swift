import Foundation
import Testing
@testable import YoteiCore

@Suite("Account Icons")
@MainActor
struct AccountIconTests {
    private static func makeTempStorageURL() -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("yotei-icon-tests-\(UUID().uuidString)", isDirectory: true)
        return dir.appendingPathComponent("state.json", isDirectory: false)
    }

    @Test("AccountIconCatalog.defaultSymbol picks smart defaults by account type and title")
    func smartDefaultSymbols() {
        #expect(AccountIconCatalog.choices.count == 16)
        #expect(AccountIconCatalog.label(for: "person.2.fill") == "Shared")
        #expect(AccountIconCatalog.label(for: "leaf.fill") == "Wellness")

        // AccountType takes precedence
        #expect(AccountIconCatalog.defaultSymbol(accountTitle: "iCloud", accountType: .birthdays) == "gift.fill")
        #expect(AccountIconCatalog.defaultSymbol(accountTitle: "Holidays", accountType: .subscribed) == "globe")
        #expect(AccountIconCatalog.defaultSymbol(accountTitle: "Outlook Personal", accountType: .exchange) == "briefcase.fill")

        // Title keyword matching
        #expect(AccountIconCatalog.defaultSymbol(accountTitle: "Google (Work)", accountType: .calDAV) == "briefcase.fill")
        #expect(AccountIconCatalog.defaultSymbol(accountTitle: "Acme Corp", accountType: .calDAV) == "briefcase.fill")
        #expect(AccountIconCatalog.defaultSymbol(accountTitle: "Northwind Company", accountType: .calDAV) == "briefcase.fill")
        #expect(AccountIconCatalog.defaultSymbol(accountTitle: "iCloud", accountType: .calDAV) == "house.fill")
        #expect(AccountIconCatalog.defaultSymbol(accountTitle: "Home", accountType: .local) == "house.fill")
        #expect(AccountIconCatalog.defaultSymbol(accountTitle: "Gmail", accountType: .calDAV) == "person.fill")
        #expect(AccountIconCatalog.defaultSymbol(accountTitle: "Google", accountType: .calDAV) == "person.fill")
        #expect(AccountIconCatalog.defaultSymbol(accountTitle: "Personal", accountType: nil) == "person.fill")
        #expect(AccountIconCatalog.defaultSymbol(accountTitle: "Family", accountType: .calDAV) == "heart.fill")
        #expect(AccountIconCatalog.defaultSymbol(accountTitle: "Stanford Uni", accountType: .calDAV) == "graduationcap.fill")

        // Fallback
        #expect(AccountIconCatalog.defaultSymbol(accountTitle: "Other Account", accountType: .other) == "calendar")
    }

    @Test("AccountIconCatalog.resolvedSymbol respects explicit override, empty None override, and auto fallback")
    func resolvedSymbolOverrides() {
        let overrides = [
            "acc-custom": "airplane",
            "acc-hidden": ""
        ]

        // Explicit custom symbol
        #expect(
            AccountIconCatalog.resolvedSymbol(
                accountID: "acc-custom",
                accountTitle: "iCloud",
                accountType: .calDAV,
                overrides: overrides
            ) == "airplane"
        )

        // Explicit empty string -> nil ("None")
        #expect(
            AccountIconCatalog.resolvedSymbol(
                accountID: "acc-hidden",
                accountTitle: "iCloud",
                accountType: .calDAV,
                overrides: overrides
            ) == nil
        )

        // No override -> defaultSymbol
        #expect(
            AccountIconCatalog.resolvedSymbol(
                accountID: "acc-auto",
                accountTitle: "iCloud",
                accountType: .calDAV,
                overrides: overrides
            ) == "house.fill"
        )
    }

    @Test("YoteiStore.shouldShowAccountIcons is true only when active set spans 2+ accounts")
    func shouldShowAccountIconsVisibility() async {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let anchor = cal.date(from: DateComponents(timeZone: cal.timeZone, year: 2026, month: 12, day: 13, hour: 10, minute: 0))!

        let provider = MockCalendarProvider(referenceDate: anchor, calendar: cal)
        let setStore = CalendarSetStore(storageURL: nil)
        let store = YoteiStore(
            calendarProvider: provider,
            setStore: setStore,
            screenSharingMonitor: ScreenSharingMonitor(detector: { false }),
            calendar: cal,
            initialDate: anchor
        )

        await store.refresh()

        let workPersonal = setStore.sets.first { $0.name == "Work + Personal" }!
        let personalOnly = setStore.sets.first { $0.name == "Personal" }!
        let allCalendars = setStore.allCalendarsSet

        // Multi-account: Work + Personal (iCloud + Google Work + Exchange)
        setStore.selectSet(id: workPersonal.id)
        #expect(store.shouldShowAccountIcons == true)

        // Multi-account: All Calendars
        setStore.selectSet(id: allCalendars.id)
        #expect(store.shouldShowAccountIcons == true)

        // Single-account: Personal (only iCloud calendars)
        setStore.selectSet(id: personalOnly.id)
        #expect(store.shouldShowAccountIcons == false)

        // Event resolution + override mutation
        let dinnerEvent = store.events.first { $0.id == "mock-evt-dinner" }!
        let designEvent = store.events.first { $0.id == "mock-evt-design" }!
        #expect(store.accountSymbolName(for: dinnerEvent) == "house.fill")
        #expect(store.accountSymbolName(for: designEvent) == "briefcase.fill")

        // Override iCloud to star.fill
        store.setAccountIcon("star.fill", forAccountID: "mock-acc-icloud")
        #expect(store.accountSymbolName(for: dinnerEvent) == "star.fill")

        // Override iCloud to explicit None ("")
        store.setAccountIcon("", forAccountID: "mock-acc-icloud")
        #expect(store.accountSymbolName(for: dinnerEvent) == nil)

        // Revert iCloud back to Auto (nil)
        store.setAccountIcon(nil, forAccountID: "mock-acc-icloud")
        #expect(store.accountSymbolName(for: dinnerEvent) == "house.fill")
    }

    @Test("Legacy state.json without accountIcons decodes cleanly and preserves Calendar Sets")
    func backwardCompatibleStateDecoding() throws {
        let url = Self.makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)

        let customSetID = UUID()
        let legacyJSON = """
        {
          "activeSetID": "\(customSetID.uuidString)",
          "preferences": {
            "firstWeekday": 2,
            "hideEventWhenScreenSharing": true,
            "launchAtLogin": false,
            "maxMenuBarTitleLength": 24,
            "menuBarDisplayMode": "dateAndNextEvent",
            "menuBarLookaheadHours": 8,
            "menuBarSource": {
              "followActiveSet": {}
            },
            "privacyCountdownOnly": false,
            "skipAllDayInMenuBar": true,
            "skipDeclinedInMenuBar": true
          },
          "sets": [
            {
              "calendarIDs": ["cal-1", "cal-2"],
              "id": "\(customSetID.uuidString)",
              "isAllCalendars": false,
              "name": "Legacy Focus"
            },
            {
              "calendarIDs": [],
              "id": "\(CalendarSet.allCalendarsID.uuidString)",
              "isAllCalendars": true,
              "name": "All Calendars"
            }
          ]
        }
        """

        try legacyJSON.data(using: .utf8)!.write(to: url, options: .atomic)

        let store = CalendarSetStore(storageURL: url)
        #expect(store.sets.count == 2)
        #expect(store.activeSetID == customSetID)
        #expect(store.activeSet.name == "Legacy Focus")
        #expect(store.activeSet.calendarIDs == ["cal-1", "cal-2"])
        #expect(store.preferences.firstWeekday == .monday)
        #expect(store.preferences.accountIcons.isEmpty)
        #expect(store.preferences.calendarIcons.isEmpty)
        #expect(store.preferences.calendarNameDisplay == .onHover)
        #expect(store.preferences.defaultCalendarApp == "com.apple.iCal")

        // Verify saving & reloading accountIcons, calendarIcons, calendarNameDisplay, and defaultCalendarApp
        store.updatePreferences { prefs in
            prefs.accountIcons["acc-1"] = "laptopcomputer"
            prefs.accountIcons["acc-2"] = ""
            prefs.calendarIcons["cal-1"] = "heart.fill"
            prefs.calendarIcons["cal-2"] = ""
            prefs.calendarNameDisplay = .always
            prefs.defaultCalendarApp = "com.flexibits.fantastical2.mac"
        }

        let reloaded = CalendarSetStore(storageURL: url)
        #expect(reloaded.preferences.accountIcons["acc-1"] == "laptopcomputer")
        #expect(reloaded.preferences.accountIcons["acc-2"] == "")
        #expect(reloaded.preferences.calendarIcons["cal-1"] == "heart.fill")
        #expect(reloaded.preferences.calendarIcons["cal-2"] == "")
        #expect(reloaded.preferences.calendarNameDisplay == .always)
        #expect(reloaded.preferences.defaultCalendarApp == "com.flexibits.fantastical2.mac")
    }

    @Test("Per-calendar icon overrides win over account icons and work in single-account sets")
    func perCalendarIconOverrides() async {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let anchor = cal.date(from: DateComponents(timeZone: cal.timeZone, year: 2026, month: 12, day: 13, hour: 10, minute: 0))!

        let provider = MockCalendarProvider(referenceDate: anchor, calendar: cal)
        let setStore = CalendarSetStore(storageURL: nil)
        let store = YoteiStore(
            calendarProvider: provider,
            setStore: setStore,
            screenSharingMonitor: ScreenSharingMonitor(detector: { false }),
            calendar: cal,
            initialDate: anchor
        )

        await store.refresh()

        let workPersonal = setStore.sets.first { $0.name == "Work + Personal" }!
        let personalOnly = setStore.sets.first { $0.name == "Personal" }!

        let dinnerEvent = store.events.first { $0.id == "mock-evt-dinner" }!     // Personal (iCloud)
        let dentistEvent = store.events.first { $0.id == "mock-evt-dentist" }!   // Family (iCloud)
        let designEvent = store.events.first { $0.id == "mock-evt-design" }!     // Product Team (Google Work)

        // Multi-account set: nil override inherits account icon
        setStore.selectSet(id: workPersonal.id)
        #expect(store.shouldShowAccountIcons == true)
        #expect(store.calendarIconOverride(forCalendarID: MockCalendarIDs.family) == nil)
        #expect(store.eventSymbolName(for: dinnerEvent) == "house.fill")
        #expect(store.eventSymbolName(for: dentistEvent) == "house.fill")
        #expect(store.eventSymbolName(for: designEvent) == "briefcase.fill")

        // Custom per-calendar icon overrides account icon in multi-account set
        store.setCalendarIcon("heart.fill", forCalendarID: MockCalendarIDs.family)
        #expect(store.calendarIconOverride(forCalendarID: MockCalendarIDs.family) == "heart.fill")
        #expect(store.eventSymbolName(for: dentistEvent) == "heart.fill")
        #expect(store.eventSymbolName(for: dinnerEvent) == "house.fill")

        // Explicit "" override forces dot-only (nil) even in multi-account set
        store.setCalendarIcon("", forCalendarID: MockCalendarIDs.productTeam)
        #expect(store.calendarIconOverride(forCalendarID: MockCalendarIDs.productTeam) == "")
        #expect(store.eventSymbolName(for: designEvent) == nil)

        // Single-account set: custom per-calendar icon STILL renders, while nil override returns nil
        setStore.selectSet(id: personalOnly.id)
        #expect(store.shouldShowAccountIcons == false)
        #expect(store.eventSymbolName(for: dentistEvent) == "heart.fill")
        #expect(store.eventSymbolName(for: dinnerEvent) == nil)

        // Clearing calendar override (nil) reverts to inheriting account icon
        store.setCalendarIcon(nil, forCalendarID: MockCalendarIDs.family)
        #expect(store.calendarIconOverride(forCalendarID: MockCalendarIDs.family) == nil)
        #expect(store.eventSymbolName(for: dentistEvent) == nil)

        setStore.selectSet(id: workPersonal.id)
        #expect(store.eventSymbolName(for: dentistEvent) == "house.fill")
    }

    @Test("shouldShowCalendarNames respects display mode and auto-hides on single-calendar sets")
    func shouldShowCalendarNamesVisibility() async {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let anchor = cal.date(from: DateComponents(timeZone: cal.timeZone, year: 2026, month: 12, day: 13, hour: 10, minute: 0))!

        let provider = MockCalendarProvider(referenceDate: anchor, calendar: cal)
        let setStore = CalendarSetStore(storageURL: nil)
        let store = YoteiStore(
            calendarProvider: provider,
            setStore: setStore,
            screenSharingMonitor: ScreenSharingMonitor(detector: { false }),
            calendar: cal,
            initialDate: anchor
        )

        await store.refresh()

        let personalMultiCal = setStore.sets.first { $0.name == "Personal" }! // Personal + Family + Birthdays (3 calendars, 1 account)
        let singleCalSet = setStore.createSet(name: "Just Work", calendarIDs: [MockCalendarIDs.work])

        // Default mode is .onHover -> visible on multi-calendar set
        setStore.selectSet(id: personalMultiCal.id)
        #expect(store.setStore.preferences.calendarNameDisplay == .onHover)
        #expect(store.shouldShowCalendarNames == true)

        // .always -> visible on multi-calendar set
        setStore.updatePreferences { $0.calendarNameDisplay = .always }
        #expect(store.shouldShowCalendarNames == true)

        // .never -> hidden even on multi-calendar set
        setStore.updatePreferences { $0.calendarNameDisplay = .never }
        #expect(store.shouldShowCalendarNames == false)

        // Single-calendar set -> auto-hidden even when mode is .always or .onHover
        setStore.selectSet(id: singleCalSet.id)
        setStore.updatePreferences { $0.calendarNameDisplay = .always }
        #expect(store.shouldShowCalendarNames == false)

        setStore.updatePreferences { $0.calendarNameDisplay = .onHover }
        #expect(store.shouldShowCalendarNames == false)
    }

    @Test("Detects birthday events from explicit flag, Birthdays calendar, or event title")
    func birthdayEventDetection() {
        let now = Date()
        let explicitFlag = CalendarEvent(
            id: "b1",
            eventIdentifier: "b1",
            calendarID: "cal-1",
            calendarTitle: "Personal",
            accountTitle: "iCloud",
            calendarColor: .pink,
            title: "Alex",
            startDate: now,
            endDate: now.addingTimeInterval(3600),
            isAllDay: true,
            isBirthday: true
        )
        let birthdayCalendar = CalendarEvent(
            id: "b2",
            eventIdentifier: "b2",
            calendarID: "cal-b",
            calendarTitle: "Birthdays",
            accountTitle: "iCloud",
            calendarColor: .pink,
            title: "Sam Chen",
            startDate: now,
            endDate: now.addingTimeInterval(3600),
            isAllDay: true
        )
        let titleMatch = CalendarEvent(
            id: "b3",
            eventIdentifier: "b3",
            calendarID: "cal-2",
            calendarTitle: "Family",
            accountTitle: "iCloud",
            calendarColor: .green,
            title: "Liam's Birthday",
            startDate: now,
            endDate: now.addingTimeInterval(3600),
            isAllDay: true
        )
        let normalEvent = CalendarEvent(
            id: "e1",
            eventIdentifier: "e1",
            calendarID: "cal-3",
            calendarTitle: "Work",
            accountTitle: "Google",
            calendarColor: .blue,
            title: "Q4 Offsite Planning",
            startDate: now,
            endDate: now.addingTimeInterval(3600),
            isAllDay: true
        )

        #expect(explicitFlag.isBirthdayEvent == true)
        #expect(birthdayCalendar.isBirthdayEvent == true)
        #expect(titleMatch.isBirthdayEvent == true)
        #expect(normalEvent.isBirthdayEvent == false)
    }
}
