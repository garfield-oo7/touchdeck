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
    /// Two fingers swiped sideways: go to the screen on the right (fingers moved right)
    /// or the one on the left (moved left).
    case swipe(next: Bool)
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
///
/// Sliders belong to a single finger. One lands a moment before the other in a
/// two-finger swipe, so a slider finger only takes hold after resting `sliderDelay` or
/// moving `sliderEngageDistance` up or down while alone. Once two or more fingers are
/// down, slider fingers let go, and a slider that took hold in the last
/// `sliderRevertWindow` goes back to where it was.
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
        /// Slider fingers: where and when it landed, whether it has taken hold of the
        /// slider yet, and the slider's value before it did.
        public var landed: Point = Point(x: 0, y: 0)
        public var landedAt: TimeInterval = 0
        public var engaged = false
        public var valueBefore: Double? = nil
    }

    /// Changing screens swaps the layout; see `switchScreen`.
    public private(set) var layout: DeckLayout
    /// Switching panels drops the fingers on the old grid, so they don't type on the new one.
    /// `refreshPanel` keeps them when only the cells' contents change.
    public var panel: Panel {
        get { grid }
        set {
            grid = newValue
            fingers = fingers.filter { $0.value.capture != .panel }
        }
    }
    private var grid: Panel
    /// Sliders whose icon zone acts as a button.
    public private(set) var buttons: Set<Int>
    public private(set) var fingers: [Int: Finger] = [:]
    /// Two-finger swipe: how far (in trackpad widths) the fingers must move sideways,
    /// and how much more sideways than vertical.
    public var swipeDistance = 0.12
    public var swipeRatio = 2.0
    /// Finger positions when the current set of 2+ fingers formed.
    private var swipeAnchor: [Int: Point] = [:]
    /// One swipe per gesture: set when it fires, cleared when every finger is up.
    private var swipeFired = false

    /// Slider hold: see the type's comment.
    public var sliderDelay: TimeInterval = 0.1
    public var sliderEngageDistance = 0.04
    public var sliderRevertWindow: TimeInterval = 0.6
    /// Last known slider values, so a cancelled touch can put them back. The app sets
    /// these when the deck opens or a device changes; the tracker updates them as it goes.
    public var sliderValues: [Int: Double] = [:]

    /// Key-repeat timing; the app sets these from the system keyboard settings.
    public var repeatDelay: TimeInterval = 0.4
    public var repeatInterval: TimeInterval = 0.05

    public init(layout: DeckLayout, panel: Panel, buttons: Set<Int> = []) {
        self.layout = layout
        self.grid = panel
        self.buttons = buttons
    }

    /// Swaps in `new`. When it has the same grid with every cell in the same place (the T3
    /// pad's tiles after a refresh), fingers on the panel stay and type the new cell on lift;
    /// otherwise they are dropped, as when setting `panel`.
    public mutating func refreshPanel(_ new: Panel) {
        let place = { (c: PanelCell) in [c.column, c.row, c.columnSpan, c.rowSpan] }
        if new.columns == grid.columns, new.rows == grid.rows, new.cells.map(place) == grid.cells.map(place) {
            grid = new
        } else {
            panel = new
        }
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
        swipeAnchor = [:]
        swipeFired = false
    }

    /// Fingers still down do nothing more (no slider, no key on lift).
    public mutating func cancelAll() {
        for id in fingers.keys { fingers[id]?.capture = .none }
    }

    /// Moves to another screen. Fingers still down are cancelled so they don't act on
    /// the new screen; a swipe in progress stays fired until they lift.
    public mutating func switchScreen(layout: DeckLayout, panel: Panel, buttons: Set<Int>) {
        cancelAll()
        self.layout = layout
        self.panel = panel
        self.buttons = buttons
    }

    /// Feed one multitouch frame. `now` drives key repeat (any monotonic clock).
    public mutating func process(_ frame: [TouchSample], at now: TimeInterval = 0) -> [TouchEvent] {
        var events: [TouchEvent] = []
        var seen = Set<Int>()

        for s in frame {
            seen.insert(s.id)
            if s.isTouching {
                var f = fingers[s.id] ?? Finger(capture: capture(at: s.position), position: s.position,
                                                landed: s.position, landedAt: now)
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
            } else if s.isLifting, let f = fingers.removeValue(forKey: s.id) {
                events += lift(f)
            }
        }
        // A finger that vanished from the frame has lifted too.
        for id in fingers.keys where !seen.contains(id) {
            events += lift(fingers.removeValue(forKey: id)!)
        }
        events += releaseSlidersIfSeveralFingers(at: now)
        events += detectSwipe()
        return events + tick(at: now)
    }

    /// Two or more fingers are a gesture, not a slider drag.
    private mutating func releaseSlidersIfSeveralFingers(at now: TimeInterval) -> [TouchEvent] {
        guard fingers.count >= 2 else { return [] }
        var events: [TouchEvent] = []
        for (id, f) in fingers {
            guard case let .slider(i) = f.capture else { continue }
            if f.engaged, now - f.landedAt <= sliderRevertWindow, let before = f.valueBefore {
                sliderValues[i] = before
                events.append(.slider(index: i, value: before))
            }
            fingers[id]?.capture = .none
        }
        return events
    }

    /// A lone slider finger: take hold once it has rested or moved enough, then follow it.
    private mutating func driveSliders(at now: TimeInterval) -> [TouchEvent] {
        guard fingers.count == 1, let (id, f) = fingers.first, case let .slider(i) = f.capture else { return [] }
        if !f.engaged {
            let rested = now - f.landedAt + 1e-6 >= sliderDelay
            let moved = abs(f.position.y - f.landed.y) >= sliderEngageDistance
            guard rested || moved else { return [] }
            fingers[id]?.engaged = true
            fingers[id]?.valueBefore = sliderValues[i]
        }
        let value = layout.sliderValue(y: f.position.y)
        guard sliderValues[i] != value || !f.engaged else { return [] }
        sliderValues[i] = value
        return [.slider(index: i, value: value)]
    }

    private mutating func detectSwipe() -> [TouchEvent] {
        if fingers.isEmpty {
            swipeFired = false
            swipeAnchor = [:]
            return []
        }
        guard fingers.count >= 2, !swipeFired else {
            swipeAnchor = [:]
            return []
        }
        // Re-anchor whenever the set of fingers changes (one lands or lifts).
        if Set(swipeAnchor.keys) != Set(fingers.keys) {
            swipeAnchor = fingers.mapValues(\.position)
            return []
        }
        var dx = 0.0, dy = 0.0
        for (id, f) in fingers {
            dx += f.position.x - swipeAnchor[id]!.x
            dy += f.position.y - swipeAnchor[id]!.y
        }
        dx /= Double(fingers.count)
        dy /= Double(fingers.count)
        guard abs(dx) >= swipeDistance, abs(dx) >= swipeRatio * abs(dy) else { return [] }
        swipeFired = true
        cancelAll()
        return [.swipe(next: dx > 0)]
    }

    /// Key repeats that are due. Call regularly (frames may stop while a finger rests).
    public mutating func tick(at now: TimeInterval) -> [TouchEvent] {
        // Sliders run here too, so a finger resting still takes hold after the delay.
        var events = driveSliders(at: now)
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

    private mutating func lift(_ f: Finger) -> [TouchEvent] {
        // A quick tap on a slider (alone the whole time, or it would have been released)
        // sets it where it lifted.
        if case let .slider(i) = f.capture, !f.engaged {
            let value = layout.sliderValue(y: f.position.y)
            sliderValues[i] = value
            return [.slider(index: i, value: value)]
        }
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
