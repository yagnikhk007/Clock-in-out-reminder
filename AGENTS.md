# AGENTS.md: context and handoff for AI assistants

This file is for any AI model or new contributor picking up ClockGuard. It covers what the project is, how it works, why it's built this way, what has been tested, and what's left to do. Read it fully before changing code; several design choices look odd but are **required by macOS** (see [Hard-won lessons](#hard-won-lessons-read-before-changing-anything)).

_Last updated: 2026-12-01 · Version: 1.1.0 (bumped, not yet tagged or released; 1.0.0 is tagged)_

---

## 1. What ClockGuard is

A tiny macOS app (one Swift file, about 400 lines, no dependencies, no network access) that stops people forgetting to **clock in and clock out** on their workplace attendance system.

- **Clock-in:** on the first login, unlock or wake of a workday, a popup asks the user to clock in. It repeats every 15 minutes until they tap "I have clocked in".
- **Clock-out:** from 5 PM, a popup every 10 minutes until they tap "I have clocked out".
- **Blocks logout, restart, shutdown, Ctrl+Cmd+Q and  → Lock Screen** until the user confirms they've clocked out.
- **Can't block:** closing the lid, the Touch ID or power button, idle auto-lock. ClockGuard speaks "Wait! You have not clocked out yet." with `/usr/bin/say` instead, after 5 PM.
- ClockGuard **does not connect** to any attendance system. The user confirms with buttons. An optional clock-in website or app (set in Settings) adds an "Open …" button to every popup.

The original user's real problem: about 8 "Missed Punch-Out" entries in a month.

## 2. Repository map

| Path | Purpose |
|---|---|
| `ClockGuard.swift` | **The whole app.** Settings constants at the top. |
| `make_icon.swift` | Draws the app icon (clock + green check badge) into an `.iconset`. Run during the build. |
| `build.sh [version]` | Builds a universal (arm64 + x86_64) `build/ClockGuard.app` writes `Info.plist`, ad-hoc signs it, and packages `build/ClockGuard-<version>.dmg` (the app plus an Applications shortcut, made with `hdiutil`, retried because CI runners can report "Resource busy"). Default version is `1.1.0`. |
| `install.sh` | Runs `build.sh`, copies the app to `~/Applications`, and launches it. |
| `uninstall.sh` | Quits and removes the app and its preferences. |
| `.github/workflows/release.yml` | On a `v*` tag: builds on `macos-15`, writes a SHA-256 file for the DMG, creates a build-provenance attestation, and publishes a GitHub Release using `gh`. |
| `.github/ISSUE_TEMPLATE/*`, `pull_request_template.md` | GitHub templates |
| `README.md`, `SECURITY.md`, `CONTRIBUTING.md`, `CODE_OF_CONDUCT.md`, `CHANGELOG.md`, `LICENSE` (MIT) | Standard open-source docs |
| `build/` | Build output. Ignored by git. |

## 3. Architecture (`ClockGuard.swift`)

Plain AppKit, no storyboard or SwiftUI. `main` code at the bottom creates `NSApplication`, sets `AppDelegate`, and calls `setActivationPolicy(.regular)`.

**Top-level globals and computed state**
- Schedule settings, read from `UserDefaults` with `default*` fallbacks: `workdays` (1=Sun…7=Sat, default Mon–Fri), `clockOutStartHour` (17), `clockInRepeatMinutes` (15), `clockOutRepeatMinutes` (10). Changed in `openSchedule()` (menu: "Schedule & reminders…").
- Day state: `clockedIn`, `clockedOut`, `skipped`, `isWorkday`, `afterClockOutHour`, `active` (= workday and not skipped).
- Optional target: `targetIsApp`, `targetURLString`, `targetAppPath`, `hasTarget`, `targetName`, `openButton`, `whereText`, `openTarget()`.

**`AppDelegate` responsibilities**

| Area | Functions |
|---|---|
| Startup | `applicationDidFinishLaunching`: login item, menus, observers, event tap, 60-second timer, first-run settings |
| Login item | `registerLoginItem()`, using `SMAppService.mainApp.register()` |
| Reminder loop | `tick()` (every 60 s), `check(force:)`, `didWake`, `didUnlock` |
| Dialogs | `show(title, text, buttons) -> String` returns the **clicked button's title** (switch on titles, not indexes). `askClockIn()`, `askClockOut()` |
| Logout/shutdown block | `applicationShouldTerminate` returns `.terminateCancel` unless confirmed. `allowQuit` is set only by the menu's "Quit ClockGuard". |
| Lock block | `startLockKeyTap()` creates a `CGEventTap` (keyDown, leftMouseDown, leftMouseUp). `handleKey` handles Ctrl+Cmd+Q (keycode 12). `handleClick` and `isLockScreenMenuItem` use an AX hit-test for a menu item titled "Lock Screen". `askBeforeLock()` asks first, then `lockNow()` re-posts Ctrl+Cmd+Q tagged with `syntheticMarker` so the tap lets it through. |
| Lock/sleep warning | `goingAway()` speaks a warning on `com.apple.screenIsLocked` or `willSleep` after 5 PM |
| Settings | `openSettings()`: a URL text field (an empty value is allowed and clears the target), "Choose an app…" (`NSOpenPanel`), or Cancel |
| Menus | `setupMenu`/`refreshMenu` (menu bar icon is an SF Symbol plus a coloured badge from `paletteColors`), `setupMainMenu`, `applicationDockMenu`, `applicationShouldHandleReopen` (a Dock click opens the status menu) |

**Persisted state:** `UserDefaults`, domain `dev.local.clockguard`

| Key | Value |
|---|---|
| `clockIn`, `clockOut`, `skip` | `"yyyy-MM-dd"` of the day it was set. Comparing to today means a new day resets automatically. |
| `clockInTime`, `clockOutTime` | `"h:mm a"`, shown in the menu |
| `targetType` | `"url"`, `"app"`, or missing (nothing set) |
| `targetURL`, `targetApp` | URL string, or the app's file path |
| `workdays` | `[Int]` of weekdays (1=Sun…7=Sat). Missing means Mon–Fri. |
| `clockOutHour`, `clockInRepeat`, `clockOutRepeat` | Ints (hour 0–23, minutes). Missing means 17, 15, 10. |
| `setupShown` | Bool. The first-run settings popup has been shown once. |

Reset everything with `defaults delete dev.local.clockguard`.

## 4. Hard-won lessons (read before changing anything)

1. **It must be a regular Dock app, not `LSUIElement`/`.accessory`.** At logout, `loginwindow` handles "UI Element" apps in a later phase that **can't cancel** logout or shutdown. The system log literally says `App is UI Element, do not add it`. The menu-bar-only version showed its popup, but logout happened anyway, and shutdown didn't ask it at all. Fixed by removing `LSUIElement` from `Info.plist` and using `.regular`. Check with `lsappinfo info -only applicationtype ClockGuard`, which should print `"Foreground"`. **Don't "fix" the Dock icon.**
2. **Keep the Accessibility permission working across rebuilds** with a stable designated requirement: `codesign --sign - -r='designated => identifier "dev.local.clockguard"'`. A plain ad-hoc signature is tied to the exact build, so every rebuild silently invalidated the permission: the switch looked on, but the app wasn't trusted. If it breaks: `tccutil reset Accessibility dev.local.clockguard`, then re-enable it in System Settings.
3. **Locking can't be cancelled by any API.** That's why the app catches the input that *triggers* locking: the shortcut, and the menu click detected through AX. Synthetic events carry `syntheticMarker` in `eventSourceUserData` so the tap doesn't block them. Lid, Touch ID and idle lock are truly impossible to block.
4. **Lock Screen menu detection matches the English title "Lock Screen" only.** Other system languages won't be caught. This is a known limitation.
5. **Testing logout safely:** `osascript -e 'tell application "ClockGuard" to quit'` exercises `applicationShouldTerminate`, but it **does not** reproduce `loginwindow`'s phases. Lesson 1 was only found with a real logout. Always ask a human to do a real logout and shutdown test after touching this code.
6. **Reading system logs from the shell:** in zsh, `log` is a builtin. Use `/usr/bin/log show --start "YYYY-MM-DD HH:MM:SS" --style compact | grep -i clockguard`.
7. `show()` returns button **titles** because the button list changes (the "Open …" button exists only when a target is set, and "Not leaving yet" only before 5 PM). Never switch on indexes.

## 5. Build, run, test

```bash
./install.sh                 # build + install to ~/Applications + launch
./build.sh 1.1.0             # release build only → build/
./uninstall.sh
```

- Requires macOS 13+ and Xcode Command Line Tools. Swift 6 toolchain, compiled with `-swift-version 5` to avoid strict-concurrency errors.
- No automated tests: the behaviour is mostly OS events. Use the manual checklist in `CONTRIBUTING.md`. Use the menu's **Reset today** to start over.
- Accessibility must be on for lock blocking. While it's off, the menu shows "⚠️ Lock blocking off".

## 6. Current status

**Verified by a human on macOS 15.5 (Intel):**
- ✅ Clock-in popup, menu bar states
- ✅ Ctrl+Cmd+Q blocked
- ✅ **Real logout blocked and real shutdown blocked** (after the Dock-app fix)
- ✅ App icon, optional and empty settings, universal build, 316 KB DMG (mounted and checked: universal, signed, v1.0.0), checksum, valid workflow YAML

**Not yet verified:**
- ⬜  → Lock Screen click blocking. The code is in, but the user hasn't confirmed it explicitly since the Accessibility re-grant.
- ⬜ GitHub release workflow and attestation. It only runs on GitHub, and the repo isn't pushed yet.
- ⬜ Apple Silicon runtime. It builds universal but has only been run on Intel.
- ⬜ The 5 PM clock-out popup cycle and the spoken warning in real use.

**Release state:** **not a git repo yet**; nothing committed or pushed.

## 7. Next steps (open TODOs)

1. Replace `<your-username>` placeholders in `README.md`, `SECURITY.md` and `CONTRIBUTING.md`.
2. ~~Change `[Unreleased]` to `[1.0.1]` in `CHANGELOG.md`~~ (done). Commit, then tag `v1.1.0`.
3. `git init`, make the first commit, create a **public** GitHub repo, and push. Attestation is free only for public repos.
4. On GitHub, enable **Settings → Code security → Private vulnerability reporting**; `SECURITY.md` relies on it.
5. Tag `v1.1.0` and push it, then confirm the Release workflow succeeds and `gh attestation verify` passes.
6. Suggested repo description: *"Tiny macOS menu bar app that reminds you to clock in and blocks logout, shutdown and screen lock until you've clocked out."*

**Ideas, not committed to:** localised "Lock Screen" detection; Apple notarization (needs a $99/yr Apple Developer account); optional reading of attendance status from a website (the user considered this and declined for now).

## 8. Constraints and conventions

- **Keep it tiny:** one Swift file, no third-party dependencies, **no network calls**. `SECURITY.md` promises this.
- Never store or log keystrokes. The event tap only acts on the lock shortcut and the Lock Screen click.
- Don't add personal or company data (names other than the LICENSE holder, internal URLs, emails) to the repo.
- Add every change to `CHANGELOG.md` under **Unreleased** ([Keep a Changelog](https://keepachangelog.com/en/1.1.0/) format, SemVer).
- Bundle id `dev.local.clockguard` is used by the code signature, the Accessibility record and the UserDefaults domain. **Changing it resets every user's permission and data.**
