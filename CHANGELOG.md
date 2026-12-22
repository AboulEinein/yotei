# Changelog

All notable changes to **Yotei** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.1.7] - 2026-12-22

### Added

- **Searchable, Resizable Calendar Sets & Dual Bulk Actions** — Added live calendar search, resizable Calendar Sets window, active-set sidebar indicator, middle truncation with full-name tooltips for email-named calendars, and column-aligned `All · None` controls for both **Popover** and **Menu Bar**.
- **Expanded Meeting Link Detection** — Unwraps Outlook SafeLinks and Google redirect URLs, and detects Microsoft Teams v2/cloud, Slack Huddles, Whereby, Jitsi, Amazon Chime, and GoToMeeting links.
- **Interactive Event Detail Metadata** — Displays non-meeting event URLs, opens physical locations in Apple Maps, and makes links inside event notes clickable.
- **VoiceOver & Reduce Transparency Support** — Added accessible labels, traits, and actions across popover event rows, month cells, settings checkboxes, and the status bar button, plus opaque fallback when macOS Reduce Transparency is enabled.
- **Lost Calendar Access Menu Bar Indicator** — Surfaces a warning dot and tooltip in the menu bar if macOS resets Calendar permission after an update, plus opens Settings when relaunching Yotei while its icon is hidden behind a notch.

### Changed

- **WCAG AA Contrast & Light Mode Polish** — Raised text contrast across Dark and Light Mode (live/imminent status labels, `Join` capsule, all-day pill foreground selection, weekday/column headers, and past rows), gave month-grid dots clean clearance above the selected-week capsule, and raised Light Mode vibrant color fidelity.
- **Smarter `⌘J`, Always-Visible Imminent `Join` & Scroll-to-Now** — `⌘J` joins the viewed event first, then the active meeting, then upcoming; `Join` stays visible on imminent meetings; reopening the popover returns to today and scrolls past earlier meetings on busy afternoons.
- **Scrollable Settings & Apple Calendar Deep-Linking** — Clamped Settings height to screen bounds with vertical scrolling for 14" displays, highlighted the menu bar icon while the popover is open, and deep-linked **Open in Calendar** via `ical://ekevent/<id>` for Apple Calendar.
- **Day-Indexed Performance & Cleanup** — Cached per-day event indexing (`EventDayIndex`) for smooth scrolling on large calendars, and removed dead pinned-set code.

### Fixed

- **Time Zone Travel & Distant Month Browsing** — Observed `NSSystemTimeZoneDidChange` to update times and day boundaries automatically, and ensured `selectedDate` is always covered in EventKit fetch windows.
- **Multi-Day Timed Event Labels & Event Detail Alignment** — Displayed day-contextual `Starts` / `All day` / `Ends` times on multi-day rows, showed full start-to-end ranges in Event Detail, and fixed centered titles on minimal events.
- **Resilient `state.json` Persistence & Calendar-ID Healing** — Backed up unreadable `state.json` files instead of silently wiping Calendar Sets, decoded sets resiliently, and healed sets when EventKit reassigns calendar identifiers.
- **Sparkle Manual Check Regression** — Fixed `canCheckForUpdates` KVO registration (`[.initial, .new]`) so **Check for Updates…** stays enabled when automatic checks are turned off.

## [0.1.6] - 2026-12-19

### Changed

- **Unified Visual Redesign (Ink, Paper & Vermilion)** — Introduced a cohesive design system (`YoteiDesign.swift`) across Dark Mode (deep ink) and Light Mode (near-white paper) with a single vermilion accent reserved for today.
- **Popover & Live Meeting Card** — Redesigned the month header, capsule week band, vermilion today cell, and title-first event rows with calendar-tinted icon tiles. Active meetings now render as a tinted card showing remaining time, a live progress bar, and a green **Join** capsule.
- **Redesigned Event Detail** — Replaced form-style rows with a vertical calendar color bar, hairline-separated icon rows, attendee initials avatars with response checkmarks, and full-width **Open in Calendar** / **Join** action buttons.
- **Polished Settings & Menu Bar Ticker** — Added a dedicated **Popover** section with segmented controls and color preview dots in **Settings → General**, a miniature Mount Yotei desktop scene for the live preview in **Settings → Menu Bar**, overlapping color-dot stacks and small-caps headers in **Settings → Calendar Sets**, a stroke-free rounded imminent pill, and a knockout-ring update dot.
- **Interactive Website Redesign** — Rebuilt the GitHub Pages site (`docs/index.html`) with an editorial hero, a live macOS desktop simulator synced to the redesigned app, interactive feature specimens, and refreshed documentation in `README.md`.

## [0.1.5] - 2026-12-18

### Fixed

- **Deleted Events Staying Visible** — Always flush `EKEventStore`'s in-process cache (`store.reset()`) before fetching events, trigger `refreshSourcesIfNecessary()` on manual refresh (`⌘R`), wake, throttled popover open, and 3-minute periodic background ticks, and filter out `.canceled` EventKit events so externally deleted or canceled events disappear promptly.
- **Sparkle Startup Delegate Wiring** — Attach `UpdateController` as the Sparkle delegate owner before starting `SPUStandardUpdaterController` and shorten the default scheduled background check interval to 4 hours (`14400`s).

## [0.1.4] - 2026-12-16

### Added

- **Visual 4×4 Icon Grid Picker** — Replaced text-only dropdown menus for account and calendar icons with a visual 4×4 SF Symbol grid popover so every icon can be previewed before selecting.
- **Per-Calendar-Set Menu Bar Exclusions** — Exclude noisy calendars from menu bar upcoming events independently per Calendar Set (including *All Calendars*) while keeping them visible in the popover.

### Changed

- **Redesigned Calendar Sets Table UI** — Replaced hidden hover glyphs with a pinned `Calendar | Popover | Menu Bar | Icon` column header bar and clear native checkboxes per calendar, plus an excluded-count summary in the set header.
- **Menu Bar Follows Active Calendar Set** — Simplified menu bar event selection so the ticker always tracks the active Calendar Set (honoring that set's per-calendar Menu Bar checkboxes).

## [0.1.3] - 2026-12-15

### Added

- **Popover Transparency Control** — Added a **Popover transparency** slider (`0%–100%`) in **Settings → General → Calendar**, defaulting to `10%` (almost opaque for crisp legibility over bright wallpapers) with matching sticky day-header opacity.
- **Gentle Sparkle 2 Update Indicators** — Background update checks now surface non-intrusive indicators instead of modal popups: a subtle `5 pt` accent dot on the menu bar icon, a dismissible 1-click **Install** banner in the popover, a highlighted right-click menu item, and an inline update note in **Settings → General → Updates**.

## [0.1.2] - 2026-12-15

### Added

- **Compact Menu Bar Ticker Styles** — Added 6 menu bar layout styles in **Settings → Menu Bar** with **Two-Line Stacked** as the new default (~50% narrower than classic single-line), plus **Auto-Compact (≤ 30m)**, **Compact Single-Line**, **Countdown Only**, **Icon + Dot (Imminent Badge)**, and **Full Single-Line**.
- **Wider Max Title Length Range** — Lowered the **Max title length** slider minimum to `10` chars (default `20`) and updated the live preview strip to render the exact native menu bar output.

### Changed

- **Update Permission Note** — Added a note in `README.md` explaining the one-time macOS Calendar permission prompt after ad-hoc signed updates.

## [0.1.1] - 2026-12-15

### Changed

- **Taller Popover Layout** — Increased the popover height from `580 pt` to `740 pt` (`320 × 740 pt`), showing 4–5 more events at a glance while automatically clamping to the active display's visible height on smaller laptop screens.
- **First-Launch Gatekeeper Docs & Homebrew Caveats** — Documented the no-Terminal **System Settings → Privacy & Security → Open Anyway** flow alongside `xattr -cr` in `README.md` and the Homebrew Cask `caveats`.

## [0.1.0] - 2026-12-15

Initial public release of Yotei — a lightweight, native macOS menu bar calendar built with Swift 6, SwiftUI, AppKit, and EventKit.

### Added

- **Calendar Sets (`⌘1`–`⌘9`)** — Organize calendars across iCloud, Google, Exchange, and CalDAV accounts into custom sets alongside the built-in *All Calendars* set, with drag-to-reorder and instant switching from the popover or right-click menu.
- **Decoupled "Menu Bar Shows" with Strict No-Fallback Privacy** — Pin the menu bar next-event ticker to a specific Calendar Set independently of the active popover view. Strictly displays events from the pinned set and never falls back to other calendars; surfaces a compact pinned **Next up** banner in the popover whenever the menu bar's upcoming event is hidden by the currently browsed set.
- **Display Mirroring & Screen Sharing Privacy** — Automatically hides menu bar event text when macOS display mirroring or Screen Sharing is active, plus a manual **Hide Event Text (Privacy)** right-click toggle and **Countdown only (hide title)** option for Zoom, Meet, and Teams screen sharing.
- **Menu Bar Customization & Live Preview** — Choose *Date Icon + Next Event* or *Date Icon Only* (with Apple's native `1.calendar`–`31.calendar` SF Symbols), configure lookahead window, skip all-day or declined events, adjust max title length, and preview changes live in Settings.
- **Per-Account & Per-Calendar SF Symbol Icons** — Assign SF Symbols per account with per-calendar overrides to visually distinguish work, engineering, client, and personal calendars at a glance.
- **Calendar Colors & Name Display Modes** — Choose *Subtle*, *Balanced*, or *Vibrant* calendar colors, and show calendar names on events *On Hover*, *Always*, or *Off*.
- **Reminders & Grouped Birthdays** — Displays events from `Reminders` / `Tasks` calendars with a distinct hollow rounded checkbox (and clean single-time formatting for zero-duration reminders), prefixes birthdays with `🎂`, and groups multiple birthdays cleanly beneath regular all-day pills.
- **Sticky Day Headers & Scroll-Synced Month Grid** — Compact 6-row month calendar and 14-day agenda with sticky pinned day headers; scrolling the schedule smoothly updates the highlighted day and active-week band in the month grid.
- **One-Click Meeting Join (`⌘J`)** — Automatic detection of Zoom, Google Meet, Microsoft Teams, Webex, and FaceTime links from event URLs, locations, and notes, with prominent **Join** buttons for active calls and hover-revealed buttons for upcoming calls.
- **Default Calendar App & Startup Preferences** — Pick your preferred installed calendar app (Apple Calendar, Fantastical, BusyCal, Notion Calendar, Outlook, Google Calendar in browser, etc.) and toggle **Launch Yotei at login** via `SMAppService`.
- **Keyboard-First Popover Navigation** — Full arrow navigation (`←`/`→`/`↑`/`↓`), month stepping (`⌘←`/`⌘→`), jump to today (`T`), open primary event (`Return`), dismiss (`Esc`), quick-join (`⌘J`), refresh (`⌘R`), and settings (`⌘,`).
- **Sparkle 2 Automatic Updates** — Native EdDSA-verified in-app updates via `Check for Updates…`, with *Automatically check for updates* and *Automatically download updates* toggles in Settings.
- **Developer Tooling** — `--mock` demo mode with realistic synthetic data, `--snapshot-dir` 2x Retina screenshot harness, and 55 Swift Testing unit tests.
