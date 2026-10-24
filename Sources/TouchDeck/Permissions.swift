import AppKit
import ApplicationServices
import CoreGraphics
import Observation

/// Accessibility (the active event tap and posting keys) and Input Monitoring (reading
/// key events). MultitouchSupport needs neither: touches arrive without them.
@Observable
final class Permissions {
    private(set) var accessibility = AXIsProcessTrusted()
    private(set) var inputMonitoring = CGPreflightListenEventAccess()

    var allGranted: Bool { accessibility && inputMonitoring }

    /// Neither permission has a change notification; callers poll this.
    func refresh() {
        let ax = AXIsProcessTrusted()
        if ax != accessibility { accessibility = ax }
        let im = CGPreflightListenEventAccess()
        if im != inputMonitoring { inputMonitoring = im }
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

    func requestInputMonitoring() {
        if UserDefaults.standard.bool(forKey: "askedForInputMonitoring") {
            open(.inputMonitoring)
        } else {
            UserDefaults.standard.set(true, forKey: "askedForInputMonitoring")
            CGRequestListenEventAccess()
        }
    }

    /// Shows the system prompts on the very first launch only.
    func requestMissingOnce() {
        if !accessibility, !UserDefaults.standard.bool(forKey: "askedForAccessibility") { requestAccessibility() }
        if !inputMonitoring, !UserDefaults.standard.bool(forKey: "askedForInputMonitoring") { requestInputMonitoring() }
    }

    enum Pane: String {
        case accessibility = "Privacy_Accessibility"
        case inputMonitoring = "Privacy_ListenEvent"
    }

    func open(_ pane: Pane) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane.rawValue)")!)
    }
}
