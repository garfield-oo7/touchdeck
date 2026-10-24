import AppKit
import TouchDeckCore

/// Owns the overlay and turns touch frames into slider changes and keystrokes.
final class DeckController {
    let layout = DeckLayout()
    let panel: Panel = NumpadPanel()
    let controls: [Control] = [BrightnessControl(), AudioVolumeControl(input: false), AudioVolumeControl(input: true)]

    private lazy var overlay = OverlayPanel(layout: layout, panel: panel)
    private lazy var tracker = TouchTracker(layout: layout, panel: panel, buttons: buttonSliders())
    private var state = DeckState()
    private(set) var isShowing = false

    /// Slider values waiting to be written; flushed at most 60 times a second, since
    /// frames arrive at ~120 Hz and brightness writes aren't free.
    private var pending: [Int: Double] = [:]
    private var applied: [Int: Double] = [:]
    private var flushTimer: Timer?
    private var lastHaptic: TimeInterval = 0

    init() {
        Multitouch.shared.onFrame = { [weak self] frame in self?.handle(frame) }
    }

    func show(latched: Bool) {
        guard !isShowing else { return }
        isShowing = true
        // Devices may have come or gone since last time (AirPods connected, ...).
        tracker = TouchTracker(layout: layout, panel: panel, buttons: buttonSliders())
        // Hold-to-repeat on ⌫ follows System Settings → Keyboard → Key repeat.
        tracker.repeatDelay = NSEvent.keyRepeatDelay
        tracker.repeatInterval = max(0.02, NSEvent.keyRepeatInterval)
        state = DeckState(sliders: controls.map(sliderState))
        state.hint = latched ? "Tap ⌃ to close" : nil
        applied = [:]
        overlay.deckView.state = state
        overlay.present()
        // Freeze the cursor; the tap also swallows the pointer events themselves.
        CGAssociateMouseAndMouseCursorPosition(0)
        Multitouch.shared.listening = true
        flushTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            guard let self else { return }
            // Frames can pause while a finger rests still, so key repeat also runs here.
            self.apply(self.tracker.tick(at: Self.now()))
            self.flush()
        }
    }

    func hide() {
        guard isShowing else { return }
        isShowing = false
        Multitouch.shared.listening = false
        flushTimer?.invalidate()
        flushTimer = nil
        flush()
        tracker.reset()   // fingers still down when Control is released type nothing
        CGAssociateMouseAndMouseCursorPosition(1)
        overlay.dismiss()
    }

    private static func now() -> TimeInterval { ProcessInfo.processInfo.systemUptime }

    private func handle(_ frame: [TouchSample]) {
        guard isShowing else { return }
        apply(tracker.process(frame, at: Self.now()))
    }

    private func apply(_ events: [TouchEvent]) {
        for event in events {
            switch event {
            case let .slider(index, value):
                guard index < controls.count else { continue }
                state.sliders[index].value = value
                pending[index] = value
            case let .sliderButton(index):
                cycle(index)
            case let .typed(cell):
                KeySender.send(panel.cells[cell].key)
                // Repeats come 20+ times a second; one tick per 100 ms is plenty.
                if Self.now() - lastHaptic > 0.1 {
                    lastHaptic = Self.now()
                    NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                }
                flash(cell)
            }
        }
        state.highlightedCells = tracker.highlightedCells
        state.pressedButtons = tracker.pressedButtons
        state.touches = tracker.fingers.values.map(\.position)
        overlay.deckView.state = state
    }

    private func buttonSliders() -> Set<Int> {
        Set(controls.indices.filter { controls[$0].canCycle })
    }

    private func sliderState(_ c: Control) -> DeckState.Slider {
        .init(name: c.name, icon: c.icon, value: c.get(), detail: c.detail, canCycle: c.canCycle)
    }

    /// Tapped the icon zone: switch device, then show the new device and its level.
    private func cycle(_ index: Int) {
        pending[index] = nil   // don't write the old device's pending level to the new one
        controls[index].cycle()
        applied[index] = nil
        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
        state.flashedButtons.insert(index)
        overlay.deckView.state = state
        // CoreAudio applies the default-device change asynchronously.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self else { return }
            self.state.flashedButtons.remove(index)
            if self.isShowing { self.state.sliders[index] = self.sliderState(self.controls[index]) }
            self.overlay.deckView.state = self.state
        }
    }

    private func flush() {
        for (i, v) in pending {
            if let last = applied[i], abs(last - v) < 0.005, v != 0, v != 1 { continue }
            controls[i].set(v)
            applied[i] = v
        }
        pending.removeAll()
    }

    private func flash(_ cell: Int) {
        state.flashedCells.insert(cell)
        overlay.deckView.state = state
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self else { return }
            self.state.flashedCells.remove(cell)
            self.overlay.deckView.state = self.state
        }
    }
}
