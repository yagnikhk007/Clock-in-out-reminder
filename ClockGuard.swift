// ClockGuard — reminds you to clock in, and blocks logout/shutdown until you clock out.
import Cocoa
import ServiceManagement
import UniformTypeIdentifiers

let defaults = UserDefaults.standard

// ── Schedule (changed from the menu: "Schedule & reminders…"; these are the defaults) ──
let defaultWorkdays: Set<Int> = [2, 3, 4, 5, 6]   // 1=Sun 2=Mon … 7=Sat  (Mon–Fri)
let defaultClockOutHour = 17                       // clock-out reminders start at 5:00 PM
let defaultClockInRepeat = 15                      // nag again if you dismiss clock-in
let defaultClockOutRepeat = 10                     // nag again after the hour until clocked out
func savedInt(_ key: String, _ fallback: Int) -> Int { defaults.object(forKey: key) as? Int ?? fallback }
var workdays: Set<Int> { (defaults.array(forKey: "workdays") as? [Int]).map(Set.init) ?? defaultWorkdays }
var clockOutStartHour: Int { min(23, max(0, savedInt("clockOutHour", defaultClockOutHour))) }
var clockInRepeatMinutes: Int { max(1, savedInt("clockInRepeat", defaultClockInRepeat)) }
var clockOutRepeatMinutes: Int { max(1, savedInt("clockOutRepeat", defaultClockOutRepeat)) }
func today() -> String {
    let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; return f.string(from: Date())
}
func isToday(_ key: String) -> Bool { defaults.string(forKey: key) == today() }
func markToday(_ key: String) { defaults.set(today(), forKey: key) }
func timeNow() -> String {
    let f = DateFormatter(); f.dateFormat = "h:mm a"; return f.string(from: Date())
}

var clockedIn: Bool { isToday("clockIn") }
var clockedOut: Bool { isToday("clockOut") }
var skipped: Bool { isToday("skip") }
var isWorkday: Bool { workdays.contains(Calendar.current.component(.weekday, from: Date())) }
var afterClockOutHour: Bool { Calendar.current.component(.hour, from: Date()) >= clockOutStartHour }
var active: Bool { isWorkday && !skipped }

// ── Where you clock in: a website or an app (chosen in Settings) ──
var targetIsApp: Bool { defaults.string(forKey: "targetType") == "app" }
var targetURLString: String { defaults.string(forKey: "targetURL") ?? "" }
var targetAppPath: String? { defaults.string(forKey: "targetApp") }
// Optional: empty means "not set" — no Open button is shown anywhere.
var hasTarget: Bool { targetIsApp ? targetAppPath != nil : URL(string: targetURLString)?.host != nil }
var targetName: String {
    guard hasTarget else { return "" }
    if targetIsApp, let p = targetAppPath { return URL(fileURLWithPath: p).deletingPathExtension().lastPathComponent }
    return URL(string: targetURLString)?.host ?? ""
}
var openButton: String { "Open \(targetName)" }
var whereText: String { hasTarget ? " in \(targetName)" : "" }
func openTarget() {
    if targetIsApp, let p = targetAppPath {
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: p), configuration: .init())
    } else if let u = URL(string: targetURLString) {
        NSWorkspace.shared.open(u)
    }
}

class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem!
    var alertShowing = false
    var allowQuit = false
    var lastClockInNag = Date.distantPast
    var lastClockOutNag = Date.distantPast

    func applicationDidFinishLaunching(_ n: Notification) {
        registerLoginItem()
        setupMainMenu()
        setupMenu()

        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        ws.addObserver(self, selector: #selector(goingAway), name: NSWorkspace.willSleepNotification, object: nil)
        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(self, selector: #selector(didUnlock), name: .init("com.apple.screenIsUnlocked"), object: nil)
        dnc.addObserver(self, selector: #selector(goingAway), name: .init("com.apple.screenIsLocked"), object: nil)

        startLockKeyTap()
        Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.tick() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            if !defaults.bool(forKey: "setupShown") {                               // first run, optional
                defaults.set(true, forKey: "setupShown"); self.openSettings()
            }
            self.check(force: true)
        }
    }

    // ── Settings: choose website or app ──
    @objc func openSettings() {
        alertShowing = true
        defer { alertShowing = false; refreshMenu() }
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = "Where do you clock in?"
        a.informativeText = "Optional. Enter your clock-in website or choose an app, and ClockGuard will show an \"Open\" button for it. Leave it empty if you don't need one.\n\nNow: " +
            (hasTarget ? (targetIsApp ? "\(targetName) (app)" : targetURLString) : "nothing set")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 340, height: 24))
        field.placeholderString = "https://your-company.com/attendance"
        field.stringValue = targetIsApp ? "" : targetURLString
        a.accessoryView = field
        a.addButton(withTitle: "Save")
        a.addButton(withTitle: "Choose an app…")
        a.addButton(withTitle: "Cancel")
        a.window.level = .floating
        a.window.initialFirstResponder = field

        switch a.runModal() {
        case .alertFirstButtonReturn:
            var s = field.stringValue.trimmingCharacters(in: .whitespaces)
            if s.isEmpty {   // empty is fine: clear the target
                ["targetType", "targetURL", "targetApp"].forEach { defaults.removeObject(forKey: $0) }
                return
            }
            if !s.contains("://") { s = "https://" + s }
            guard URL(string: s)?.host != nil else { return }
            defaults.set("url", forKey: "targetType"); defaults.set(s, forKey: "targetURL")
        case .alertSecondButtonReturn:
            let p = NSOpenPanel()
            p.title = "Choose the app you use to clock in"
            p.allowedContentTypes = [.application]
            p.directoryURL = URL(fileURLWithPath: "/Applications")
            p.level = .floating
            if p.runModal() == .OK, let url = p.url {
                defaults.set("app", forKey: "targetType"); defaults.set(url.path, forKey: "targetApp")
            }
        default: break
        }
    }

    // ── Settings: workdays, clock-out time, reminder intervals ──
    @objc func openSchedule() {
        alertShowing = true
        defer { alertShowing = false; refreshMenu() }
        NSApp.activate(ignoringOtherApps: true)

        let order: [(String, Int)] = [("Mon", 2), ("Tue", 3), ("Wed", 4), ("Thu", 5), ("Fri", 6), ("Sat", 7), ("Sun", 1)]
        let dayBoxes = order.map { name, wd -> NSButton in
            let b = NSButton(checkboxWithTitle: name, target: nil, action: nil)
            b.state = workdays.contains(wd) ? .on : .off
            return b
        }
        let days = NSStackView(views: dayBoxes); days.orientation = .horizontal; days.spacing = 10

        func popup(_ values: [Int], current: Int, title: (Int) -> String) -> NSPopUpButton {
            let p = NSPopUpButton(frame: .zero, pullsDown: false)
            let all = Array(Set(values + [current])).sorted()
            all.forEach { p.addItem(withTitle: title($0)); p.lastItem?.tag = $0 }
            p.selectItem(withTag: current)
            return p
        }
        func hourTitle(_ h: Int) -> String {
            var c = DateComponents(); c.hour = h; c.minute = 0
            let f = DateFormatter(); f.dateFormat = "h:mm a"
            return f.string(from: Calendar.current.date(from: c) ?? Date())
        }
        let hour = popup(Array(12...23), current: clockOutStartHour, title: hourTitle)
        let inEvery = popup([5, 10, 15, 20, 30, 45, 60], current: clockInRepeatMinutes) { "\($0) min" }
        let outEvery = popup([5, 10, 15, 20, 30, 45, 60], current: clockOutRepeatMinutes) { "\($0) min" }
        func row(_ label: String, _ control: NSView) -> NSStackView {
            let l = NSTextField(labelWithString: label)
            l.widthAnchor.constraint(equalToConstant: 200).isActive = true
            let r = NSStackView(views: [l, control]); r.orientation = .horizontal; r.spacing = 8; return r
        }
        let box = NSStackView(views: [NSTextField(labelWithString: "Work days"), days,
                                      row("Clock-out reminders start at", hour),
                                      row("Repeat clock-in reminder every", inEvery),
                                      row("Repeat clock-out reminder every", outEvery)])
        box.orientation = .vertical; box.alignment = .leading; box.spacing = 10
        box.frame = NSRect(origin: .zero, size: box.fittingSize)

        let a = NSAlert()
        a.messageText = "Schedule & reminders"
        a.informativeText = "ClockGuard only reminds and blocks on the days you pick."
        a.accessoryView = box
        a.addButton(withTitle: "Save")
        a.addButton(withTitle: "Reset to defaults")
        a.addButton(withTitle: "Cancel")
        a.window.level = .floating

        switch a.runModal() {
        case .alertFirstButtonReturn:
            let picked = zip(order, dayBoxes).filter { $0.1.state == .on }.map { $0.0.1 }
            guard !picked.isEmpty else { return }   // at least one work day, otherwise keep the old schedule
            defaults.set(picked.sorted(), forKey: "workdays")
            defaults.set(hour.selectedTag(), forKey: "clockOutHour")
            defaults.set(inEvery.selectedTag(), forKey: "clockInRepeat")
            defaults.set(outEvery.selectedTag(), forKey: "clockOutRepeat")
        case .alertSecondButtonReturn:
            ["workdays", "clockOutHour", "clockInRepeat", "clockOutRepeat"].forEach { defaults.removeObject(forKey: $0) }
        default: break
        }
    }

    // Clicking the Dock icon opens the same menu as the menu bar icon.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        statusItem.button?.performClick(nil)
        return false
    }
    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let m = NSMenu()
        if hasTarget { m.addItem(withTitle: openButton, action: #selector(openPunch), keyEquivalent: "").target = self }
        if !clockedIn { m.addItem(withTitle: "I have clocked in", action: #selector(confirmClockIn), keyEquivalent: "").target = self }
        if !clockedOut { m.addItem(withTitle: "I have clocked out", action: #selector(confirmClockOut), keyEquivalent: "").target = self }
        return m
    }
    // Minimal app menu (regular apps show one when frontmost).
    func setupMainMenu() {
        let main = NSMenu(), appItem = NSMenuItem(), appMenu = NSMenu()
        appMenu.addItem(withTitle: "Change clock-in site or app…", action: #selector(openSettings), keyEquivalent: ",").target = self
        appMenu.addItem(withTitle: "Schedule & reminders…", action: #selector(openSchedule), keyEquivalent: "").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide ClockGuard", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: "Quit ClockGuard", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu; main.addItem(appItem)
        NSApp.mainMenu = main
    }

    func registerLoginItem() {
        if SMAppService.mainApp.status != .enabled { try? SMAppService.mainApp.register() }
    }

    // ── Periodic + event checks ──
    func tick() { refreshMenu(); check(force: false) }
    @objc func didWake() { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.check(force: true) } }
    @objc func didUnlock() { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.check(force: true) } }

    // Locking / closing the lid can't be blocked, so shout instead.
    @objc func goingAway() {
        guard active, afterClockOutHour, !clockedOut else { return }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/say")
        p.arguments = ["Wait! You have not clocked out yet."]
        try? p.run()
    }

    func check(force: Bool) {
        refreshMenu()
        guard active, !alertShowing else { return }
        let now = Date()
        if !clockedIn && !clockedOut {
            if force || now.timeIntervalSince(lastClockInNag) >= Double(clockInRepeatMinutes * 60) {
                lastClockInNag = now; askClockIn()
            }
        } else if afterClockOutHour && !clockedOut {
            if force || now.timeIntervalSince(lastClockOutNag) >= Double(clockOutRepeatMinutes * 60) {
                lastClockOutNag = now; askClockOut()
            }
        }
    }

    // ── Dialogs ──
    func show(_ title: String, _ text: String, _ buttons: [String]) -> String {
        alertShowing = true
        defer { alertShowing = false; refreshMenu() }
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        a.alertStyle = .warning
        buttons.forEach { a.addButton(withTitle: $0) }
        a.window.level = .floating
        let i = a.runModal().rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
        return buttons.indices.contains(i) ? buttons[i] : ""
    }

    func askClockIn() {
        switch show("⏰ Clock in!", "You haven't clocked in today.\n\nClock in\(whereText), then tap \"I have clocked in\".",
                    ["I have clocked in"] + (hasTarget ? [openButton] : []) + ["Remind me later", "Skip today"]) {
        case "I have clocked in": confirmClockIn()
        case openButton: openTarget(); lastClockInNag = Date().addingTimeInterval(-Double(clockInRepeatMinutes * 60) + 120)
        case "Skip today": markToday("skip")
        default: break
        }
    }

    func askClockOut() {
        switch show("🏁 Clock out!", "It's \(timeNow()). Don't forget to clock out before you leave.",
                    ["I have clocked out"] + (hasTarget ? [openButton] : []) + ["Remind me later"]) {
        case "I have clocked out": confirmClockOut()
        case openButton: openTarget(); lastClockOutNag = Date().addingTimeInterval(-Double(clockOutRepeatMinutes * 60) + 120)
        default: break
        }
    }

    // ── Block the lock-screen shortcut (Ctrl+Cmd+Q) ──
    // Needs Accessibility permission. Apple-menu "Lock Screen", the lid, the Touch ID/power key and
    // auto-lock can't be intercepted by any app — those still get the spoken warning.
    var lockTap: CFMachPort?
    let syntheticMarker: Int64 = 0xC10C_6A4D

    func startLockKeyTap() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        guard AXIsProcessTrustedWithOptions(opts) else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 10) { self.startLockKeyTapRetry() }
            return
        }
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue)
                 | CGEventMask(1 << CGEventType.leftMouseDown.rawValue)
                 | CGEventMask(1 << CGEventType.leftMouseUp.rawValue)
        let me = Unmanaged.passUnretained(self).toOpaque()
        lockTap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                    eventsOfInterest: mask, callback: { _, type, event, ref in
            let d = Unmanaged<AppDelegate>.fromOpaque(ref!).takeUnretainedValue()
            return d.handleKey(type: type, event: event)
        }, userInfo: me)
        guard let tap = lockTap else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        refreshMenu()
    }

    func startLockKeyTapRetry() {
        if AXIsProcessTrusted() { startLockKeyTap() }
        else { DispatchQueue.main.asyncAfter(deadline: .now() + 10) { self.startLockKeyTapRetry() } }
    }

    func handleKey(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let t = lockTap { CGEvent.tapEnable(tap: t, enable: true) }
            return Unmanaged.passUnretained(event)
        }
        if type == .leftMouseDown || type == .leftMouseUp {
            return handleClick(type: type, event: event)
        }
        let isQ = event.getIntegerValueField(.keyboardEventKeycode) == 12
        let f = event.flags
        let isLockCombo = isQ && f.contains(.maskControl) && f.contains(.maskCommand)
        let ours = event.getIntegerValueField(.eventSourceUserData) == syntheticMarker
        guard isLockCombo, !ours, active, !clockedOut else { return Unmanaged.passUnretained(event) }
        DispatchQueue.main.async { self.askBeforeLock() }
        return nil   // swallow — screen does not lock
    }

    // Apple menu → "Lock Screen": look at what's under the mouse; if it's that menu item, eat the click.
    var swallowNextMouseUp = false
    let systemWide = AXUIElementCreateSystemWide()

    func handleClick(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .leftMouseUp {
            if swallowNextMouseUp {
                swallowNextMouseUp = false
                DispatchQueue.main.async {
                    self.pressKey(53)   // Escape — close the open Apple menu
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { self.askBeforeLock() }
                }
                return nil
            }
            return Unmanaged.passUnretained(event)
        }
        guard active, !clockedOut, isLockScreenMenuItem(at: event.location) else {
            return Unmanaged.passUnretained(event)
        }
        swallowNextMouseUp = true
        return nil
    }

    func isLockScreenMenuItem(at p: CGPoint) -> Bool {
        var el: AXUIElement?
        guard AXUIElementCopyElementAtPosition(systemWide, Float(p.x), Float(p.y), &el) == .success, let el else { return false }
        var role: CFTypeRef?, title: CFTypeRef?
        AXUIElementCopyAttributeValue(el, kAXRoleAttribute as CFString, &role)
        AXUIElementCopyAttributeValue(el, kAXTitleAttribute as CFString, &title)
        return (role as? String) == (kAXMenuItemRole as String) && (title as? String) == "Lock Screen"
    }

    func pressKey(_ code: CGKeyCode) {
        let src = CGEventSource(stateID: .hidSystemState)
        src?.userData = syntheticMarker
        for down in [true, false] { CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: down)?.post(tap: .cghidEventTap) }
    }

    func askBeforeLock() {
        guard !alertShowing else { return }
        var buttons = ["I have clocked out"] + (hasTarget ? [openButton] : []) + ["Skip today"]
        if !afterClockOutHour { buttons.append("Not leaving yet") }
        buttons.append("Cancel")
        switch show("✋ Clock out before locking",
                    "You haven't clocked out today.\n\nClock out\(whereText), then tap \"I have clocked out\" and the screen will lock.",
                    buttons) {
        case "I have clocked out": confirmClockOut(); lockNow()
        case "Skip today": markToday("skip"); lockNow()
        case "Not leaving yet": lockNow()
        case openButton: openTarget()
        default: break
        }
    }

    func lockNow() {
        // Re-send Ctrl+Cmd+Q, tagged so our own tap lets it through.
        let src = CGEventSource(stateID: .hidSystemState)
        src?.userData = syntheticMarker
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: src, virtualKey: 12, keyDown: down)
            e?.flags = [.maskControl, .maskCommand]
            e?.post(tap: .cghidEventTap)
        }
    }

    // ── Block logout / restart / shutdown ──
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if allowQuit || !active || clockedOut { return .terminateNow }
        var buttons = ["I have clocked out"] + (hasTarget ? [openButton] : []) + ["Skip today"]
        if !afterClockOutHour { buttons.append("Not leaving yet") }
        buttons.append("Cancel")
        switch show("✋ Stop! Clock out first",
                     "You're logging out / shutting down, but you haven't clocked out today.\n\nClock out\(whereText), then tap \"I have clocked out\".",
                     buttons) {
        case "I have clocked out": confirmClockOut(); return .terminateNow
        case "Skip today": markToday("skip"); return .terminateNow
        case "Not leaving yet": return .terminateNow   // mid-day restart, don't mark anything
        case openButton: openTarget(); return .terminateCancel
        default: return .terminateCancel
        }
    }

    // ── Menu bar ──
    func setupMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        refreshMenu()
    }

    func refreshMenu() {
        guard let statusItem else { return }
        // Clock symbol + coloured badge for today's state
        let (symbol, color, tip): (String, NSColor, String) =
            !active                       ? ("clock", .secondaryLabelColor, "ClockGuard — off today") :
            clockedOut                    ? ("clock.badge.checkmark", .systemGreen, "ClockGuard — clocked out") :
            clockedIn && afterClockOutHour ? ("clock.badge.exclamationmark", .systemOrange, "ClockGuard — time to clock out") :
            clockedIn                     ? ("clock.badge", .systemGreen, "ClockGuard — clocked in") :
                                            ("clock.badge.xmark", .systemRed, "ClockGuard — not clocked in")
        let cfg = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
            .applying(.init(paletteColors: [color, .labelColor]))
        statusItem.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: tip)?.withSymbolConfiguration(cfg)
        statusItem.button?.title = ""
        statusItem.button?.toolTip = tip

        let m = NSMenu()
        func add(_ t: String, _ s: Selector?) { let i = NSMenuItem(title: t, action: s, keyEquivalent: ""); i.target = self; i.isEnabled = s != nil; m.addItem(i) }
        add("Clocked in: " + (defaults.string(forKey: "clockInTime").flatMap { clockedIn ? $0 : nil } ?? "—"), nil)
        add("Clocked out: " + (defaults.string(forKey: "clockOutTime").flatMap { clockedOut ? $0 : nil } ?? "—"), nil)
        if skipped { add("Skipped today", nil) }
        if lockTap == nil { add("⚠️ Lock blocking off — allow in Accessibility", #selector(openAXSettings)) }
        m.addItem(.separator())
        if hasTarget { add(openButton, #selector(openPunch)) }
        add("I have clocked in", clockedIn ? nil : #selector(confirmClockIn))
        add("I have clocked out", clockedOut ? nil : #selector(confirmClockOut))
        m.addItem(.separator())
        add(skipped ? "Un-skip today" : "Skip today (day off)", #selector(toggleSkip))
        add("Reset today", #selector(resetToday))
        m.addItem(.separator())
        add("Clock in via: " + (hasTarget ? targetName : "not set"), nil)
        add(hasTarget ? "Change clock-in site or app…" : "Set clock-in site or app (optional)…", #selector(openSettings))
        add("Schedule & reminders…", #selector(openSchedule))
        m.addItem(.separator())
        add("Quit ClockGuard", #selector(quitApp))
        statusItem.menu = m
    }

    @objc func openAXSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
    @objc func openPunch() { openTarget() }
    @objc func confirmClockIn() { markToday("clockIn"); defaults.set(timeNow(), forKey: "clockInTime"); refreshMenu() }
    @objc func confirmClockOut() { markToday("clockOut"); defaults.set(timeNow(), forKey: "clockOutTime"); refreshMenu() }
    @objc func toggleSkip() { if skipped { defaults.removeObject(forKey: "skip") } else { markToday("skip") }; refreshMenu() }
    @objc func resetToday() { ["clockIn", "clockOut", "skip"].forEach { defaults.removeObject(forKey: $0) }; refreshMenu() }
    @objc func quitApp() { allowQuit = true; NSApp.terminate(nil) }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
// Must be a regular (Dock) app: macOS only lets regular apps cancel logout/shutdown.
// Background-only (LSUIElement/.accessory) apps are asked to quit after the logout is already decided.
app.setActivationPolicy(.regular)
app.run()
