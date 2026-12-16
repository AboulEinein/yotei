import AppKit
import Foundation
import SwiftUI
import YoteiCore

/// Renders deterministic off-screen 2x PNG snapshots of the real compiled SwiftUI views
/// without showing any windows on screen, then exits cleanly.
@MainActor
enum SnapshotRenderer {
    static func run(outputDirectoryPath: String) async {
        let outputDir = URL(fileURLWithPath: outputDirectoryPath, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
        } catch {
            fputs("SnapshotRenderer: failed to create output directory: \(error)\n", stderr)
            NSApp.terminate(nil)
            return
        }

        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: Date())
        let referenceDate = calendar.date(bySettingHour: 10, minute: 15, second: 0, of: todayStart) ?? Date()

        let mockProvider = MockCalendarProvider(referenceDate: referenceDate, calendar: calendar)
        let setStore = CalendarSetStore(storageURL: nil)
        setStore.seedMockDefaultsIfNeeded(calendars: MockCalendarProvider.mockCalendars)

        let store = YoteiStore(
            calendarProvider: mockProvider,
            setStore: setStore,
            calendar: calendar,
            initialDate: referenceDate
        )
        await store.refresh()

        let workPersonalSet = store.setStore.sets.first(where: { $0.name == "Work + Personal" })
        let workSet = store.setStore.sets.first(where: { $0.name == "Work" })
        let personalSet = store.setStore.sets.first(where: { $0.name == "Personal" })

        // Showcase per-calendar custom icon overrides alongside inherited account icons
        store.setCalendarIcon("heart.fill", forCalendarID: MockCalendarIDs.family)
        store.setCalendarIcon("laptopcomputer", forCalendarID: MockCalendarIDs.engineering)

        let popoverSize = NSSize(width: PopoverLayout.width, height: PopoverLayout.preferredHeight)

        // 1. popover-dark.png (320x740, .darkAqua, active: Work + Personal, default On Hover names)
        if let workPersonalSet {
            store.setStore.selectSet(id: workPersonalSet.id)
        }
        if let workSet {
            store.setStore.updatePreferences {
                $0.menuBarSource = .set(workSet.id)
                $0.calendarNameDisplay = .onHover
            }
        }
        store.selectedEvent = nil
        await renderSnapshot(
            view: PopoverRootView(store: store, isMockMode: true, onOpenSettings: { _ in }),
            size: popoverSize,
            appearanceName: .darkAqua,
            to: outputDir.appendingPathComponent("popover-dark.png")
        )

        // 1b. popover-always-names-dark.png (320x740, .darkAqua, active: Work + Personal, Always calendar names)
        store.setStore.updatePreferences { $0.calendarNameDisplay = .always }
        await renderSnapshot(
            view: PopoverRootView(store: store, isMockMode: true, onOpenSettings: { _ in }),
            size: popoverSize,
            appearanceName: .darkAqua,
            to: outputDir.appendingPathComponent("popover-always-names-dark.png")
        )
        store.setStore.updatePreferences { $0.calendarNameDisplay = .onHover }

        // 2. popover-light.png (320x740, .aqua, active: Work + Personal, menu bar pinned to Work)
        await renderSnapshot(
            view: PopoverRootView(store: store, isMockMode: true, onOpenSettings: { _ in }),
            size: popoverSize,
            appearanceName: .aqua,
            to: outputDir.appendingPathComponent("popover-light.png")
        )

        // 3. popover-decoupled-nextup-dark.png (320x740, .darkAqua, active: Personal, menu bar pinned to Work)
        if let personalSet {
            store.setStore.selectSet(id: personalSet.id)
        }
        if let workSet {
            store.setStore.updatePreferences { $0.menuBarSource = .set(workSet.id) }
        }
        store.selectedEvent = nil
        await renderSnapshot(
            view: PopoverRootView(store: store, isMockMode: true, onOpenSettings: { _ in }),
            size: popoverSize,
            appearanceName: .darkAqua,
            to: outputDir.appendingPathComponent("popover-decoupled-nextup-dark.png")
        )

        // 4. event-detail-dark.png (320x740, .darkAqua, inspecting imminent Zoom Design Review event)
        if let workPersonalSet {
            store.setStore.selectSet(id: workPersonalSet.id)
        }
        store.selectedEvent = store.events.first(where: { $0.id == "mock-evt-design" })
            ?? store.events.first(where: { $0.meetingLink != nil })
        await renderSnapshot(
            view: PopoverRootView(store: store, isMockMode: true, onOpenSettings: { _ in }),
            size: popoverSize,
            appearanceName: .darkAqua,
            to: outputDir.appendingPathComponent("event-detail-dark.png")
        )
        store.selectedEvent = nil

        // 5. settings-general-dark.png (480pt wide, auto-fit height, .darkAqua)
        let snapshotUpdateController = UpdateController(isMockMode: true, isSnapshotMode: true)
        await renderAutoFitSnapshot(
            view: GeneralSettingsView(store: store, updateController: snapshotUpdateController),
            width: 480,
            fallbackHeight: 500,
            appearanceName: .darkAqua,
            to: outputDir.appendingPathComponent("settings-general-dark.png")
        )

        // 5b. popover-update-ready-dark.png & settings-general-update-dark.png
        let previewUpdateController = UpdateController(
            isMockMode: true,
            isSnapshotMode: true,
            previewAvailableUpdate: AvailableUpdate(version: "0.1.3", isDownloadedReadyToInstall: true)
        )
        if let workPersonalSet {
            store.setStore.selectSet(id: workPersonalSet.id)
        }
        await renderSnapshot(
            view: PopoverRootView(
                store: store,
                updateController: previewUpdateController,
                isMockMode: true,
                onOpenSettings: { _ in }
            ),
            size: popoverSize,
            appearanceName: .darkAqua,
            to: outputDir.appendingPathComponent("popover-update-ready-dark.png")
        )
        await renderAutoFitSnapshot(
            view: GeneralSettingsView(store: store, updateController: previewUpdateController),
            width: 480,
            fallbackHeight: 520,
            appearanceName: .darkAqua,
            to: outputDir.appendingPathComponent("settings-general-update-dark.png")
        )

        // 6. settings-sets-dark.png & settings-sets-light.png (680x480, CalendarSetsSettingsView)
        if let workPersonalSet {
            store.setStore.selectSet(id: workPersonalSet.id)
            // Showcase: Engineering & Work checked in both, Product Team excluded from Menu Bar, Birthdays excluded from Popover
            var previewSet = workPersonalSet
            previewSet.calendarIDs.remove(MockCalendarIDs.birthdays)
            store.setStore.updateSet(previewSet)
            store.setExcludedFromMenuBar(true, forCalendarID: MockCalendarIDs.productTeam, inSetID: workPersonalSet.id)
            store.setExcludedFromMenuBar(true, forCalendarID: MockCalendarIDs.family, inSetID: workPersonalSet.id)
        }
        await renderSnapshot(
            view: CalendarSetsSettingsView(store: store),
            size: NSSize(width: 680, height: 480),
            appearanceName: .darkAqua,
            to: outputDir.appendingPathComponent("settings-sets-dark.png")
        )
        await renderSnapshot(
            view: CalendarSetsSettingsView(store: store),
            size: NSSize(width: 680, height: 480),
            appearanceName: .aqua,
            to: outputDir.appendingPathComponent("settings-sets-light.png")
        )

        if let allCalendarsSet = store.setStore.sets.first(where: { $0.isAllCalendars }) {
            store.setStore.selectSet(id: allCalendarsSet.id)
            store.setExcludedFromMenuBar(true, forCalendarID: MockCalendarIDs.birthdays, inSetID: allCalendarsSet.id)
            await renderSnapshot(
                view: CalendarSetsSettingsView(store: store),
                size: NSSize(width: 680, height: 480),
                appearanceName: .darkAqua,
                to: outputDir.appendingPathComponent("settings-sets-all-dark.png")
            )
            if let workPersonalSet {
                store.setStore.selectSet(id: workPersonalSet.id)
            }
        }

        // 6b. icon-picker-popover-dark.png (268pt wide visual SF Symbol grid)
        await renderAutoFitSnapshot(
            view: IconPickerPopoverView(
                title: "Family Icon",
                defaultOptionTitle: "Inherit Account (Home)",
                defaultOptionSymbol: "house.fill",
                noneOptionTitle: "Dot Only",
                noneOptionSymbol: "circle.fill",
                selectedValue: "heart.fill",
                accentColor: .green,
                onSelect: { _ in }
            ),
            width: 268,
            fallbackHeight: 320,
            appearanceName: .darkAqua,
            to: outputDir.appendingPathComponent("icon-picker-popover-dark.png")
        )

        // 7. settings-menubar-dark.png (480pt wide, auto-fit height, .darkAqua)
        await renderAutoFitSnapshot(
            view: MenuBarSettingsView(store: store),
            width: 480,
            fallbackHeight: 560,
            appearanceName: .darkAqua,
            to: outputDir.appendingPathComponent("settings-menubar-dark.png")
        )

        NSApp.terminate(nil)
    }

    private static func renderAutoFitSnapshot<V: View>(
        view: V,
        width: CGFloat,
        fallbackHeight: CGFloat,
        appearanceName: NSAppearance.Name,
        to destinationURL: URL
    ) async {
        let probe = NSHostingView(
            rootView: view
                .environment(\.colorScheme, appearanceName == .darkAqua ? .dark : .light)
        )
        probe.appearance = NSAppearance(named: appearanceName)
        probe.layoutSubtreeIfNeeded()
        let measuredHeight = ceil(probe.fittingSize.height)
        let resolvedHeight = measuredHeight > 100 ? measuredHeight : fallbackHeight
        print("Auto-fit size for \(destinationURL.lastPathComponent): \(Int(width))x\(Int(resolvedHeight))")
        await renderSnapshot(
            view: view,
            size: NSSize(width: width, height: resolvedHeight),
            appearanceName: appearanceName,
            to: destinationURL
        )
    }

    private static func renderSnapshot<V: View>(
        view: V,
        size: NSSize,
        appearanceName: NSAppearance.Name,
        to destinationURL: URL
    ) async {
        guard let appearance = NSAppearance(named: appearanceName) else {
            fputs("SnapshotRenderer: unavailable appearance \(appearanceName.rawValue)\n", stderr)
            return
        }

        let colorScheme: ColorScheme = (appearanceName == .darkAqua) ? .dark : .light
        let wrapped = view
            .frame(width: size.width, height: size.height)
            .background(Color(nsColor: .windowBackgroundColor))
            .environment(\.colorScheme, colorScheme)

        let hostingView = NSHostingView(rootView: wrapped)
        hostingView.frame = NSRect(origin: .zero, size: size)
        hostingView.appearance = appearance

        // Attach to an off-screen, never-ordered NSWindow so AppKit/SwiftUI dynamic colors,
        // List, and Form controls resolve and lay out identically to live windows.
        let window = NSWindow(
            contentRect: NSRect(x: -10_000, y: -10_000, width: size.width, height: size.height),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = appearance
        window.backgroundColor = .windowBackgroundColor
        window.isReleasedWhenClosed = false
        window.contentView = hostingView
        window.setContentSize(size)

        hostingView.layoutSubtreeIfNeeded()
        try? await Task.sleep(for: .milliseconds(160))
        hostingView.layoutSubtreeIfNeeded()

        let scale = 2
        let pixelWidth = Int(size.width) * scale
        let pixelHeight = Int(size.height) * scale

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelWidth,
            pixelsHigh: pixelHeight,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            fputs("SnapshotRenderer: failed to allocate bitmap rep for \(destinationURL.lastPathComponent)\n", stderr)
            return
        }
        rep.size = size

        appearance.performAsCurrentDrawingAppearance {
            hostingView.cacheDisplay(in: hostingView.bounds, to: rep)
        }

        if let pngData = rep.representation(using: .png, properties: [:]) {
            do {
                try pngData.write(to: destinationURL, options: .atomic)
                print("Snapshot saved: \(destinationURL.path)")
            } catch {
                fputs("SnapshotRenderer: failed writing \(destinationURL.path): \(error)\n", stderr)
            }
        }

        window.contentView = nil
    }
}
