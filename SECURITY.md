# Security Policy

## Supported versions

Only the latest release gets security fixes.

| Version | Supported |
|---------|-----------|
| 1.x     | ✅        |

## Reporting a vulnerability

**Please don't open a public issue for security problems.**

Report them privately through GitHub's **[private vulnerability reporting](../../security/advisories/new)**: go to the **Security** tab of this repository and choose **Report a vulnerability**.

Please include:
- what the problem is and what an attacker could do with it
- steps to reproduce
- your macOS version and ClockGuard version

You should get a reply within 7 days. Once a fix is released, we're happy to credit you unless you'd rather stay anonymous.

## What ClockGuard can access

ClockGuard asks for powerful permissions, so here is exactly what it does with them:

| Permission | Why it's needed | What it does |
|---|---|---|
| **Accessibility** (input monitoring through `CGEventTap`) | To stop the screen from locking | It looks at every key press and left click, but **only acts on Ctrl+Cmd+Q and clicks on the "Lock Screen" menu item**. Nothing is recorded, stored or sent anywhere. |
| **Login Item** (`SMAppService`) | To start when you log in | Adds itself to System Settings → General → Login Items. You can remove it there at any time. |
| **Quit requests** (`applicationShouldTerminate`) | To block logout, restart and shutdown | Cancels the quit request macOS sends at logout until you confirm. A force restart (holding the power button) still works. |

### Privacy

- **No network access.** ClockGuard never connects to the internet. The optional "Open" button just asks macOS to open the website or app you chose.
- **No data collection or telemetry.**
- **Local state only:** clock-in and clock-out dates and times, and your chosen website or app, are stored in `~/Library/Preferences/dev.local.clockguard.plist`.

### Code signing

Release builds are **built by GitHub Actions** from the tagged source code, with a signed **build provenance attestation** and a SHA-256 checksum. Anyone can confirm a download matches the source:

```bash
gh attestation verify ClockGuard-x.y.z.dmg --repo <your-username>/ClockGuard
```

The app itself is **ad-hoc signed, not notarized by Apple**. macOS will warn you the first time you open the app. If you'd rather not trust a prebuilt binary, build it yourself from source with `./install.sh`. The whole app is one Swift file you can read in a few minutes.
