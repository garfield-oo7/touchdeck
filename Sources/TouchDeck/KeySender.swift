import CoreGraphics
import TouchDeckCore

/// Types keys into the frontmost app.
enum KeySender {
    /// Marks our own events (CGEventField.eventSourceUserData) so the event tap skips them.
    static let syntheticTag: Int64 = 0x70DE_C4

    /// A private source, so the physically held Control key isn't merged into our events.
    private static let source: CGEventSource? = {
        let s = CGEventSource(stateID: .privateState)
        s?.userData = syntheticTag
        return s
    }()

    static func send(_ key: KeyStroke) {
        for down in [true, false] {
            guard let e = CGEvent(keyboardEventSource: source, virtualKey: key.keyCode, keyDown: down) else { continue }
            // Clear every modifier: Control is still held, and without this the app sees Ctrl-5.
            e.flags = key.numericPad ? .maskNumericPad : []
            e.setIntegerValueField(.eventSourceUserData, value: syntheticTag)
            e.post(tap: .cgSessionEventTap)
        }
    }
}
