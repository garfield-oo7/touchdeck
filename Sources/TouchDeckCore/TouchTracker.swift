import Foundation


/// One finger in a multitouch frame.
public struct TouchSample: Equatable {
    public var id: Int
    public var position: Point
    /// Raw MultitouchSupport state: 1 start, 2 hover, 3 make touch, 4 touching,
    /// 5 break touch, 6 linger, 7 out of range.
    public var state: Int

    public init(id: Int, x: Double, y: Double, state: Int) {
        self.id = id; self.position = Point(x: x, y: y); self.state = state
    }

    public var isTouching: Bool { state == 3 || state == 4 }
    public var isLifting: Bool { state >= 5 }
}

public enum TouchEvent: Equatable {
    case slider(index: Int, value: Double)
    /// The finger lifted inside this cell (index into `panel.cells`).
    case typed(cell: Int)
    /// The finger lifted inside the icon zone of this slider.
    case sliderButton(index: Int)
    /// The finger lifted on this tab of the panel strip.
    case tab(index: Int)
}

/// Turns raw multitouch frames into deck events.
///
/// Each finger is captured by whatever it first touched: a slider finger keeps driving
/// that slider even if it drifts sideways, and a panel finger types the cell it is over
/// when it lifts (using its last touching position, not the noisy break-touch one).
///
/// A finger resting on a repeating cell (⌫) types it after `repeatDelay` and then every
/// `repeatInterval`, like a held key; lifting after it has repeated types nothing more.
///
/// The icon zone under a slider is a button only for sliders in `buttons`; elsewhere a
/// touch there drives the slider (to 0) as usual. Dragging a slider finger down into the
/// zone just clamps the slider at 0.
public struct TouchTracker {
    public enum Capture: Equatable {
        case slider(Int)
        case sliderButton(Int)
        case tab(Int)
        case panel
        case none
    }

    public struct Finger: Equatable {
        public var capture: Capture
        public var position: Point
        /// Panel fingers: the cell under the finger, since when, and how many repeats
        /// of it have been typed.
        public var cell: Int? = nil
        public var cellSince: TimeInterval = 0
        public var repeatsSent = 0
    }

    public let layout: DeckLayout
    /// Switching panels drops the fingers on the old grid, so they don't type on the new one.
    public var panel: Panel {
        didSet { fingers = fingers.filter { $0.value.capture != .panel } }
    }
    /// Sliders whose icon zone acts as a button.
    public let buttons: Set<Int>
    public private(set) var fingers: [Int: Finger] = [:]
    /// Key-repeat timing; the app sets these from the system keyboard settings.
    public var repeatDelay: TimeInterval = 0.4
    public var repeatInterval: TimeInterval = 0.05

    public init(layout: DeckLayout, panel: Panel, buttons: Set<Int> = []) {
        self.layout = layout
        self.panel = panel
        self.buttons = buttons
    }

    /// Tabs currently under the finger that pressed them.
    public var pressedTabs: Set<Int> {
        Set(fingers.values.compactMap { f in
            if case let .tab(i) = f.capture, layout.region(at: f.position) == .tab(i) { return i }
            return nil
        })
    }

    /// Slider buttons currently under the finger that pressed them.
    public var pressedButtons: Set<Int> {
        Set(fingers.values.compactMap { f in
            if case let .sliderButton(i) = f.capture, layout.region(at: f.position) == .sliderButton(i) { return i }
            return nil
        })
    }

    /// Cells currently under a panel finger (for highlighting).
    public var highlightedCells: Set<Int> {
        Set(fingers.values.compactMap { f in
            f.capture == .panel ? layout.cellIndex(at: f.position, in: panel) : nil
        })
    }

    /// Forget all fingers without typing anything (deck dismissed with fingers down).
    public mutating func reset() {
        fingers.removeAll()
    }

    /// Feed one multitouch frame. `now` drives key repeat (any monotonic clock).
    public mutating func process(_ frame: [TouchSample], at now: TimeInterval = 0) -> [TouchEvent] {
        var events: [TouchEvent] = []
        var seen = Set<Int>()

        for s in frame {
            seen.insert(s.id)
            if s.isTouching {
                var f = fingers[s.id] ?? Finger(capture: capture(at: s.position), position: s.position)
                f.position = s.position
                if f.capture == .panel {
                    let cell = layout.cellIndex(at: s.position, in: panel)
                    if cell != f.cell {
                        f.cell = cell
                        f.cellSince = now
                        f.repeatsSent = 0
                    }
                }
                fingers[s.id] = f
                if case let .slider(i) = f.capture {
                    events.append(.slider(index: i, value: layout.sliderValue(y: s.position.y)))
                }
            } else if s.isLifting, let f = fingers.removeValue(forKey: s.id) {
                events += lift(f)
            }
        }
        // A finger that vanished from the frame has lifted too.
        for id in fingers.keys where !seen.contains(id) {
            events += lift(fingers.removeValue(forKey: id)!)
        }
        return events + tick(at: now)
    }

    /// Key repeats that are due. Call regularly (frames may stop while a finger rests).
    public mutating func tick(at now: TimeInterval) -> [TouchEvent] {
        var events: [TouchEvent] = []
        for (id, f) in fingers {
            guard f.capture == .panel, let cell = f.cell, panel.cells[cell].repeats else { continue }
            let held = now - f.cellSince + 1e-6   // tolerate float error at exact boundaries
            guard held >= repeatDelay else { continue }
            let due = 1 + Int((held - repeatDelay) / repeatInterval)
            // After a stall, catch up by at most a few keys rather than a burst.
            let count = min(due - f.repeatsSent, 3)
            guard count > 0 else { continue }
            events += Array(repeating: .typed(cell: cell), count: count)
            fingers[id]?.repeatsSent = due
        }
        return events
    }

    private func capture(at p: Point) -> Capture {
        switch layout.region(at: p) {
        case let .slider(i): return .slider(i)
        case let .sliderButton(i): return buttons.contains(i) ? .sliderButton(i) : .slider(i)
        case let .tab(i): return .tab(i)
        case .panel: return .panel
        case nil: return .none
        }
    }

    private func lift(_ f: Finger) -> [TouchEvent] {
        if case let .sliderButton(i) = f.capture {
            return layout.region(at: f.position) == .sliderButton(i) ? [.sliderButton(index: i)] : []
        }
        if case let .tab(i) = f.capture {
            return layout.region(at: f.position) == .tab(i) ? [.tab(index: i)] : []
        }
        guard f.capture == .panel, let cell = layout.cellIndex(at: f.position, in: panel) else { return [] }
        if cell == f.cell, f.repeatsSent > 0 { return [] }   // already typed by holding
        return [.typed(cell: cell)]
    }
}
