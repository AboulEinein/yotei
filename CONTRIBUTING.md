# Contributing to Yotei

Thank you for your interest in contributing to **Yotei**! Bug reports, feature ideas, documentation improvements, and pull requests are all welcome.

## Requirements

- **macOS 15.0 (Sequoia)** or later
- **Swift 6** (Xcode 16+ or matching Command Line Tools)

## Getting Started

1. Fork the repository and clone your fork:
   ```bash
   git clone https://github.com/<your-username>/yotei.git
   cd yotei
   ```
2. Run the unit test suite:
   ```bash
   swift test
   ```
3. Build the macOS `.app` bundle:
   ```bash
   ./scripts/build-app.sh debug
   ```

## Useful Development Modes

### Mock Mode (`--mock`)
Develop and test UI changes without granting Calendar permissions or touching your real calendars or persisted preferences:
```bash
./build/Yotei.app/Contents/MacOS/YoteiApp --mock
```

### Retina Snapshot Harness (`--snapshot-dir`)
Render deterministic 2x screenshots of the popover and Settings tabs for visual review:
```bash
./build/Yotei.app/Contents/MacOS/YoteiApp --snapshot-dir /tmp/yotei-snapshots
```

## Coding Guidelines

- **Swift 6 Strict Concurrency**: Keep all targets warning-free under Swift 6 concurrency checking. Prefer value types (`Sendable`), `@MainActor` isolation for UI/state stores, and avoid `@unchecked Sendable` unless strictly justified.
- **Architecture**: Keep pure business logic, models, date math, and parsers inside `Sources/YoteiCore` so they remain fast to unit test without AppKit/EventKit dependencies. Keep AppKit/SwiftUI views and controllers in `Sources/YoteiApp`.
- **Privacy First**: Never add telemetry, analytics, or external network requests unrelated to explicit user actions (like joining a meeting link or checking for updates via Sparkle).
- **Tests**: Add or update unit tests in `Tests/YoteiCoreTests` for any new logic or bug fix.

## Pull Request Process

1. Create a feature or fix branch from `main`.
2. Ensure `swift test` passes and `./scripts/build-app.sh release` succeeds cleanly.
3. For UI changes, include before/after screenshots (e.g., via `--snapshot-dir`).
4. Keep PRs focused, with a clear description of the problem and solution.
5. Open a pull request against `main` — GitHub Actions CI will automatically run tests, build the release bundle, and verify code signing.
