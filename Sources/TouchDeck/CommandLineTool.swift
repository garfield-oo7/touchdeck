import AppKit
import ServiceManagement
import TouchDeckCore

/// Developer and maintenance commands, run instead of the app:
///
///     TouchDeck.app/Contents/MacOS/TouchDeck --snapshot deck.png
///     TouchDeck.app/Contents/MacOS/TouchDeck --screens com.t3tools.t3code
///     TouchDeck.app/Contents/MacOS/TouchDeck --screens 'https://www.youtube.com/watch?v=x'
///     TouchDeck.app/Contents/MacOS/TouchDeck --t3-threads
///     TouchDeck.app/Contents/MacOS/TouchDeck --list-audio
///     TouchDeck.app/Contents/MacOS/TouchDeck --unregister-login-item   (used by uninstall.sh)
enum CommandLineTool {
    /// Runs a command if one was given; returns false to start the app normally.
    static func runIfRequested() -> Bool {
        let args = Array(CommandLine.arguments.dropFirst())
        switch args.first {
        case "--snapshot":
            // Renders the deck with fake touches. Needs no permissions; checks that the
            // drawing lines up with the trackpad geometry.
            let screen = args.firstIndex(of: "--screen").flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil } ?? "controls"
            let ok = Snapshot.render(to: args.count >= 2 ? args[1] : "snapshot.png", screen: screen)
            if !ok { exit(1) }
        case "--screens":
            let arguments = args.dropFirst()
            if let page = arguments.last, ["https://", "http://"].contains(where: page.lowercased().hasPrefix) {
                let browser = arguments.dropLast().joined(separator: " ")
                listScreens(for: installedApp(browser.isEmpty ? "com.apple.Safari" : browser, page: page))
            } else {
                let app = arguments.joined(separator: " ")
                listScreens(for: app.isEmpty ? PanelStore.frontApp() : installedApp(app))
            }
        case "--t3-threads":
            if !listT3Threads() { exit(1) }
        case "--list-audio":
            listAudio()
        case "--unregister-login-item":
            do { try SMAppService.mainApp.unregister() } catch {
                FileHandle.standardError.write(Data("error: \(error.localizedDescription)\n".utf8))
                exit(1)
            }
        case "--help", "-h":
            print("""
                usage: TouchDeck [--snapshot FILE [--screen SCREEN] | --screens [APP] [URL] | --t3-threads |
                                  --list-audio | --unregister-login-item]
                  --snapshot FILE            draw a deck screen with fake touches to a PNG, from the default
                                             pads. SCREEN is controls (the default), dev, t3, youtube,
                                             numpad, browser, keynote, mail, powerpoint or preview
                  --screens [APP] [URL]      list the deck's screens for an app (bundle id or name) or for a page
                                             open in APP (Safari for a URL alone; default: the app in
                                             front), from your pad files
                  --t3-threads               read T3 Code's threads as the T3 pad does and list its 8 tiles
                  --list-audio               list audio devices and their short names
                  --unregister-login-item    remove TouchDeck from login items
                Without arguments, starts the menu bar app.
                """)
        default:
            return false
        }
        return true
    }

    /// Prints the tabs the deck would show with `front` in front, the one it opens on,
    /// each screen's buttons (`stay` ones marked) and problems with the pad files.
    private static func listScreens(for front: FrontApp?) {
        let store = PanelStore()
        let (screens, opening) = store.screens(for: front)
        print("front app: \(front.map { Array(Set([$0.bundleID, $0.name].compactMap { $0 })).sorted().joined(separator: ", ") } ?? "none")"
              + (front?.page.map { ", page \($0)" } ?? ""))
        print("tabs: \(screens.map(\.name).joined(separator: " | "))")
        print("opens on: \(screens[opening].name)")
        for screen in screens {
            let labels = screen.panel.cells.dropFirst(screen.threadSlots).map { $0.staysOpen ? "\($0.label) (stay)" : $0.label }
            let tiles = screen.threadSlots > 0 ? ["\(screen.threadSlots) thread tiles"] : []
            print("  \(screen.name): \((tiles + labels).joined(separator: ", "))")
            for e in screen.errors { print("    error: \(e)") }
        }
        let printed = Set(screens.flatMap(\.errors))
        for e in store.userPads.flatMap(\.errors) where !printed.contains(e) { print("  error: \(e)") }
    }

    /// Reads T3 Code's threads the way the app does and prints the tiles a fresh deck would
    /// show: tile, state, title and link, then the counts. Never prints the token.
    private static func listT3Threads() -> Bool {
        switch Result(catching: { try T3Fetch.load(token: nil, ttl: "5m") }) {
        case let .success(fetched):
            let ranked = T3Threads.ranked(fetched.threads)
            let slots = T3Threads.arrange(slots: Array(repeating: nil, count: 8), ranked: ranked, mayEvict: true)
            for (i, slot) in slots.enumerated() {
                guard let slot else {
                    print("\(i + 1)  (empty)")
                    continue
                }
                let link = T3Threads.link(environmentID: fetched.environmentID, threadID: slot.id)
                print("\(i + 1)  \(String(describing: slot.state).padding(toLength: 8, withPad: " ", startingAt: 0))  \(slot.title)  \(link)")
            }
            print(T3Threads.summary(threads: ranked.count, slots: slots))
            return true
        case let .failure(error):
            FileHandle.standardError.write(Data("t3-threads: \(error)\n".utf8))
            return false
        }
    }

    /// `app` as the deck would see it in front: the installed app's bundle id and name
    /// when there is one, else `app` as both. A browser that is running brings the page
    /// its window shows (needs Accessibility, so only when the installed app runs this).
    private static func installedApp(_ app: String, page: String? = nil) -> FrontApp {
        guard let url = ActionRunner.appURL(app), let bundle = Bundle(url: url) else {
            return FrontApp(bundleID: app, name: app, page: page)
        }
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundle.bundleIdentifier ?? "").first
        return FrontApp(bundleID: bundle.bundleIdentifier, name: url.deletingPathExtension().lastPathComponent,
                        page: page ?? running.flatMap(BrowserPage.address))
    }

    private static func listAudio() {
        for input in [true, false] {
            let current = AudioDevice.current(input: input)
            let cycled = AudioDevice.all(input: input)
            print(input ? "Inputs:" : "Outputs:")
            for d in AudioDevice.all(input: input, includeSkipped: true) {
                let volume = AudioDevice.volume(of: d.id, input: input).map { "\(Int(($0 * 100).rounded()))%" } ?? "n/a"
                print("  \(d == current ? "*" : " ") \(d.name) → \"\(shortDeviceName(d.name))\"  volume \(volume)  uid \(d.uid)\(cycled.contains(d) ? "" : "  (menu only)")")
            }
        }
    }
}
