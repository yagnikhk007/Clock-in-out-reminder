# Contributing to ClockGuard

Thanks for helping! ClockGuard is meant to stay **tiny and simple**: one Swift file, no dependencies, no network access.

New here, or an AI assistant? Read [AGENTS.md](AGENTS.md) first. It explains the architecture and the macOS quirks that shaped it.

## Getting started

```bash
git clone https://github.com/<your-username>/ClockGuard.git
cd ClockGuard
./install.sh        # build, install to ~/Applications, run
```

- `./build.sh [version]` builds a universal `build/ClockGuard.app` and a drag-to-Applications `.dmg` for releases.
- `./uninstall.sh` removes the app.

You need macOS 13 or later and the Xcode Command Line Tools (`xcode-select --install`). You don't need the Xcode app.

## Testing your change

There are no automated tests, because most of the behaviour is macOS system events. Before opening a PR, check by hand whatever your change touches:

- [ ] Clock-in popup appears on launch or unlock when you haven't clocked in
- [ ] Logout is blocked when you haven't clocked out. To test without logging out: `osascript -e 'tell application "ClockGuard" to quit'`
- [ ] Ctrl+Cmd+Q and  → Lock Screen are blocked (needs Accessibility)
- [ ] The menu bar icon matches the state
- [ ] Settings work with a website, an app, and nothing set
- [ ] Schedule & reminders saves, resets to defaults, and changes when reminders appear

Use **Reset today** in the menu to start over while testing.

## Guidelines

- Keep everything in `ClockGuard.swift` unless there's a strong reason not to.
- No third-party dependencies and no network calls. See [SECURITY.md](SECURITY.md).
- Match the existing style: small functions, and comments that explain *why*.
- One feature or fix per pull request. Add a line to [CHANGELOG.md](CHANGELOG.md) under **Unreleased**.

## Making a release (maintainers)

1. Move the **Unreleased** entries in `CHANGELOG.md` under a new `## [x.y.z] - YYYY-MM-DD` heading.
2. Commit, then tag and push:
   ```bash
   git tag v1.1.0
   git push origin main v1.1.0
   ```
3. The **Release** workflow (`.github/workflows/release.yml`) builds the app, attests it, and publishes a GitHub Release with the DMG, its checksum, and the changelog notes.

## Reporting bugs and ideas

Open an [issue](../../issues/new/choose) using one of the templates. For security problems, follow [SECURITY.md](SECURITY.md) instead.

By contributing, you agree that your contributions are licensed under the [MIT License](LICENSE) and that you'll follow our [Code of Conduct](CODE_OF_CONDUCT.md).
