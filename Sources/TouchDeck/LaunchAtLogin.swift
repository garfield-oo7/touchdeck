import Foundation
import ServiceManagement

/// "Open TouchDeck at login" via SMAppService (System Settings → General → Login Items).
enum LaunchAtLogin {
    private static let configuredKey = "launchAtLoginConfigured"

    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    /// Only the installed copy should register, not a build/ or `swift run` copy.
    static var isInstalledCopy: Bool {
        let path = Bundle.main.bundlePath
        return Bundle.main.bundleIdentifier != nil &&
            (path.hasPrefix(NSHomeDirectory() + "/Applications/") || path.hasPrefix("/Applications/"))
    }

    /// Turns it on once, on the first launch of the installed app. After that it's the
    /// user's setting and is never changed behind their back.
    static func enableOnFirstLaunch() {
        guard isInstalledCopy, !UserDefaults.standard.bool(forKey: configuredKey) else { return }
        UserDefaults.standard.set(true, forKey: configuredKey)
        set(true)
    }

    static func set(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            Log.app.error("login item \(enabled ? "register" : "unregister", privacy: .public) failed: \(error, privacy: .public)")
        }
        Log.app.notice("login item status: \(String(describing: SMAppService.mainApp.status), privacy: .public)")
    }
}
