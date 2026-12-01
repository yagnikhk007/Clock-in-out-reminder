# Changelog

All notable changes to this project are listed here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses [Semantic Versioning](https://semver.org/).

## [1.1.0] - 2026-12-01

### Added
- **Schedule & reminders…** settings (menu bar and app menu): choose work days, the clock-out start time and how often the clock-in and clock-out reminders repeat. No more editing the code. Saved settings carry over updates.

## [1.0.1] - 2026-12-01

### Added
- GitHub Actions release workflow: builds on GitHub and publishes a drag-to-Applications DMG with a SHA-256 checksum and a signed build-provenance attestation.

### Fixed
- Logout and shutdown weren't actually blocked: macOS doesn't let menu-bar-only apps cancel them. ClockGuard is now a regular app with a Dock icon. Clicking the Dock icon opens the ClockGuard menu.

## [1.0.0] - 2026-12-01

### Added
- Clock-in reminder on the first login, unlock or wake of the day, repeating until confirmed.
- Clock-out reminders from 5 PM, repeating until confirmed.
- Blocks logout, restart and shutdown until you confirm you've clocked out.
- Blocks screen locking with Ctrl+Cmd+Q and  → Lock Screen (needs Accessibility).
- Spoken warning when the screen locks or the lid closes after 5 PM without clocking out.
- Optional clock-in website or app, with an "Open" button in every popup.
- **Skip today** and **Not leaving yet** options.
- Menu bar clock icon with a coloured badge for today's state.
- Universal (Apple Silicon + Intel) build script and app icon.
