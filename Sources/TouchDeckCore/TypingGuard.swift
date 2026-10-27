import Foundation

/// Decides when the deck may appear, so that normal typing never triggers it.
///
/// The deck shows after Control has been held *alone* for `holdDelay`, and hides when
/// Control is released. With `tapToToggle`, a quick tap of Control alone (released
/// before `holdDelay`) opens the deck and leaves it open; the next Control tap closes it.
///
/// Any physical key, mouse click or scroll while Control is down cancels it (and the
/// event passes through, so Ctrl-shortcuts and Ctrl-click keep working). Once cancelled,
/// it stays cancelled until Control is released. A toggled-open deck ignores other keys
/// and modifiers (they reach the app as usual); a Control tap or Escape closes it.
/// Escape closes a showing deck and is swallowed, so the app doesn't also get it.
///
/// Pure state machine: the app feeds it events and timestamps and acts on the result.
public struct TypingGuard {
    public enum State: Equatable {
        /// Control is up, deck hidden.
        case idle
        /// Control went down alone at `since`; waiting for the hold delay (or a release,
        /// which counts as a tap).
        case armed(since: TimeInterval)
        /// Deck showing while Control is held.
        case active
        /// Control is still down but this hold was cancelled. Wait for Control-up.
        case suppressed
        /// Deck toggled open by a tap; Control is up.
        case latched
        /// Deck toggled open and Control is down again; releasing it closes the deck.
        case closing
    }

    public enum Input: Equatable {
        /// A modifier change. `others` = Shift, Option, Command or Fn is down.
        case flags(control: Bool, others: Bool)
        /// A physical key press (including auto-repeat).
        case keyDown
        /// Escape pressed (no Shift/Option/Command).
        case escape
        /// Mouse button down/up/drag or scroll.
        case mouseButtonOrScroll
        /// Pointer movement without buttons.
        case mouseMove
        /// The hold timer fired. `blocked` = showing is not allowed right now
        /// (e.g. secure input is on, so key presses would be invisible to the guard).
        case timer(blocked: Bool)
        /// The event tap was disabled and re-enabled; resync from the current modifier state.
        case resync(control: Bool, others: Bool)
        /// The app closes the deck itself (e.g. after launching an app from it).
        case dismiss
    }

    public enum Effect: Equatable {
        case none
        /// Arm a timer that delivers `.timer` at this time.
        case scheduleTimer(at: TimeInterval)
        case show
        case hide
    }

    public struct Output: Equatable {
        /// true = drop the event; false = let it through.
        public var swallow: Bool
        public var effect: Effect
        public init(swallow: Bool = false, effect: Effect = .none) {
            self.swallow = swallow; self.effect = effect
        }
    }

    public var holdDelay: TimeInterval
    /// A quick Control tap toggles the deck open and closed.
    public var tapToToggle: Bool
    /// Set by the app before feeding modifier changes: secure input is on, so a tap
    /// must not open the deck (the guard couldn't see keys typed afterwards).
    public var secureInput = false
    public private(set) var state: State = .idle

    public init(holdDelay: TimeInterval = 0.2, tapToToggle: Bool = false) {
        self.holdDelay = holdDelay
        self.tapToToggle = tapToToggle
    }

    /// The deck is on screen.
    public var isShowing: Bool {
        switch state {
        case .active, .latched, .closing: return true
        case .idle, .armed, .suppressed: return false
        }
    }

    /// The deck was opened with a tap and stays up after Control is released.
    public var isLatched: Bool { state == .latched || state == .closing }

    public mutating func handle(_ input: Input, at now: TimeInterval) -> Output {
        switch input {
        case let .flags(control, others), let .resync(control, others):
            return modifiersChanged(control: control, others: others, at: now)

        case .keyDown:
            switch state {
            case .armed: state = .suppressed; return Output()
            case .active, .closing: state = .suppressed; return Output(effect: .hide)
            case .latched, .idle, .suppressed: return Output()   // typing doesn't close a toggled deck
            }

        case .escape:
            switch state {
            case .latched: state = .idle; return Output(swallow: true, effect: .hide)
            // Control is still down; don't reopen until it's released.
            case .active, .closing: state = .suppressed; return Output(swallow: true, effect: .hide)
            case .armed: state = .suppressed; return Output()   // Ctrl-Esc goes to the app
            case .idle, .suppressed: return Output()
            }

        case .mouseButtonOrScroll:
            if case .armed = state { state = .suppressed; return Output() }   // Ctrl-click, Ctrl-scroll
            return Output(swallow: isShowing)

        case .mouseMove:
            return Output(swallow: isShowing)

        case .dismiss:
            switch state {
            case .latched: state = .idle; return Output(effect: .hide)
            // Control is still down; don't reopen until it's released.
            case .active, .closing: state = .suppressed; return Output(effect: .hide)
            case .idle, .armed, .suppressed: return Output()
            }

        case let .timer(blocked):
            guard case let .armed(since) = state else { return Output() }
            // A timer left over from an earlier hold fires early; ignore it.
            guard now - since >= holdDelay - 0.001 else { return Output() }
            if blocked { state = .suppressed; return Output() }
            state = .active
            return Output(effect: .show)
        }
    }

    private mutating func modifiersChanged(control: Bool, others: Bool, at now: TimeInterval) -> Output {
        let wasShowing = isShowing
        if !control {
            switch state {
            case let .armed(since) where tapToToggle && !others && !secureInput && now - since < holdDelay:
                state = .latched
                return Output(effect: .show)
            case .latched:
                break   // Shift, Command, Fn…: a toggled deck stays open
            default:
                state = .idle
            }
        } else if others {
            state = .suppressed
        } else {
            switch state {
            case .idle:
                state = .armed(since: now)
                return Output(effect: .scheduleTimer(at: now + holdDelay))
            case .latched:
                state = .closing
            case .armed, .active, .suppressed, .closing:
                break   // e.g. the other Control key; nothing changes
            }
        }
        return Output(effect: wasShowing && !isShowing ? .hide : .none)
    }
}
