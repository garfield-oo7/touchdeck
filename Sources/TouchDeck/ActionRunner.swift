import AppKit
import TouchDeckCore

/// Carries out a panel cell's action.
enum ActionRunner {
    /// Called on the main thread when an action fails, with a short message for the deck.
    /// The failure also beeps.
    static var onFailure: (String) -> Void = { _ in }

    /// Runs `action`; `done` is called on the main thread once it has been handed off
    /// (Safari scripted, app opened), so a sequence runs its steps in order.
    static func run(_ action: CellAction, done: @escaping () -> Void = {}) {
        switch action {
        case let .key(key):
            KeySender.send(key)
            done()
        case let .type(text):
            KeySender.type(text)
            done()
        case let .send(text):
            KeySender.type(text)
            // Give the page a moment to take the text (and any slash-command menu to
            // open) before Return.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                KeySender.send(KeyStroke(keyCode: KeyCode.returnKey))
                done()
            }
        case let .safari(url):
            openInSafari(url, done: done)
        case let .url(string):
            if let url = URL(string: string) { NSWorkspace.shared.open(url) } else { fail("Bad URL: \(string)") }
            done()
        case let .app(name):
            openApp(name, done: done)
        case let .shell(command):
            launch("/bin/zsh", ["-lc", command])   // don't wait for long-running commands
            done()
        case let .shortcut(name):
            launch("/usr/bin/shortcuts", ["run", name]) { status in
                if status != 0 { fail("Shortcut \"\(name)\" failed") }
                done()
            }
        case .command:
            done()   // handled by DeckController, which owns the controls
        case let .sequence(actions):
            guard let first = actions.first else { return done() }
            let rest = Array(actions.dropFirst())
            run(first) {
                // Let the page react (open a slash-command menu, take the text) before
                // the next keystroke.
                guard let next = rest.first, next.typesKeys else { return run(.sequence(rest), done: done) }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { run(.sequence(rest), done: done) }
            }
        }
    }

    /// Switches to a Safari tab whose URL starts with `url`, or opens it in a new tab.
    /// Runs osascript in the background so the event tap (on the main thread) never
    /// waits on Safari. The first use asks for permission to control Safari.
    private static func openInSafari(_ url: String, done: @escaping () -> Void) {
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
            defer { done() }
            guard status != 0, let u = URL(string: url),
                  let safari = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Safari") else { return }
            // No permission to control Safari (or it failed): just open the URL there.
            Log.app.notice("Safari scripting failed (\(status)); opening \(url, privacy: .public) directly")
            NSWorkspace.shared.open([u], withApplicationAt: safari, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    /// Finds an app by path, bundle id, or name in the usual Applications folders (and
    /// CoreServices, where Finder lives).
    static func appURL(_ name: String) -> URL? {
        if name.hasPrefix("/") || name.hasPrefix("~") {
            return URL(fileURLWithPath: (name as NSString).expandingTildeInPath)
        }
        if let byID = NSWorkspace.shared.urlForApplication(withBundleIdentifier: name) { return byID }
        return ["/Applications", "/System/Applications", "/System/Applications/Utilities",
                NSHomeDirectory() + "/Applications", "/System/Library/CoreServices"]
            .map { URL(fileURLWithPath: "\($0)/\(name).app") }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }

    private static func openApp(_ name: String, done: @escaping () -> Void) {
        let workspace = NSWorkspace.shared
        guard let appURL = appURL(name) else {
            fail("No app named \(name)")
            return done()
        }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        workspace.openApplication(at: appURL, configuration: config) { _, error in
            DispatchQueue.main.async {
                if let error { fail("Couldn't open \(name): \(error.localizedDescription)") }
                done()
            }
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
        do { try p.run() } catch {
            fail("Couldn't run \(tool): \(error.localizedDescription)")
            done?(-1)
        }
    }

    private static func fail(_ message: String) {
        Log.app.error("\(message, privacy: .public)")
        NSSound.beep()
        onFailure(message)
    }
}

private extension CellAction {
    var typesKeys: Bool {
        switch self {
        case .key, .type, .send: return true
        default: return false
        }
    }
}
