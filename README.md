<div align="center">
  <img src="docs/screenshots/app-icon.png" width="96" alt="Yotei app icon" />
  <h1>Yotei (予定)</h1>
  <p><strong>A lightweight, privacy-first native macOS menu bar calendar with Calendar Sets and a decoupled next-event ticker.</strong></p>
  <p>
    <a href="https://github.com/AboulEinein/yotei/actions/workflows/ci.yml">
      <img src="https://github.com/AboulEinein/yotei/actions/workflows/ci.yml/badge.svg" alt="CI status" />
    </a>
    <img src="https://img.shields.io/badge/macOS-15%2B-000000?logo=apple&logoColor=white" alt="macOS 15+" />
    <img src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white" alt="Swift 6" />
    <a href="LICENSE">
      <img src="https://img.shields.io/badge/License-MIT-blue.svg" alt="MIT License" />
    </a>
  </p>
</div>

---

## Screenshots

<table align="center">
  <tr>
    <td align="center" width="33%">
      <img src="docs/screenshots/popover-dark.png" alt="Yotei Popover in Dark Mode" width="260" /><br />
      <sub><strong>Dark Mode Popover</strong> — Month grid, SF Symbol calendar icons, and one-click Join</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/popover-light.png" alt="Yotei Popover in Light Mode" width="260" /><br />
      <sub><strong>Light Mode Popover</strong> — Crisp native macOS styling and multi-calendar color dots</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/popover-decoupled-nextup-dark.png" alt="Yotei Decoupled Next Up Banner" width="260" /><br />
      <sub><strong>Decoupled Next Up</strong> — Browsing <em>Personal</em> while menu bar stays pinned to <em>Work</em></sub>
    </td>
  </tr>
</table>

<table align="center">
  <tr>
    <td align="center" width="52%">
      <img src="docs/screenshots/settings-sets-dark.png" alt="Yotei Calendar Sets Settings" width="440" /><br />
      <sub><strong>Calendar Sets</strong> — Group accounts, assign per-account/per-calendar SF Symbols, and reorder <code>⌘1</code>–<code>⌘9</code></sub>
    </td>
    <td align="center" width="48%">
      <img src="docs/screenshots/settings-menubar-dark.png" alt="Yotei Menu Bar Settings with Live Preview" width="380" /><br />
      <sub><strong>Menu Bar &amp; Privacy</strong> — Live menu bar preview, decoupled source set, and screen-sharing protection</sub>
    </td>
  </tr>
</table>

---

## Features

- **Calendar Sets (`⌘1`–`⌘9`)** — Group calendars across all your macOS accounts (iCloud, Google, Exchange, CalDAV) into focused views like *Work*, *Personal*, or *Work + Personal*, alongside a built-in *All Calendars* set. Drag to reorder and switch instantly from the popover, right-click menu, or `⌘1`–`⌘9`.
- **Decoupled "Menu Bar Shows" (Strict No-Fallback Privacy)** — Pin your menu bar next-event ticker to a specific Calendar Set (e.g., *Work*) independently of what you browse in the popover. When pinned, the menu bar strictly shows events from that set and **never falls back** to other calendars when nothing is upcoming. If the popover is viewing another set that hides the menu bar's upcoming event, a compact **Next up** banner pins cleanly at the top of the popover.
- **Display Mirroring & Screen Sharing Privacy** — Automatically hides menu bar event text during macOS display mirroring or Screen Sharing. For Zoom, Google Meet, or Teams window sharing, toggle **Hide Event Text (Privacy)** anytime from the right-click menu, or turn on **Countdown Only (Hide Title)** to display only `in 14m`.
- **Per-Account & Per-Calendar SF Symbol Icons** — Assign SF Symbols to each calendar account with optional per-calendar overrides so you can tell *Engineering*, *Client Syncs*, and *Personal* events apart in a split second.
- **Calendar Names On Hover or Always** — Keep the agenda ultra-clean by revealing calendar names only on hover, show them always, or hide them completely.
- **One-Click Meeting Join (`⌘J`)** — Automatically detects Zoom, Google Meet, Microsoft Teams, Webex, FaceTime, and Whereby links from event URLs, locations, and notes, surfacing prominent **Join** buttons for active and imminent calls.
- **Default Calendar App Chooser** — Open full events directly in your preferred installed macOS calendar app (Apple Calendar, Fantastical, Notion Calendar, BusyCal, Morgen, Vimcal, or Outlook).
- **Keyboard-First Navigation** — Browse days, weeks, and months, switch Calendar Sets, inspect events, and join calls without lifting your hands from the keyboard.
- **100% Native macOS** — Built with Swift 6, SwiftUI, AppKit, and EventKit for instant startup, low memory footprint, and crisp native macOS 15 Sequoia integration.

---

## Installation

> **Requirements:** macOS 15.0 (Sequoia) or later.

### 1. Direct Download (Recommended)

Download the latest `Yotei-<version>-arm64.dmg` from [GitHub Releases](https://github.com/AboulEinein/yotei/releases/latest), open the disk image, and drag **Yotei.app** into **Applications**.

### 2. Homebrew Cask

```bash
brew install --cask abouleinein/tap/yotei
```

### 3. Build from Source

Requires Swift 6 (Xcode 16+ or matching Command Line Tools):

```bash
git clone https://github.com/AboulEinein/yotei.git
cd yotei
./scripts/build-app.sh release --install
open /Applications/Yotei.app
```

> [!NOTE]
> **First-launch Gatekeeper prompt:** Prebuilt GitHub Releases are ad-hoc signed rather than notarized with a paid Apple Developer ID certificate, so macOS will show *"Apple could not verify 'Yotei' is free of malware"* on first launch.
>
> To open Yotei (one-time):
> 1. **Without Terminal:** Click **Done** on the warning, open **System Settings → Privacy & Security**, scroll to the bottom, and click **Open Anyway**.
> 2. **Or via Terminal:** Clear the download quarantine flag once:
>    ```bash
>    xattr -cr /Applications/Yotei.app
>    ```
>
> You can also verify any release download against `SHA256SUMS.txt` on the release page, or build from source above.

---

## Auto-Updates

Yotei uses [Sparkle 2](https://sparkle-project.org/) for native, **EdDSA (Ed25519) cryptographically verified** in-app updates backed by GitHub Releases:

- Check manually anytime from the right-click menu or **Settings → General → Check for Updates…** (downloads and installs right inside Yotei).
- Configure **Automatically check for updates** and **Automatically download updates** in **Settings → General**.
- Every update archive is verified against the embedded public Ed25519 key (`SUPublicEDKey`) before Sparkle will install it.

> [!NOTE]
> **Calendar permission after updating:** Because prebuilt GitHub Releases are ad-hoc signed rather than signed with a paid Apple Developer ID certificate, macOS ties Calendar access to each release's binary signature and will ask you to click **Allow Full Access** once after an update. Your Calendar Sets, custom icons, and preferences are preserved automatically in `~/Library/Application Support/Yotei/`.

---

## Keyboard Shortcuts

When the Yotei popover is open:

| Shortcut | Action |
| --- | --- |
| `←` / `→` | Previous / next day |
| `↑` / `↓` | Previous / next week |
| `⌘←` / `⌘→` | Previous / next month |
| `T` | Jump to today |
| `Return` | Open primary event on the selected day |
| `Esc` | Dismiss event detail, or close the popover |
| `⌘1` – `⌘9` | Switch to Calendar Set 1–9 |
| `⌘J` | Quick-join the active or next upcoming meeting |
| `⌘R` | Refresh calendars |
| `⌘,` | Open Settings |

Right-click (or `Control`-click) the menu bar icon for quick access to Calendar Sets, **Menu Bar Shows**, privacy toggles, refresh, **Check for Updates…**, Settings, and Quit.

---

## Privacy

- **100% Local Calendar Access** — Yotei reads your calendars directly from macOS **EventKit** (`NSCalendarsFullAccessUsageDescription`) and stores Calendar Sets and preferences locally on your Mac.
- **Zero Telemetry** — No analytics, no crash-reporting SDKs, no accounts, and no backend servers.
- **Minimal Network Activity** — Yotei only touches the network when checking for app updates via Sparkle 2 (which can be turned off in Settings) or when you explicitly click a meeting link to join a call.

---

## Development & Testing

### Demo / Mock Mode (No Calendar Access Required)

Preview Yotei with realistic synthetic accounts, Calendar Sets, and events without prompting for Calendar access or modifying your saved settings:

```bash
./scripts/build-app.sh debug
./build/Yotei.app/Contents/MacOS/YoteiApp --mock
# or:
YOTEI_USE_MOCK=1 open build/Yotei.app
```

### Run Unit Tests

```bash
swift test
```

### Generate 2x Retina Snapshots

```bash
./build/Yotei.app/Contents/MacOS/YoteiApp --snapshot-dir /tmp/yotei-snapshots
```

### Tip: Stable Local Signing Identity (Keep TCC Calendar Permissions)

By default, `scripts/build-app.sh` ad-hoc signs `Yotei.app` (`-`), which causes macOS to re-prompt for Calendar permission after local rebuilds. Create a self-signed code-signing certificate named `Yotei Local Dev` in Keychain Access (auto-detected by `build-app.sh`), or pass an Apple Development identity explicitly:

```bash
YOTEI_SIGN_IDENTITY="Apple Development: Your Name (TEAMID)" ./scripts/build-app.sh release --install
```

---

## Contributing & License

- Contributions are welcome — see [CONTRIBUTING.md](CONTRIBUTING.md) to get started.
- Release history is tracked in [CHANGELOG.md](CHANGELOG.md), and maintainer release instructions are in [docs/RELEASING.md](docs/RELEASING.md).
- Licensed under the [MIT License](LICENSE).
