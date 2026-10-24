import AppKit
import TouchDeckCore

/// Carries out a panel cell's action.
enum ActionRunner {
    static func run(_ action: CellAction) {
        switch action {
        case let .key(key):
            KeySender.send(key)
        case let .safari(url):
            openInSafari(url)
        case let .url(string):
            guard let url = URL(string: string) else { return fail("bad URL \(string)") }
            NSWorkspace.shared.open(url)
        case let .app(name):
            openApp(name)
        case let .shell(command):
            launch("/bin/zsh", ["-lc", command])
        }
    }

    /// Switches to a Safari tab whose URL starts with `url`, or opens it in a new tab.
    /// Runs osascript in the background so the event tap (on the main thread) never
    /// waits on Safari. The first use asks for permission to control Safari.
    private static func openInSafari(_ url: String) {
        let script = """
            on run argv
                set target to item 1 of argv
                tell application "Safari"
                    activate
                    repeat with w in windows
                        repeat with t in tabs of w
                            if (URL of t as text) starts with target then
                                set current tab of w to t
                                set index of w to 1
                                return "switched"
                            end if
                        end repeat
                    end repeat
                    if (count of windows) is 0 then
                        make new document with properties {URL:target}
                    else
                        tell front window to set current tab to (make new tab with properties {URL:target})
                    end if
                    return "opened"
                end tell
            end run
            """
        launch("/usr/bin/osascript", ["-e", script, url]) { status in
            guard status != 0, let u = URL(string: url),
                  let safari = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Safari") else { return }
            // No permission to control Safari (or it failed): just open the URL there.
            Log.app.notice("Safari scripting failed (\(status)); opening \(url, privacy: .public) directly")
            NSWorkspace.shared.open([u], withApplicationAt: safari, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    /// Finds an app by path, bundle id, or name in the usual Applications folders.
    static func appURL(_ name: String) -> URL? {
        if name.hasPrefix("/") || name.hasPrefix("~") {
            return URL(fileURLWithPath: (name as NSString).expandingTildeInPath)
        }
        if let byID = NSWorkspace.shared.urlForApplication(withBundleIdentifier: name) { return byID }
        return ["/Applications", "/System/Applications", "/System/Applications/Utilities",
                NSHomeDirectory() + "/Applications"]
            .map { URL(fileURLWithPath: "\($0)/\(name).app") }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }

    private static func openApp(_ name: String) {
        let workspace = NSWorkspace.shared
        guard let appURL = appURL(name) else { return fail("no app named \(name)") }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        workspace.openApplication(at: appURL, configuration: config) { _, error in
            if let error { fail("couldn't open \(name): \(error.localizedDescription)") }
        }
    }

    private static func launch(_ tool: String, _ args: [String], done: ((Int32) -> Void)? = nil) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        p.terminationHandler = { proc in
            let status = proc.terminationStatus
            if status != 0 { Log.app.notice("\(tool, privacy: .public) exited \(status)") }
            DispatchQueue.main.async { done?(status) }
        }
        do { try p.run() } catch { fail("couldn't run \(tool): \(error.localizedDescription)") }
    }

    private static func fail(_ message: String) {
        Log.app.error("\(message, privacy: .public)")
        NSSound.beep()
    }
}
