import AppKit
import TouchDeckCore

let args = CommandLine.arguments

if let i = args.firstIndex(of: "--snapshot") {
    // Render the deck with fake touches to a PNG. Needs no permissions; used to check
    // that the drawing lines up with the trackpad geometry.
    let path = i + 1 < args.count ? args[i + 1] : "snapshot.png"
    exit(Snapshot.render(to: path) ? 0 : 1)
}

if args.contains("--list-audio") {
    for input in [true, false] {
        let current = AudioDevice.current(input: input)
        print(input ? "Inputs:" : "Outputs:")
        for d in AudioDevice.all(input: input, includeVirtual: true) {
            let cycles = AudioDevice.all(input: input).contains(d)
            print("  \(d == current ? "*" : " ") \(d.name) → \"\(shortDeviceName(d.name))\"\(cycles ? "" : " (menu only)")")
        }
    }
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
