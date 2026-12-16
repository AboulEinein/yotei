import Foundation
import Observation

/// Manages user-defined Calendar Sets, active selection, and `YoteiPreferences` with JSON persistence.
@MainActor
@Observable
public final class CalendarSetStore {
    private struct PersistedState: Codable, Sendable {
        var sets: [CalendarSet]
        var activeSetID: UUID
        var preferences: YoteiPreferences

        init(sets: [CalendarSet], activeSetID: UUID, preferences: YoteiPreferences) {
            self.sets = sets
            self.activeSetID = activeSetID
            self.preferences = preferences
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            self.sets = try container.decode([CalendarSet].self, forKey: .sets)
            self.activeSetID = (try? container.decodeIfPresent(UUID.self, forKey: .activeSetID))
                ?? CalendarSet.allCalendarsID
            self.preferences = (try? container.decodeIfPresent(YoteiPreferences.self, forKey: .preferences))
                ?? YoteiPreferences()
        }
    }

    public private(set) var sets: [CalendarSet]
    public private(set) var activeSetID: UUID
    public var preferences: YoteiPreferences {
        didSet {
            guard !isRestoring else { return }
            enforceInvariants()
            save()
        }
    }

    public let storageURL: URL?
    private var isRestoring = false

    public static var defaultStorageURL: URL {
        let appSupport = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        return appSupport
            .appendingPathComponent("Yotei", isDirectory: true)
            .appendingPathComponent("state.json", isDirectory: false)
    }

    public init(storageURL: URL? = CalendarSetStore.defaultStorageURL) {
        self.storageURL = storageURL
        let builtInAll = CalendarSet.makeAllCalendars()
        self.sets = [builtInAll]
        self.activeSetID = builtInAll.id
        self.preferences = YoteiPreferences()

        load()
        enforceInvariants()
    }

    // MARK: - Computed Properties

    public var allCalendarsSet: CalendarSet {
        sets.first(where: \.isAllCalendars) ?? CalendarSet.makeAllCalendars()
    }

    public var activeSet: CalendarSet {
        sets.first(where: { $0.id == activeSetID }) ?? allCalendarsSet
    }

    public func set(withID id: UUID) -> CalendarSet? {
        sets.first(where: { $0.id == id })
    }

    // MARK: - CRUD & Selection

    @discardableResult
    public func createSet(
        name: String,
        calendarIDs: Set<String>,
        menuBarExcludedCalendarIDs: Set<String> = []
    ) -> CalendarSet {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedName = trimmed.isEmpty ? "Untitled Set" : trimmed
        let newSet = CalendarSet(
            id: UUID(),
            name: resolvedName,
            calendarIDs: calendarIDs,
            menuBarExcludedCalendarIDs: menuBarExcludedCalendarIDs,
            isAllCalendars: false
        )

        // Insert user sets before the built-in "All Calendars" set when it sits at the end.
        if let allIndex = sets.firstIndex(where: \.isAllCalendars), allIndex == sets.count - 1 {
            sets.insert(newSet, at: allIndex)
        } else {
            sets.append(newSet)
        }

        enforceInvariants()
        save()
        return newSet
    }

    public func updateSet(_ updated: CalendarSet) {
        guard let index = sets.firstIndex(where: { $0.id == updated.id }) else {
            return
        }
        let existing = sets[index]
        if existing.isAllCalendars {
            // Protect the built-in All Calendars set from losing its dynamic status,
            // while allowing per-calendar menu bar exclusions to be configured on it.
            let trimmed = updated.name.trimmingCharacters(in: .whitespacesAndNewlines)
            sets[index] = CalendarSet(
                id: existing.id,
                name: trimmed.isEmpty ? existing.name : trimmed,
                calendarIDs: [],
                menuBarExcludedCalendarIDs: updated.menuBarExcludedCalendarIDs,
                isAllCalendars: true
            )
        } else {
            let trimmed = updated.name.trimmingCharacters(in: .whitespacesAndNewlines)
            sets[index] = CalendarSet(
                id: existing.id,
                name: trimmed.isEmpty ? existing.name : trimmed,
                calendarIDs: updated.calendarIDs,
                menuBarExcludedCalendarIDs: updated.menuBarExcludedCalendarIDs,
                isAllCalendars: false
            )
        }
        enforceInvariants()
        save()
    }

    /// Toggles whether `calendarID` is excluded from the menu bar upcoming-event ticker for `setID`.
    public func setMenuBarExcluded(_ excluded: Bool, calendarID: String, inSetID setID: UUID) {
        guard var target = set(withID: setID) else { return }
        if excluded {
            target.menuBarExcludedCalendarIDs.insert(calendarID)
        } else {
            target.menuBarExcludedCalendarIDs.remove(calendarID)
        }
        updateSet(target)
    }

    public func deleteSet(id: UUID) {
        guard let index = sets.firstIndex(where: { $0.id == id }) else {
            return
        }
        // Built-in All Calendars set cannot be deleted.
        guard !sets[index].isAllCalendars else {
            return
        }

        sets.remove(at: index)

        if activeSetID == id {
            activeSetID = allCalendarsSet.id
        }
        if case .set(let pinnedID) = preferences.menuBarSource, pinnedID == id {
            isRestoring = true
            preferences.menuBarSource = .followActiveSet
            isRestoring = false
        }

        enforceInvariants()
        save()
    }

    public func moveSet(fromOffsets source: IndexSet, toOffset destination: Int) {
        guard !source.isEmpty else { return }
        let moving = source.sorted().compactMap { idx -> CalendarSet? in
            sets.indices.contains(idx) ? sets[idx] : nil
        }
        let adjustedDestination = destination - source.filter { $0 < destination }.count
        for idx in source.sorted(by: >) where sets.indices.contains(idx) {
            sets.remove(at: idx)
        }
        let clampedDestination = max(0, min(adjustedDestination, sets.count))
        sets.insert(contentsOf: moving, at: clampedDestination)
        enforceInvariants()
        save()
    }

    public func selectSet(id: UUID) {
        guard sets.contains(where: { $0.id == id }) else {
            return
        }
        activeSetID = id
        save()
    }

    /// Selects a set by 0-based index (e.g. `0` for `⌘1`, `1` for `⌘2`, ...).
    public func selectSet(atIndex index: Int) {
        guard sets.indices.contains(index) else {
            return
        }
        activeSetID = sets[index].id
        save()
    }

    /// Selects a set by 1-based keyboard shortcut number (`1...9` for `⌘1–⌘9`).
    public func selectSet(shortcutNumber number: Int) {
        guard number >= 1 else { return }
        selectSet(atIndex: number - 1)
    }

    public func updatePreferences(_ mutate: (inout YoteiPreferences) -> Void) {
        var copy = preferences
        mutate(&copy)
        preferences = copy
    }

    // MARK: - First-Run Mock Seeding

    /// Seeds realistic Calendar Sets (`Work + Personal`, `Work`, `Personal`, `All Calendars`)
    /// when running against mock calendars on a fresh state.
    public func seedMockDefaultsIfNeeded(calendars: [YoteiCalendar]) {
        let hasOnlyBuiltIn = sets.count == 1 && sets.first?.isAllCalendars == true
        guard hasOnlyBuiltIn else { return }

        let availableIDs = Set(calendars.map(\.id))
        let workIDs: Set<String> = Set([
            MockCalendarIDs.work,
            MockCalendarIDs.productTeam,
            MockCalendarIDs.engineering,
            MockCalendarIDs.clientSyncs
        ]).intersection(availableIDs)
        let personalIDs: Set<String> = Set([
            MockCalendarIDs.personal,
            MockCalendarIDs.family,
            MockCalendarIDs.birthdays,
            MockCalendarIDs.reminders
        ]).intersection(availableIDs)

        guard !workIDs.isEmpty || !personalIDs.isEmpty else { return }

        let combined = CalendarSet(
            name: "Work + Personal",
            calendarIDs: workIDs.union(personalIDs),
            isAllCalendars: false
        )
        let work = CalendarSet(
            name: "Work",
            calendarIDs: workIDs,
            isAllCalendars: false
        )
        let personal = CalendarSet(
            name: "Personal",
            calendarIDs: personalIDs,
            isAllCalendars: false
        )
        let allSet = allCalendarsSet

        sets = [combined, work, personal, allSet]
        activeSetID = combined.id
        enforceInvariants()
        save()
    }

    // MARK: - Persistence & Invariants

    private func enforceInvariants() {
        // Ensure exactly one built-in All Calendars set exists.
        if !sets.contains(where: \.isAllCalendars) {
            sets.append(CalendarSet.makeAllCalendars())
        }

        // Ensure activeSetID points to an existing set.
        if !sets.contains(where: { $0.id == activeSetID }) {
            activeSetID = allCalendarsSet.id
        }

        // Ensure pinned menu bar source points to an existing set.
        if case .set(let pinnedID) = preferences.menuBarSource,
           !sets.contains(where: { $0.id == pinnedID }) {
            isRestoring = true
            preferences.menuBarSource = .followActiveSet
            isRestoring = false
        }
    }

    private func load() {
        guard let storageURL, FileManager.default.fileExists(atPath: storageURL.path) else {
            return
        }
        do {
            let data = try Data(contentsOf: storageURL)
            let decoder = JSONDecoder()
            let state = try decoder.decode(PersistedState.self, from: data)
            isRestoring = true
            sets = state.sets
            activeSetID = state.activeSetID
            preferences = state.preferences
            isRestoring = false
        } catch {
            isRestoring = false
            // Fall back cleanly to defaults if persisted file is corrupted.
        }
    }

    private func save() {
        guard let storageURL else { return }
        let payload = PersistedState(
            sets: sets,
            activeSetID: activeSetID,
            preferences: preferences
        )
        do {
            let directory = storageURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(
                at: directory,
                withIntermediateDirectories: true
            )
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(payload)
            try data.write(to: storageURL, options: .atomic)
        } catch {
            // Persistence errors are non-fatal; in-memory state remains authoritative.
        }
    }
}
