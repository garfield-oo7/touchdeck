import AppKit
import TouchDeckCore

/// Owns the overlay and turns touch frames into slider changes, keystrokes and
/// launcher actions.
final class DeckController {
    let store = PanelStore()
    lazy var layout = DeckLayout(tabCount: store.panels.count)
    private var panel: Panel { store.selected }
    /// Asks the event tap to close the deck (after a launcher action).
    var onRequestClose: () -> Void = {}
    let mic: MicControl
    let controls: [Control]
    private var micIndex: Int { controls.firstIndex { $0 === mic }! }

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

    /// Top-of-deck text: how to close a toggled deck, unless a note is showing.
    private var baseHint: String?
    private var noteGeneration = 0

    init(murmur: MurmurLink) {
        mic = MicControl(murmur: murmur)
        controls = [BrightnessControl(), OutputVolumeControl(), mic]
        Multitouch.shared.onFrame = { [weak self] frame in self?.handle(frame) }
    }

    /// Murmur's mic or state changed: retarget the mic slider and redraw it.
    func murmurChanged() {
        let before = mic.target.device
        mic.refresh()
        guard isShowing else { return }
        if mic.target.device != before {
            // A level dragged for the old device must not land on the new one.
            pending[micIndex] = nil
            applied[micIndex] = nil
        }
        state.sliders[micIndex] = sliderState(mic)
        overlay.deckView.state = state
    }

    func show(latched: Bool) {
        guard !isShowing else { return }
        isShowing = true
        // Devices may have come or gone since last time (AirPods connected, ...).
        store.reloadIfChanged()
        overlay.deckView.panel = panel
        tracker = TouchTracker(layout: layout, panel: panel, buttons: buttonSliders())
        // Hold-to-repeat on ⌫ follows System Settings → Keyboard → Key repeat.
        tracker.repeatDelay = NSEvent.keyRepeatDelay
        tracker.repeatInterval = max(0.02, NSEvent.keyRepeatInterval)
        mic.refresh()
        state = DeckState(sliders: controls.map(sliderState))
        state.tabs = store.panels.map(\.name)
        state.selectedTab = store.selectedIndex
        baseHint = latched ? "Tap ⌃ to close" : nil
        state.hint = baseHint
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
        if let v = applied[micIndex], let device = mic.target.device {
            Log.audio.notice("mic slider set \(device.name, privacy: .public) to \(Int((v * 100).rounded()))%")
        }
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
            case let .tab(index):
                selectPanel(index)
            case let .typed(cell):
                let action = panel.cells[cell].action
                ActionRunner.run(action)
                if action.closesDeck {
                    flash(cell)
                    // Let the flash show, then get out of the way of the app being opened.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in self?.onRequestClose() }
                    continue
                }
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
        state.pressedTabs = tracker.pressedTabs
        state.touches = tracker.fingers.values.map(\.position)
        overlay.deckView.state = state
    }

    private func selectPanel(_ index: Int) {
        guard index != store.selectedIndex, index < store.panels.count else { return }
        store.selectedIndex = index
        tracker.panel = panel
        overlay.deckView.panel = panel
        state.selectedTab = index
        state.highlightedCells = []
        state.flashedCells = []
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }

    /// Menu: open the Dev pad's text file for editing.
    func editDevPad() { store.editDevPad() }

    private func buttonSliders() -> Set<Int> {
        Set(controls.indices.filter { controls[$0].canCycle })
    }

    private func sliderState(_ c: Control) -> DeckState.Slider {
        .init(name: c.name, icon: c.icon, value: c.get(), detail: c.detail, canCycle: c.canCycle, live: c.isLive)
    }

    /// Tapped the icon zone: switch device, then show the new device and its level.
    private func cycle(_ index: Int) {
        pending[index] = nil   // don't write the old device's pending level to the new one
        let note = controls[index].cycle()
        applied[index] = nil
        if let note { show(note: note) }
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

    /// Shows `note` at the top of the deck for a few seconds.
    private func show(note: String) {
        noteGeneration += 1
        let gen = noteGeneration
        state.hint = note
        overlay.deckView.state = state
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            guard let self, self.noteGeneration == gen else { return }
            self.state.hint = self.baseHint
            self.overlay.deckView.state = self.state
        }
    }

    /// Sets the mic's input volume to the default sensitivity (an explicit user action).
    func resetMicSensitivity() {
        mic.refresh()
        mic.set(defaultMicSensitivity)
        guard isShowing else { return }
        pending[micIndex] = nil
        applied[micIndex] = defaultMicSensitivity
        state.sliders[micIndex] = sliderState(mic)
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
