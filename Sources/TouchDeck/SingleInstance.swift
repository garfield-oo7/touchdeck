import AppKit

/// Only one TouchDeck may run: two would both install event taps and both type keys.
enum SingleInstance {
    /// False if another copy is already running (this one should exit).
    static func claim() -> Bool {
        guard let id = Bundle.main.bundleIdentifier else { return true }   // bare binary (swift run)
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: id)
            .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
        guard let other = others.first else { return true }
        Log.app.notice("already running (pid \(other.processIdentifier)); exiting")
        return false
    }

    /// Quits and starts again once this process has gone, for when a permission change
    /// hasn't taken effect in the running process.
    static func relaunch() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "sleep 1; /usr/bin/open \"$0\"", Bundle.main.bundleURL.path]
        try? p.run()
        NSApp.terminate(nil)
    }
}
