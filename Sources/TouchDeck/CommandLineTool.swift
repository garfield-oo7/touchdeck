import Foundation
import ServiceManagement
import TouchDeckCore

/// Developer and maintenance commands, run instead of the app:
///
///     TouchDeck.app/Contents/MacOS/TouchDeck --snapshot deck.png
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
        case "--list-audio":
            listAudio()
        case "--unregister-login-item":
            do { try SMAppService.mainApp.unregister() } catch {
                FileHandle.standardError.write(Data("error: \(error.localizedDescription)\n".utf8))
                exit(1)
            }
        case "--help", "-h":
            print("""
                usage: TouchDeck [--snapshot FILE [--screen controls|dev|numpad] | --list-audio | --unregister-login-item]
                  --snapshot FILE            draw a deck screen with fake touches to a PNG (default: dev)
                  --list-audio               list audio devices and their short names
                  --unregister-login-item    remove TouchDeck from login items
                Without arguments, starts the menu bar app.
                """)
        default:
            return false
        }
        return true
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
