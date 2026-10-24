import AppKit
import ApplicationServices

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let deck = DeckController()
    private let tap = EventTap()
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

        tap.onShow = { [weak self] in self?.deck.show() }
        tap.onHide = { [weak self] in self?.deck.hide() }

        deviceCount = Multitouch.shared.start()
        NSLog("touchdeck: \(deviceCount) multitouch device(s)")

        requestPermissions()
        if !startTap() {
            NSLog("touchdeck: waiting for Accessibility permission to create the event tap")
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

    private func requestPermissions() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        if !AXIsProcessTrustedWithOptions(opts) { NSLog("touchdeck: Accessibility not granted, prompted") }
        if !CGPreflightListenEventAccess() {
            NSLog("touchdeck: Input Monitoring not granted, prompting")
            CGRequestListenEventAccess()
        }
    }

    private func startTap() -> Bool {
        let ok = tap.start()
        if ok { NSLog("touchdeck: event tap running") }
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
        let listen = CGPreflightListenEventAccess()

        let status: String
        if tap.isRunning { status = "Hold Control to show the deck" }
        else if !ax { status = "Waiting for Accessibility permission" }
        else { status = "Event tap unavailable" }
        menu.addItem(disabled(status))
        if deviceCount == 0 { menu.addItem(disabled("No trackpad found")) }
        menu.addItem(.separator())

        menu.addItem(deviceMenu("Microphone", input: true))
        menu.addItem(deviceMenu("Output", input: false))
        menu.addItem(.separator())

        menu.addItem(item("\(ax ? "✓" : "✗") Accessibility…", #selector(openAccessibility)))
        menu.addItem(item("\(listen ? "✓" : "✗") Input Monitoring…", #selector(openInputMonitoring)))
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

    @objc private func openAccessibility() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    }

    @objc private func openInputMonitoring() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")
    }

    private func open(_ url: String) {
        if let u = URL(string: url) { NSWorkspace.shared.open(u) }
    }
}
