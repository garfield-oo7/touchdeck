import AppKit

// Command-line tools (--snapshot, --list-audio, ...) run and exit; otherwise start the
// menu bar app.
if CommandLineTool.runIfRequested() { exit(0) }
guard SingleInstance.claim() else { exit(0) }

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
