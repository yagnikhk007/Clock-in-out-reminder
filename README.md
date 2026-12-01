# ClockGuard

A tiny macOS menu bar app that makes sure you **clock in** when you start your day and **clock out** before you leave.

It works with any attendance system. You don't connect anything; you just confirm with a button.

## Features

- **Clock-in reminder**: on your first login, unlock or wake of the day, a popup asks you to clock in. It comes back every 15 minutes until you tap **I have clocked in**.
- **Clock-out reminder**: from 5 PM, a popup every 10 minutes until you tap **I have clocked out**.
- **Blocks logout, restart and shutdown** until you confirm you've clocked out.
- **Blocks locking the screen** with **Ctrl+Cmd+Q** and with ** → Lock Screen**.
- **Spoken warning** if you close the lid or the screen locks some other way after 5 PM.
- **Optional "Open" button**: set your clock-in website or app, and every popup gets a button that opens it.
- **Skip today** for days off, and **Not leaving yet** for restarts in the middle of the day.
- Menu bar clock icon with a coloured badge: red ✕ not clocked in · green dot clocked in · orange ! time to clock out · green ✓ clocked out · grey clock off today.

**Tiny:** about 300 KB to download, one Swift file, no dependencies, no network access. It runs natively on both Apple Silicon and Intel Macs.

## Install

Requires macOS 13 Ventura or later.

### Option 1: Download (easiest)

1. Download **`ClockGuard-x.y.z.dmg`** from the [latest release](../../releases/latest), under **Assets**. Ignore "Source code"; GitHub adds it to every release.
2. Open the DMG and drag **ClockGuard** onto the **Applications** shortcut.
3. **First launch:** the app isn't notarized by Apple, so right-click **ClockGuard.app** and choose **Open**, then click **Open** again. If macOS still blocks it, go to **System Settings → Privacy & Security** and click **Open Anyway**.

ClockGuard adds itself to your Login Items, so it runs every time you log in.

#### Verify your download (optional)

Every release is built by GitHub Actions straight from this repository's source code, and carries a signed [build attestation](https://docs.github.com/en/actions/security-for-github-actions/using-artifact-attestations). To prove the DMG you downloaded is exactly what GitHub built from this code:

```bash
gh attestation verify ClockGuard-x.y.z.dmg --repo <your-username>/ClockGuard
```

Or compare the checksum with the `.sha256` file attached to the release:

```bash
shasum -a 256 ClockGuard-x.y.z.dmg
```

### Option 2: Build from source

Needs the Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/<your-username>/ClockGuard.git
cd ClockGuard
./install.sh
```

This builds the app, copies it to `~/Applications` and starts it. To only build the release DMG, run `./build.sh 1.0.1`; the output goes into `build/`.

### Allow Accessibility (needed to block screen locking)

Turn on **ClockGuard** in **System Settings → Privacy & Security → Accessibility**. Until you do, the menu shows **⚠️ Lock blocking off**. Logout and shutdown blocking work without this permission.

## Settings

**From the menu bar:** choose **Set clock-in site or app (optional)…**. Enter a URL or choose an app, or leave it empty.

**In code:** edit the top of [`ClockGuard.swift`](ClockGuard.swift), then run `./install.sh` again.

```swift
let workdays: Set<Int> = [2, 3, 4, 5, 6]   // 1=Sun 2=Mon … 7=Sat
let clockOutStartHour = 17                  // reminders start at 5 PM
let clockInRepeatMinutes = 15
let clockOutRepeatMinutes = 10
```

## Uninstall

```bash
./uninstall.sh
```

Then remove ClockGuard from **System Settings → General → Login Items** and from **Accessibility**, if it's still listed.

## Limitations

macOS doesn't let any app block closing the lid, the Touch ID or power button, or auto-lock when idle. ClockGuard speaks a warning in those cases instead. Lock Screen menu detection matches the English title "Lock Screen".

## How it works

- `applicationShouldTerminate` cancels the quit request macOS sends to every app at logout, restart and shutdown. ClockGuard has to be a regular app with a **Dock icon** for this to work: macOS asks background-only (menu bar only) apps to quit only after the logout has already been decided, so they can't stop it.
- A `CGEventTap` catches Ctrl+Cmd+Q, and clicks on the "Lock Screen" menu item found through the Accessibility API.
- State is stored per day in `UserDefaults` (`dev.local.clockguard`). Nothing leaves your Mac.

## Security & privacy

ClockGuard needs Accessibility permission, which is powerful. [SECURITY.md](SECURITY.md) explains exactly what it does with it and how to report a vulnerability.

## Contributing

Contributions are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md) and the [Code of Conduct](CODE_OF_CONDUCT.md). Changes are listed in the [CHANGELOG](CHANGELOG.md).

## License

[MIT](LICENSE) © 2026 Yagnik Kantariya
