import Foundation

/// Decides when the deck may appear, so that normal typing never triggers it.
///
/// The deck shows only after Control has been held *alone* for `holdDelay`. Any physical
/// key, mouse click or scroll while Control is down cancels it (and the event passes
/// through, so Ctrl-shortcuts and Ctrl-click keep working). Once cancelled, it stays
/// cancelled until Control is released.
///
/// Pure state machine: the app feeds it events and timestamps and acts on the result.
public struct TypingGuard {
    public enum State: Equatable {
        /// Control is up.
        case idle
        /// Control went down alone at `since`; waiting for the hold delay.
        case armed(since: TimeInterval)
        /// Deck is showing.
        case active
        /// Control is still down but this hold was cancelled. Wait for Control-up.
        case suppressed
    }

    public enum Input: Equatable {
        /// A modifier change. `others` = Shift, Option, Command or Fn is down.
        case flags(control: Bool, others: Bool)
        /// A physical key press (including auto-repeat).
        case keyDown
        /// Mouse button down/up/drag or scroll.
        case mouseButtonOrScroll
        /// Pointer movement without buttons.
        case mouseMove
        /// The hold timer fired. `blocked` = showing is not allowed right now
        /// (e.g. secure input is on, so key presses would be invisible to the guard).
        case timer(blocked: Bool)
        /// The event tap was disabled and re-enabled; resync from the current modifier state.
        case resync(control: Bool, others: Bool)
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
    public private(set) var state: State = .idle

    public init(holdDelay: TimeInterval = 0.2) {
        self.holdDelay = holdDelay
    }

    public var isActive: Bool { state == .active }

    public mutating func handle(_ input: Input, at now: TimeInterval) -> Output {
        switch input {
        case let .flags(control, others), let .resync(control, others):
            return modifiersChanged(control: control, others: others, at: now)

        case .keyDown:
            switch state {
            case .armed: state = .suppressed; return Output()
            case .active: state = .suppressed; return Output(effect: .hide)
            case .idle, .suppressed: return Output()
            }

        case .mouseButtonOrScroll:
            switch state {
            case .armed: state = .suppressed; return Output()   // Ctrl-click, Ctrl-scroll
            case .active: return Output(swallow: true)
            case .idle, .suppressed: return Output()
            }

        case .mouseMove:
            return Output(swallow: state == .active)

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
        let wasActive = state == .active
        if !control {
            state = .idle
        } else if others {
            state = .suppressed
        } else {
            switch state {
            case .idle:
                state = .armed(since: now)
                return Output(effect: .scheduleTimer(at: now + holdDelay))
            case .armed, .active, .suppressed:
                break   // e.g. the other Control key; nothing changes
            }
        }
        return Output(effect: wasActive && state != .active ? .hide : .none)
    }
}
