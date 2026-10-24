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
}

/// Turns raw multitouch frames into deck events.
///
/// Each finger is captured by whatever it first touched: a slider finger keeps driving
/// that slider even if it drifts sideways, and a panel finger types the cell it is over
/// when it lifts (using its last touching position, not the noisy break-touch one).
public struct TouchTracker {
    public enum Capture: Equatable {
        case slider(Int)
        case panel
        case none
    }

    public struct Finger: Equatable {
        public var capture: Capture
        public var position: Point
    }

    public let layout: DeckLayout
    public let panel: Panel
    public private(set) var fingers: [Int: Finger] = [:]

    public init(layout: DeckLayout, panel: Panel) {
        self.layout = layout
        self.panel = panel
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

    public mutating func process(_ frame: [TouchSample]) -> [TouchEvent] {
        var events: [TouchEvent] = []
        var seen = Set<Int>()

        for s in frame {
            seen.insert(s.id)
            if s.isTouching {
                var f = fingers[s.id] ?? Finger(capture: capture(at: s.position), position: s.position)
                f.position = s.position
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
        return events
    }

    private func capture(at p: Point) -> Capture {
        switch layout.region(at: p) {
        case let .slider(i): return .slider(i)
        case .panel: return .panel
        case nil: return .none
        }
    }

    private func lift(_ f: Finger) -> [TouchEvent] {
        guard f.capture == .panel, let cell = layout.cellIndex(at: f.position, in: panel) else { return [] }
        return [.typed(cell: cell)]
    }
}
