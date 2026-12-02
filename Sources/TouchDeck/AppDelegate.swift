import AppKit
import ApplicationServices
import TouchDeckCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let murmur = MurmurLink()
    private let t3 = T3Link()
    private lazy var deck = DeckController(murmur: murmur, t3: t3)
    private let tap = EventTap()
    private let permissions = Permissions()
    private lazy var setup = SetupWindowController(permissions: permissions) { [weak self] in self?.tap.isRunning ?? false }
    private var statusItem: NSStatusItem!
    private var retryTimer: Timer?
    private var deviceCount = 0

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Info.plist sets LSUIElement, but `swift run` has no bundle; do it in code too.
        NSApp.setActivationPolicy(.accessory)

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        tap.onShow = { [weak self] latched in self?.deck.show(latched: latched) }
        tap.onHide = { [weak self] in self?.deck.hide() }

        murmur.onChange = { [weak self] in self?.deck.murmurChanged() }
        t3.onChange = { [weak self] in self?.deck.t3Changed() }
        deck.onRequestClose = { [weak self] in self?.tap.dismiss() }
        _ = deck
        murmur.start()
        t3.start()
        closeDeckOnSleepAndWake()

        deviceCount = Multitouch.shared.start()
        Log.app.notice("\(self.deviceCount) multitouch device(s)")

        permissions.requestMissingOnce()
        if !permissions.allGranted { setup.show() }
        LaunchAtLogin.enableOnFirstLaunch()

        if !startTap() {
            Log.tap.notice("waiting for Accessibility permission to create the event tap")
            retryTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
                guard let self, self.startTap() else { return }
                self.retryTimer?.invalidate()
                self.retryTimer = nil
            }
        }
        updateIcon()
    }

    func applicationWillTerminate(_ notification: Notification) {
        deck.hide()
    }

    /// A deck left open across sleep or a screen lock can come back stuck: the guard
    /// thinks it's showing and the panel isn't. Close it on the way down and again on
    /// the way up, so the next trigger press starts fresh. The panel is rebuilt too: an old
    /// one stopped showing over full-screen apps after a wake.
    private func closeDeckOnSleepAndWake() {
        let center = NSWorkspace.shared.notificationCenter
        let names: [Notification.Name] = [
            NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification,
            NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification,
            NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification,
        ]
        for name in names {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                Log.app.notice("\(note.name.rawValue, privacy: .public): closing the deck")
                self?.tap.reset()
                self?.deck.hide()
                self?.deck.rebuildOverlay()
            }
        }
    }

    private func startTap() -> Bool {
        let ok = tap.start()
        if ok { Log.tap.notice("event tap running") }
        updateIcon()
        return ok
    }

    private func updateIcon() {
        let name = tap.isRunning ? "slider.vertical.3" : "exclamationmark.triangle"
        statusItem?.button?.image = NSImage(systemSymbolName: name, accessibilityDescription: "TouchDeck")
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let ax = AXIsProcessTrusted()

        let trigger = EventTap.triggerKey
        let status: String
        if tap.isRunning { status = EventTap.tapToToggle ? "Tap or hold \(trigger.name) to show the deck" : "Hold \(trigger.name) to show the deck" }
        else if !ax { status = "Waiting for Accessibility permission" }
        else { status = "Event tap unavailable" }
        menu.addItem(disabled(status))
        if deviceCount == 0 { menu.addItem(disabled("No trackpad found")) }
        menu.addItem(.separator())

        menu.addItem(item("Edit Dev Pad…", #selector(editDevPad)))
        menu.addItem(item("Open Pads Folder…", #selector(openPadsFolder)))
        menu.addItem(.separator())

        menu.addItem(deviceMenu("Microphone", input: true))
        menu.addItem(deviceMenu("Output", input: false))
        menu.addItem(.separator())

        menu.addItem(item("\(ax ? "✓" : "✗") Accessibility…", #selector(openAccessibility)))
        menu.addItem(item("Setup…", #selector(showSetup)))
        menu.addItem(.separator())

        menu.addItem(triggerMenu(trigger))
        let toggle = item("Tap \(trigger.name) to Toggle Deck", #selector(toggleTapToToggle))
        toggle.state = EventTap.tapToToggle ? .on : .off
        menu.addItem(toggle)

        let login = item("Open at Login", #selector(toggleLogin))
        login.state = LaunchAtLogin.isEnabled ? .on : .off
        login.isEnabled = LaunchAtLogin.isInstalledCopy
        menu.addItem(login)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit TouchDeck", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    /// Submenu listing every device in one direction, current one checked. The
    /// microphone menu also says which mic the slider controls.
    private func deviceMenu(_ title: String, input: Bool) -> NSMenuItem {
        let current = AudioDevice.current(input: input)
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let sub = NSMenu()
        if input {
            deck.mic.refresh()
            let target = deck.mic.target
            let name = target.device?.name ?? "none"
            sub.addItem(disabled(target.source == .murmur ? "Slider: \(name) (Murmur's mic)" : "Slider: \(name) (system input)"))
            if let status = murmur.status, target.source == .murmur, !status.followsSystemInput {
                sub.addItem(disabled("Murmur keeps its own mic; choosing below changes the system input"))
            }
            let reset = item("Reset Slider Mic to \(Int(defaultMicSensitivity * 100))%", #selector(resetMic))
            reset.isEnabled = target.device != nil
            sub.addItem(reset)
            sub.addItem(.separator())
            sub.addItem(disabled("System input"))
        }
        let devices = AudioDevice.all(input: input, includeSkipped: true)
        for d in devices {
            let i = item(d.name, #selector(selectDevice(_:)))
            i.state = d == current ? .on : .off
            i.representedObject = (d, input)
            sub.addItem(i)
        }
        if devices.isEmpty { sub.addItem(disabled("No devices")) }
        parent.submenu = sub
        return parent
    }

    /// Submenu of the keys that can open the deck, current one checked.
    private func triggerMenu(_ current: TriggerKey) -> NSMenuItem {
        let parent = NSMenuItem(title: "Trigger Key", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for key in TriggerKey.allCases {
            let i = item(key.name, #selector(selectTriggerKey(_:)))
            i.state = key == current ? .on : .off
            i.representedObject = key
            sub.addItem(i)
        }
        if let note = current.setupNote {
            sub.addItem(.separator())
            sub.addItem(disabled(note))
        }
        parent.submenu = sub
        return parent
    }

    @objc private func selectTriggerKey(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? TriggerKey else { return }
        tap.setTriggerKey(key)
    }

    @objc private func editDevPad() { deck.editDevPad() }

    @objc private func openPadsFolder() { deck.openPadsFolder() }

    @objc private func resetMic() { deck.resetMicSensitivity() }

    @objc private func selectDevice(_ sender: NSMenuItem) {
        guard let (device, input) = sender.representedObject as? (AudioDevice, Bool) else { return }
        _ = AudioDevice.makeDefault(device, input: input)
    }

    private func disabled(_ title: String) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        i.isEnabled = false
        return i
    }

    private func item(_ title: String, _ action: Selector) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: "")
        i.target = self
        return i
    }

    @objc private func openAccessibility() { permissions.open(.accessibility) }

    @objc private func showSetup() { setup.show() }

    @objc private func toggleTapToToggle() { tap.setTapToToggle(!EventTap.tapToToggle) }

    @objc private func toggleLogin() { LaunchAtLogin.set(!LaunchAtLogin.isEnabled) }
}
