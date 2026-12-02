import Carbon.HIToolbox
import CoreGraphics
import Foundation
import TouchDeckCore

/// Active CGEventTap that feeds the typing guard and, while the deck is up, swallows the
/// pointer events of a trackpad in use.
final class EventTap {
    /// `latched` = opened with a trigger tap and stays up until the next tap.
    var onShow: (_ latched: Bool) -> Void = { _ in }
    var onHide: () -> Void = {}

    private(set) var guardMachine = TypingGuard(holdDelay: 0.2, tapToToggle: EventTap.tapToToggle)
    private var trigger = EventTap.triggerKey
    private var keys = ModifierKeys()

    /// The key name predates the trigger key setting; kept so saved choices still apply.
    static let tapToToggleKey = "tapControlToToggle"
    /// Setting: a quick trigger tap opens the deck and leaves it open (default on).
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

    /// Closes the deck and forgets any half-finished trigger press (sleep, wake, screen
    /// lock), then picks up the keys actually held now.
    func reset() {
        dismiss()
        resync()
    }

    func setTapToToggle(_ on: Bool) {
        Self.tapToToggle = on
        guardMachine.tapToToggle = on
    }

    static let triggerKeyKey = "triggerKey"
    /// Setting: the key that opens the deck (default Control).
    static var triggerKey: TriggerKey {
        TriggerKey(stored: UserDefaults.standard.string(forKey: triggerKeyKey))
    }

    func setTriggerKey(_ key: TriggerKey) {
        UserDefaults.standard.set(key.rawValue, forKey: Self.triggerKeyKey)
        trigger = key
        reset()
    }

    /// Feeds the guard the modifier keys held right now, for when events may have been missed.
    private func resync() {
        let sided = [kVK_Option, kVK_RightOption, kVK_Command, kVK_RightCommand].map { CGKeyCode($0) }
        let held = sided.filter { CGEventSource.keyState(.combinedSessionState, key: $0) }
        keys.resync(modifiers: KeyModifiers(CGEventSource.flagsState(.combinedSessionState)), heldKeyCodes: Set(held))
        let r = keys.read(trigger)
        apply(guardMachine.handle(.resync(trigger: r.trigger, others: r.others), at: now()))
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
            // We may have missed the trigger going up while disabled.
            resync()
            Log.tap.notice("event tap re-enabled (\(type == .tapDisabledByTimeout ? "timeout" : "user input", privacy: .public))")
            return pass
        }
        // Our own synthesized keystrokes go straight through.
        if event.getIntegerValueField(.eventSourceUserData) == KeySender.syntheticTag { return pass }

        let input: TypingGuard.Input
        var isPointer = true
        switch type {
        case .flagsChanged:
            isPointer = false
            let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            keys.flagsChanged(keyCode: keyCode, modifiers: KeyModifiers(event.flags))
            let r = keys.read(trigger)
            input = .flags(trigger: r.trigger, others: r.others)
            // A trigger tap must not open the deck in a password field.
            guardMachine.secureInput = IsSecureEventInputEnabled()
        case .keyDown:
            isPointer = false
            let isEscape = event.getIntegerValueField(.keyboardEventKeycode) == Int64(KeyNames.codes["esc"]!)
            // The tracker, not this event's flags: those can't tell left Option from right.
            input = isEscape && !keys.read(trigger).others ? .escape : .keyDown
        case .mouseMoved:
            input = .mouseMove
        default:
            // Gestures arrive just from resting fingers on the trackpad, so they must not
            // cancel a pending hold; only real clicks and scrolls do.
            input = Self.gestureTypes.contains(type.rawValue) ? .mouseMove : .mouseButtonOrScroll
        }
        let before = guardMachine.state
        let out = guardMachine.handle(input, at: now())
        // The trigger went down in the middle of a drag (Option-drag to copy). Count the held
        // button as a click, or the deck would open and swallow the mouse-up.
        if type == .flagsChanged, Self.mouseButtonHeld {
            _ = guardMachine.handle(.mouseButtonOrScroll, at: now())
        }
        if guardMachine.state != before {
            Log.tap.info("guard \(String(describing: before), privacy: .public) → \(String(describing: self.guardMachine.state), privacy: .public) on \(String(describing: input), privacy: .public)")
        }
        apply(out)
        // An external mouse keeps working under the deck; only the trackpad is the deck.
        let swallow = out.swallow && (!isPointer || Multitouch.shared.contact.takesPointerEvent(
            momentumScroll: type == .scrollWheel && event.getIntegerValueField(.scrollWheelEventMomentumPhase) != 0,
            at: now()))
        return swallow ? nil : pass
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
        // guard would be blind to trigger shortcuts. Don't show the deck then.
        let before = guardMachine.state
        apply(guardMachine.handle(.timer(blocked: IsSecureEventInputEnabled()), at: now()))
        if guardMachine.state != before {
            Log.tap.info("guard \(String(describing: before), privacy: .public) → \(String(describing: self.guardMachine.state), privacy: .public) on timer")
        }
    }

    private func now() -> TimeInterval { ProcessInfo.processInfo.systemUptime }

    private static var mouseButtonHeld: Bool {
        [CGMouseButton.left, .right, .center].contains { CGEventSource.buttonState(.combinedSessionState, button: $0) }
    }
}

private extension KeyModifiers {
    init(_ flags: CGEventFlags) {
        self = []
        if flags.contains(.maskControl) { insert(.control) }
        if flags.contains(.maskShift) { insert(.shift) }
        if flags.contains(.maskAlternate) { insert(.option) }
        if flags.contains(.maskCommand) { insert(.command) }
        if flags.contains(.maskSecondaryFn) { insert(.fn) }
    }
}
