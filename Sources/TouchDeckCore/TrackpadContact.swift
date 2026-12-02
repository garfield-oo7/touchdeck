import Foundation

/// Whether the trackpad is in use, which decides the pointer events the deck takes.
///
/// While the deck is up the trackpad is the deck, so its pointer events must not reach
/// the app, but an external mouse must keep working. Pointer events don't say which
/// device sent them, so the deck takes them while a finger is on a multitouch device
/// and for `liftGrace` after the last one lifts: Tap to Click sends its click after the
/// finger has left.
public struct TrackpadContact {
    /// A guess: long enough for Tap to Click's click to arrive, too short to notice
    /// when a hand moves from the trackpad to the mouse.
    public static let liftGrace: TimeInterval = 0.5

    /// Fingers on each device in its latest frame. Frames pause while a finger rests
    /// still, and one device's frame doesn't list another's fingers.
    private var fingers: [Int: Int] = [:]
    /// The latest frame with a finger in it, or that lifted the last one.
    private var lastContact = -TimeInterval.infinity

    public init() {}

    public mutating func frame(device: Int, fingers count: Int, at now: TimeInterval) {
        if count > 0 || fingers[device, default: 0] > 0 { lastContact = now }
        fingers[device] = count
    }

    public func isInUse(at now: TimeInterval) -> Bool {
        fingers.values.contains { $0 > 0 } || now - lastContact < Self.liftGrace
    }

    /// A pointer event arriving while the deck is up: true = keep it from the app.
    /// Momentum scrolling goes on after the fingers lift, so a flick on the deck
    /// doesn't scroll the app either.
    public func takesPointerEvent(momentumScroll: Bool, at now: TimeInterval) -> Bool {
        momentumScroll || isInUse(at: now)
    }
}
