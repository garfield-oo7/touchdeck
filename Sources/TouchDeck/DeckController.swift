import AppKit
import TouchDeckCore

/// Owns the overlay and turns touch frames into slider changes and keystrokes.
final class DeckController {
    let layout = DeckLayout()
    let panel: Panel = NumpadPanel()
    let controls: [Control] = [BrightnessControl(), AudioVolumeControl(input: false), AudioVolumeControl(input: true)]

    private lazy var overlay = OverlayPanel(layout: layout, panel: panel)
    private lazy var tracker = TouchTracker(layout: layout, panel: panel)
    private var state = DeckState()
    private(set) var isShowing = false

    /// Slider values waiting to be written; flushed at most 60 times a second, since
    /// frames arrive at ~120 Hz and brightness writes aren't free.
    private var pending: [Int: Double] = [:]
    private var applied: [Int: Double] = [:]
    private var flushTimer: Timer?

    init() {
        Multitouch.shared.onFrame = { [weak self] frame in self?.handle(frame) }
    }

    func show() {
        guard !isShowing else { return }
        isShowing = true
        tracker.reset()
        state = DeckState(sliders: controls.map { .init(name: $0.name, icon: $0.icon, value: $0.get()) })
        applied = [:]
        overlay.deckView.state = state
        overlay.present()
        // Freeze the cursor; the tap also swallows the pointer events themselves.
        CGAssociateMouseAndMouseCursorPosition(0)
        Multitouch.shared.listening = true
        flushTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.flush() }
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

    private func handle(_ frame: [TouchSample]) {
        guard isShowing else { return }
        for event in tracker.process(frame) {
            switch event {
            case let .slider(index, value):
                guard index < controls.count else { continue }
                state.sliders[index].value = value
                pending[index] = value
            case let .typed(cell):
                KeySender.send(panel.cells[cell].key)
                NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                flash(cell)
            }
        }
        state.highlightedCells = tracker.highlightedCells
        state.touches = tracker.fingers.values.map(\.position)
        overlay.deckView.state = state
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
