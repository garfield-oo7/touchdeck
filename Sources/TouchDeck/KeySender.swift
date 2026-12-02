import CoreGraphics
import Foundation
import TouchDeckCore

/// Types keys and text into the frontmost app.
enum KeySender {
    /// Marks our own events (CGEventField.eventSourceUserData) so the event tap skips them.
    static let syntheticTag: Int64 = 0x70DE_C4

    /// A private source, so the physically held trigger key isn't merged into our events.
    private static let source: CGEventSource? = {
        let s = CGEventSource(stateID: .privateState)
        s?.userData = syntheticTag
        return s
    }()

    static func send(_ key: KeyStroke) {
        for down in [true, false] {
            guard let e = CGEvent(keyboardEventSource: source, virtualKey: key.keyCode, keyDown: down) else { continue }
            // Set exactly the modifiers asked for: the trigger may still be held, and without
            // this the app sees Ctrl-5 or Option-5.
            e.flags = flags(key)
            post(e)
        }
    }

    /// Types `text` as Unicode, whatever the keyboard layout. CGEvent carries at most
    /// 20 UTF-16 units per event, so longer text goes in chunks.
    static func type(_ text: String) {
        let units = Array(text.utf16)
        for start in stride(from: 0, to: units.count, by: 20) {
            var chunk = Array(units[start..<min(start + 20, units.count)])
            for down in [true, false] {
                guard let e = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: down) else { continue }
                e.flags = []
                e.keyboardSetUnicodeString(stringLength: chunk.count, unicodeString: &chunk)
                post(e)
            }
        }
    }

    private static func flags(_ key: KeyStroke) -> CGEventFlags {
        var f: CGEventFlags = key.numericPad ? .maskNumericPad : []
        if key.modifiers.contains(.command) { f.insert(.maskCommand) }
        if key.modifiers.contains(.shift) { f.insert(.maskShift) }
        if key.modifiers.contains(.option) { f.insert(.maskAlternate) }
        if key.modifiers.contains(.control) { f.insert(.maskControl) }
        return f
    }

    private static func post(_ e: CGEvent) {
        e.setIntegerValueField(.eventSourceUserData, value: syntheticTag)
        e.post(tap: .cgSessionEventTap)
    }
}
