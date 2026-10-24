import AppKit
import ApplicationServices

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let deck = DeckController()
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

        let status: String
        if tap.isRunning { status = EventTap.tapToToggle ? "Tap or hold Control to show the deck" : "Hold Control to show the deck" }
        else if !ax { status = "Waiting for Accessibility permission" }
        else { status = "Event tap unavailable" }
        menu.addItem(disabled(status))
        if deviceCount == 0 { menu.addItem(disabled("No trackpad found")) }
        menu.addItem(.separator())

        menu.addItem(deviceMenu("Microphone", input: true))
        menu.addItem(deviceMenu("Output", input: false))
        menu.addItem(.separator())

        menu.addItem(item("\(ax ? "✓" : "✗") Accessibility…", #selector(openAccessibility)))
        menu.addItem(item("Setup…", #selector(showSetup)))
        menu.addItem(.separator())

        let toggle = item("Tap Control to Toggle Deck", #selector(toggleTapToToggle))
        toggle.state = EventTap.tapToToggle ? .on : .off
        menu.addItem(toggle)

        let login = item("Open at Login", #selector(toggleLogin))
        login.state = LaunchAtLogin.isEnabled ? .on : .off
        login.isEnabled = LaunchAtLogin.isInstalledCopy
        menu.addItem(login)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit TouchDeck", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    /// Submenu listing every device in one direction, current one checked.
    private func deviceMenu(_ title: String, input: Bool) -> NSMenuItem {
        let current = AudioDevice.current(input: input)
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for d in AudioDevice.all(input: input, includeVirtual: true) {
            let i = item(d.name, #selector(selectDevice(_:)))
            i.state = d == current ? .on : .off
            i.representedObject = (d, input)
            sub.addItem(i)
        }
        if sub.items.isEmpty { sub.addItem(disabled("No devices")) }
        parent.submenu = sub
        return parent
    }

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
