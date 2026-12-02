import Carbon.HIToolbox
import CoreGraphics
import Foundation
import TouchDeckCore

/// Active CGEventTap that feeds the typing guard and swallows pointer events while the
/// deck is up.
final class EventTap {
    /// `latched` = opened with a Control tap and stays up until the next tap.
    var onShow: (_ latched: Bool) -> Void = { _ in }
    var onHide: () -> Void = {}

    private(set) var guardMachine = TypingGuard(holdDelay: 0.2, tapToToggle: EventTap.tapToToggle)

    static let tapToToggleKey = "tapControlToToggle"
    /// Setting: a quick Control tap opens the deck and leaves it open (default on).
    static var tapToToggle: Bool {
        get { UserDefaults.standard.object(forKey: tapToToggleKey) as? Bool ?? true }
        set {
            UserDefaults.standard.set(newValue, forKey: tapToToggleKey)
        }
    }

    /// Closes the deck from the app side (e.g. after launching an app from it).
    func dismiss() {
        apply(guardMachine.handle(.dismiss, at: now()))
    }

    /// Closes the deck and forgets any half-finished Control press (sleep, wake, screen
    /// lock), then picks up the keys actually held now.
    func reset() {
        dismiss()
        let (control, others) = Self.modifiers(CGEventSource.flagsState(.combinedSessionState))
        apply(guardMachine.handle(.resync(trigger: control, others: others), at: now()))
    }

    func setTapToToggle(_ on: Bool) {
        Self.tapToToggle = on
        guardMachine.tapToToggle = on
    }
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?

    var isRunning: Bool { tap != nil }

    private static let pointerTypes: [CGEventType] = [
        .mouseMoved, .leftMouseDown, .leftMouseUp, .leftMouseDragged,
        .rightMouseDown, .rightMouseUp, .rightMouseDragged,
        .otherMouseDown, .otherMouseUp, .otherMouseDragged, .scrollWheel,
    ]
    /// NSEvent gesture types (gesture, magnify, swipe, rotate, begin/end, smart magnify,
    /// pressure); CGEventType has no names for them.
    private static let gestureTypes: [UInt32] = [29, 30, 31, 18, 19, 20, 32, 34]

    /// Creates the tap on the main run loop. Fails (returns false) until the app has
    /// Accessibility permission.
    func start() -> Bool {
        if tap != nil { return true }
        var mask: CGEventMask = 0
        for t in [CGEventType.keyDown, .flagsChanged] + Self.pointerTypes { mask |= 1 << CGEventMask(t.rawValue) }
        for t in Self.gestureTypes { mask |= 1 << CGEventMask(t) }

        let callback: CGEventTapCallBack = { _, type, event, refcon in
            let me = Unmanaged<EventTap>.fromOpaque(refcon!).takeUnretainedValue()
            return me.handle(type: type, event: event)
        }
        guard let port = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
                                           eventsOfInterest: mask, callback: callback,
                                           userInfo: Unmanaged.passUnretained(self).toOpaque()) else {
            return false
        }
        tap = port
        source = CFMachPortCreateRunLoopSource(nil, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        return true
    }

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        let pass = Unmanaged.passUnretained(event)

        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            // We may have missed a Control-up while disabled.
            let (control, others) = Self.modifiers(CGEventSource.flagsState(.combinedSessionState))
            apply(guardMachine.handle(.resync(trigger: control, others: others), at: now()))
            Log.tap.notice("event tap re-enabled (\(type == .tapDisabledByTimeout ? "timeout" : "user input", privacy: .public))")
            return pass
        }
        // Our own synthesized keystrokes go straight through.
        if event.getIntegerValueField(.eventSourceUserData) == KeySender.syntheticTag { return pass }

        let input: TypingGuard.Input
        switch type {
        case .flagsChanged:
            let (control, others) = Self.modifiers(event.flags)
            input = .flags(trigger: control, others: others)
            // A Control tap must not open the deck in a password field.
            guardMachine.secureInput = IsSecureEventInputEnabled()
        case .keyDown:
            let isEscape = event.getIntegerValueField(.keyboardEventKeycode) == Int64(KeyNames.codes["esc"]!)
            input = isEscape && !Self.modifiers(event.flags).others ? .escape : .keyDown
        case .mouseMoved:
            input = .mouseMove
        default:
            // Gestures arrive just from resting fingers on the trackpad, so they must not
            // cancel a pending hold; only real clicks and scrolls do.
            input = Self.gestureTypes.contains(type.rawValue) ? .mouseMove : .mouseButtonOrScroll
        }
        let before = guardMachine.state
        let out = guardMachine.handle(input, at: now())
        if guardMachine.state != before {
            Log.tap.info("guard \(String(describing: before), privacy: .public) → \(String(describing: self.guardMachine.state), privacy: .public) on \(String(describing: input), privacy: .public)")
        }
        apply(out)
        return out.swallow ? nil : pass
    }

    private func apply(_ out: TypingGuard.Output) {
        switch out.effect {
        case .none:
            break
        case let .scheduleTimer(at):
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0, at - now())) { [weak self] in
                self?.timerFired()
            }
        case .show:
            let latched = guardMachine.isLatched
            DispatchQueue.main.async { [weak self] in self?.onShow(latched) }
        case .hide:
            DispatchQueue.main.async { [weak self] in self?.onHide() }
        }
    }

    private func timerFired() {
        // With secure input on (password fields) the tap can't see key presses, so the
        // guard would be blind to Ctrl-shortcuts. Don't show the deck then.
        let before = guardMachine.state
        apply(guardMachine.handle(.timer(blocked: IsSecureEventInputEnabled()), at: now()))
        if guardMachine.state != before {
            Log.tap.info("guard \(String(describing: before), privacy: .public) → \(String(describing: self.guardMachine.state), privacy: .public) on timer")
        }
    }

    private func now() -> TimeInterval { ProcessInfo.processInfo.systemUptime }

    static func modifiers(_ flags: CGEventFlags) -> (control: Bool, others: Bool) {
        let others: CGEventFlags = [.maskShift, .maskAlternate, .maskCommand, .maskSecondaryFn]
        return (flags.contains(.maskControl), !flags.intersection(others).isEmpty)
    }
}
