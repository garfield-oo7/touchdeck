import AppKit
import ApplicationServices
import Observation

/// Accessibility is the only permission: it covers the active event tap (including key
/// events; TCC answers Input Monitoring checks from the Accessibility grant, so the app
/// never gets its own Input Monitoring row) and posting keys. MultitouchSupport needs
/// nothing: touches arrive without it.
@Observable
final class Permissions {
    private(set) var accessibility = AXIsProcessTrusted()

    var allGranted: Bool { accessibility }

    /// There is no change notification; callers poll this.
    func refresh() {
        let ax = AXIsProcessTrusted()
        if ax != accessibility { accessibility = ax }
    }

    /// The first request shows the system alert and adds TouchDeck to the list. After
    /// that the alert would just stack on top of Settings, so open Settings directly.
    func requestAccessibility() {
        if UserDefaults.standard.bool(forKey: "askedForAccessibility") {
            open(.accessibility)
        } else {
            UserDefaults.standard.set(true, forKey: "askedForAccessibility")
            _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        }
    }

    /// Shows the system prompt on the very first launch only.
    func requestMissingOnce() {
        if !accessibility, !UserDefaults.standard.bool(forKey: "askedForAccessibility") { requestAccessibility() }
    }

    enum Pane: String {
        case accessibility = "Privacy_Accessibility"
    }

    func open(_ pane: Pane) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane.rawValue)")!)
    }
}
