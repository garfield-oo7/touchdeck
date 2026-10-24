import AppKit
import TouchDeckCore

/// Listens to Murmur (the dictation app) for the microphone it records from.
///
/// Murmur posts the distributed notification "io.github.garfield-oo7.Murmur.status"
/// whenever its mic or state changes, and replies to "….requestStatus". No permissions
/// are involved. `status` is nil while Murmur isn't running or hasn't answered yet.
final class MurmurLink {
    static let bundleID = "io.github.garfield-oo7.Murmur"
    static let statusName = Notification.Name("io.github.garfield-oo7.Murmur.status")
    static let requestName = Notification.Name("io.github.garfield-oo7.Murmur.requestStatus")

    private(set) var status: MurmurStatus?
    /// Called on the main thread when `status` changes.
    var onChange: () -> Void = {}

    func start() {
        // TouchDeck is never the active app, so ask for immediate delivery; otherwise
        // notifications would wait until it's activated.
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(received(_:)), name: Self.statusName, object: nil,
            suspensionBehavior: .deliverImmediately)

        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(appLaunched(_:)),
                              name: NSWorkspace.didLaunchApplicationNotification, object: nil)
        workspace.addObserver(self, selector: #selector(appTerminated(_:)),
                              name: NSWorkspace.didTerminateApplicationNotification, object: nil)

        if isMurmurRunning { requestStatus() }
    }

    var isMurmurRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID).isEmpty
    }

    func requestStatus() {
        DistributedNotificationCenter.default()
            .postNotificationName(Self.requestName, object: nil, userInfo: nil, deliverImmediately: true)
    }

    @objc private func received(_ note: Notification) {
        guard let new = MurmurStatus(userInfo: note.userInfo) else {
            Log.app.error("ignored a Murmur status without microphone fields")
            return
        }
        update(new)
    }

    @objc private func appLaunched(_ note: Notification) {
        guard isMurmur(note) else { return }
        // Murmur announces itself once it's set up; ask again in case that was missed.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.requestStatus() }
    }

    @objc private func appTerminated(_ note: Notification) {
        guard isMurmur(note) else { return }
        update(nil)
    }

    private func isMurmur(_ note: Notification) -> Bool {
        (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier == Self.bundleID
    }

    private func update(_ new: MurmurStatus?) {
        guard new != status else { return }
        status = new
        if let new {
            Log.audio.notice("Murmur: \(new.state?.rawValue ?? "?", privacy: .public), mic \(new.microphoneName, privacy: .public) [\(new.microphoneUID, privacy: .public)], setting \(new.microphoneSetting, privacy: .public)")
        } else {
            Log.audio.notice("Murmur quit; mic slider follows the system input")
        }
        onChange()
    }
}
