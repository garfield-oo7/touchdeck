import AppKit
import TouchDeckCore

/// Owns the overlay and turns touch frames into slider changes, keystrokes, launcher
/// actions and screen changes.
final class DeckController {
    let store = PanelStore()
    /// Asks the event tap to close the deck (after a launcher action).
    var onRequestClose: () -> Void = {}
    let mic: MicControl
    private let t3: T3Link
    private let output = OutputVolumeControl()
    let controls: [Control]
    private var micIndex: Int { controls.firstIndex { $0 === mic }! }

    /// The screens for this opening of the deck, chosen by the app in front at `show()`.
    /// Kept until the next `show()`, so the indices below stay valid.
    private var screens: [DeckScreen]
    private var screenIndex: Int
    private var screen: DeckScreen { screens[screenIndex] }

    private lazy var overlay = OverlayPanel(layout: screen.layout, panel: screen.panel)
    private lazy var tracker = TouchTracker(layout: screen.layout, panel: screen.panel, buttons: buttonSliders())
    private var state = DeckState()
    private(set) var isShowing = false
    /// The cursor is disconnected from the pointing devices, so trackpad touches on the
    /// deck don't move it.
    private var cursorFrozen = false

    /// Slider values waiting to be written; flushed at most 60 times a second, since
    /// frames arrive at ~120 Hz and brightness writes aren't free.
    private var pending: [Int: Double] = [:]
    private var applied: [Int: Double] = [:]
    private var flushTimer: Timer?
    private var lastHaptic: TimeInterval = 0

    /// Top-of-deck text: how to close a toggled deck, unless a note is showing.
    private var baseHint: String?
    private var noteGeneration = 0
    /// Closing after a launcher action; cancelled if the action fails, so its note shows.
    private var pendingClose: DispatchWorkItem?

    init(murmur: MurmurLink, t3: T3Link) {
        mic = MicControl(murmur: murmur)
        self.t3 = t3
        controls = [BrightnessControl(), output, mic]
        UserDefaults.standard.removeObject(forKey: "selectedPanel")       // older settings
        UserDefaults.standard.removeObject(forKey: "selectedPanelName")
        (screens, screenIndex) = store.screens(for: nil)
        Multitouch.shared.onFrame = { [weak self] frame in self?.handle(frame) }
        ActionRunner.onFailure = { [weak self] message in self?.actionFailed(message) }
    }

    /// A launcher action failed: keep the deck open and say why.
    private func actionFailed(_ message: String) {
        guard isShowing else { return }
        pendingClose?.cancel()
        pendingClose = nil
        show(note: message)
    }

    /// Murmur's mic or state changed: retarget the mic slider and redraw.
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
        syncTrackerSliders()
        refreshDeviceInfo()
        overlay.deckView.state = state
    }

    func show(latched: Bool) {
        guard !isShowing else {
            Log.app.info("show ignored: deck already showing")
            return
        }
        isShowing = true
        Log.app.info("deck shown (\(latched ? "tapped" : "held", privacy: .public))")
        // The pad files may have been edited; devices may have come or gone.
        store.reloadIfChanged()
        (screens, screenIndex) = store.screens(for: PanelStore.frontApp())
        if let i = screens.firstIndex(where: { $0.threadSlots > 0 }) {
            t3.beginOpen(slotCount: screens[i].threadSlots)
            fillThreadTiles(i)
        }
        overlay.deckView.setScreen(layout: screen.layout, panel: screen.panel, direction: nil)
        tracker = TouchTracker(layout: screen.layout, panel: screen.panel, buttons: buttonSliders())
        // Hold-to-repeat on ⌫ follows System Settings → Keyboard → Key repeat.
        tracker.repeatDelay = NSEvent.keyRepeatDelay
        tracker.repeatInterval = max(0.02, NSEvent.keyRepeatInterval)
        mic.refresh()
        state = DeckState(sliders: controls.map(sliderState))
        syncTrackerSliders()
        state.tabs = screens.map(\.name)
        state.selectedTab = screenIndex
        refreshDeviceInfo()
        baseHint = latched ? EventTap.triggerKey.closeHint : nil
        state.hint = baseHint
        applied = [:]
        overlay.deckView.state = state
        overlay.present()
        followTrackpad()
        Multitouch.shared.listening = true
        flushTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            guard let self else { return }
            // Frames can pause while a finger rests still, so key repeat also runs here.
            self.apply(self.tracker.tick(at: Self.now()))
            self.flush()
            self.followTrackpad()   // the grace after a lift runs out between frames
        }
        showErrors()
    }

    func hide() {
        guard isShowing else { return }
        isShowing = false
        pendingClose?.cancel()
        pendingClose = nil
        Multitouch.shared.listening = false
        flushTimer?.invalidate()
        flushTimer = nil
        flush()
        if let v = applied[micIndex], let device = mic.target.device {
            Log.audio.notice("mic slider set \(device.name, privacy: .public) to \(Int((v * 100).rounded()))%")
        }
        tracker.reset()   // fingers still down when the trigger is released type nothing
        cursorFrozen = false
        CGAssociateMouseAndMouseCursorPosition(1)
        overlay.dismiss()
    }

    /// Freezes the cursor while the trackpad is in use on the deck and lets an external
    /// mouse move it otherwise. The event tap swallows the trackpad's pointer events too.
    private func followTrackpad() {
        let freeze = isShowing && Multitouch.shared.contact.isInUse(at: Self.now())
        guard freeze != cursorFrozen else { return }
        cursorFrozen = freeze
        CGAssociateMouseAndMouseCursorPosition(freeze ? 0 : 1)
    }

    /// After sleep or a screen lock the old panel can stay off full-screen Spaces (it
    /// orders in but never appears there), so make a fresh one.
    func rebuildOverlay() {
        guard !isShowing else { return }
        overlay.orderOut(nil)
        overlay = OverlayPanel(layout: screen.layout, panel: screen.panel)
    }

    private static func now() -> TimeInterval { ProcessInfo.processInfo.systemUptime }

    private func handle(_ frame: [TouchSample]) {
        guard isShowing else { return }
        followTrackpad()
        apply(tracker.process(frame, at: Self.now()))
    }

    private func apply(_ events: [TouchEvent]) {
        let startScreen = screenIndex
        for event in events {
            // A tab tap or swipe in the same frame as a key: the key's cell number belongs to
            // the screen we just left, so drop the rest of the frame.
            guard screenIndex == startScreen else { break }
            switch event {
            case let .slider(index, value):
                guard index < controls.count else { continue }
                state.sliders[index].value = value
                pending[index] = value
            case let .sliderButton(index):
                toggleMute(index)
            case let .tab(index):
                goTo(index)
            case let .swipe(next):
                goTo(screenIndex + (next ? 1 : -1))
            case let .typed(cell):
                guard screen.panel.cells.indices.contains(cell),
                      screen.panel.cells[cell].threadTile != .empty else { continue }
                if screen.forPage, screen.panel.cells[cell].isPlainKey,
                   let app = NSWorkspace.shared.frontmostApplication, BrowserPage.isTyping(in: app) {
                    show(note: Self.typingInPage)
                    continue
                }
                let action = screen.panel.cells[cell].action
                if case let .command(command) = action {
                    run(command)
                    flash(cell)
                    continue
                }
                if action.closesDeck, !screen.panel.cells[cell].staysOpen {
                    // Let the flash show, then get out of the way of the app being opened.
                    // Scheduled first, so a failing action can cancel it.
                    pendingClose?.cancel()
                    let close = DispatchWorkItem { [weak self] in self?.onRequestClose() }
                    pendingClose = close
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: close)
                    ActionRunner.run(action)
                    flash(cell)
                    continue
                }
                ActionRunner.run(action)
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

    /// Switches screens (swipe or tab); stops at the ends.
    private func goTo(_ index: Int) {
        guard index != screenIndex, screens.indices.contains(index) else { return }
        let forward = index > screenIndex
        screenIndex = index
        tracker.switchScreen(layout: screen.layout, panel: screen.panel, buttons: buttonSliders())
        syncTrackerSliders()
        overlay.deckView.setScreen(layout: screen.layout, panel: screen.panel, direction: forward)
        state.selectedTab = index
        state.highlightedCells = []
        state.flashedCells = []
        state.pressedButtons = []
        if screen.isControls { refreshDeviceInfo() }
        showErrors()
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }

    /// T3 Code's threads changed: refill the tiles in place. Every cell stays where it was,
    /// so a finger resting on the pad keeps its cell.
    func t3Changed() {
        guard isShowing, let i = screens.firstIndex(where: { $0.threadSlots > 0 }) else { return }
        fillThreadTiles(i)
        guard i == screenIndex else { return }
        tracker.refreshPanel(screen.panel)
        overlay.deckView.setScreen(layout: screen.layout, panel: screen.panel, direction: nil)
        if t3.failed { show(note: Self.t3Unavailable) }
    }

    private static let t3Unavailable = "T3 threads unavailable"
    /// A site pad's key was held back because a text field on the page has focus.
    private static let typingInPage = "A text box on the page has focus. Close the deck, click the video, then reopen"

    /// Puts the link's threads on screen `index`'s tiles.
    private func fillThreadTiles(_ index: Int) {
        screens[index].panel = T3Threads.panel(base: screens[index].panel, slots: t3.slots,
                                               environmentID: t3.environmentID ?? "")
    }

    /// Shows the first line of the screen's file that was skipped, so a typo doesn't
    /// just make a button vanish; on the T3 pad, says when its threads couldn't be read.
    private func showErrors() {
        if screen.threadSlots > 0, t3.failed, screen.errors.isEmpty { return show(note: Self.t3Unavailable) }
        guard let first = screen.errors.first else { return }
        let more = screen.errors.count > 1 ? " (+\(screen.errors.count - 1) more)" : ""
        show(note: "\(first)\(more)")
    }

    private func run(_ command: DeckCommand) {
        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
        switch command {
        case .nextInput:
            cycle(micIndex)
        case .nextOutput:
            if let i = controls.firstIndex(where: { $0 === output }) { cycle(i) }
        }
    }

    /// Icon zone under the Volume or Mic slider: mute or unmute, then redraw its icon.
    private func toggleMute(_ index: Int) {
        if let note = controls[index].toggleMute() { show(note: note) }
        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
        state.sliders[index] = sliderState(controls[index])
        state.flashedButtons.insert(index)
        overlay.deckView.state = state
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self else { return }
            self.state.flashedButtons.remove(index)
            self.overlay.deckView.state = self.state
        }
    }

    /// Menu: open the Dev pad's text file for editing.
    func editDevPad() { store.editDevPad() }

    /// Menu: open the folder of app pads.
    func openPadsFolder() { store.openPadsFolder() }

    private func buttonSliders() -> Set<Int> {
        guard screen.isControls else { return [] }
        return Set(controls.indices.filter { controls[$0].canMute })
    }

    private func sliderState(_ c: Control) -> DeckState.Slider {
        .init(name: c.name, icon: c.icon, value: c.get(), detail: c.detail, isButton: c.canMute, live: c.isLive)
    }

    /// The device in use, under the Switch mic / Switch speakers buttons.
    private func refreshDeviceInfo() {
        let panel = ControlsPanel()
        var details: [Int: String] = [:]
        if let i = panel.index(of: .nextInput) { details[i] = AudioDevice.current(input: true).map { shortDeviceName($0.name) } }
        if let i = panel.index(of: .nextOutput) { details[i] = AudioDevice.current(input: false).map { shortDeviceName($0.name) } }
        state.cellDetails = details
    }

    /// Switch mic / Switch speakers: switch device, then show the new device,
    /// its level and the cards.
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
            if self.isShowing {
                self.mic.refresh()
                self.state.sliders = self.controls.map(self.sliderState)
                self.syncTrackerSliders()
                self.refreshDeviceInfo()
            }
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

    /// Menu: sets the mic's input volume to the default sensitivity (an explicit user action).
    func resetMicSensitivity() {
        mic.refresh()
        mic.set(defaultMicSensitivity)
        guard isShowing else { return }
        pending[micIndex] = nil
        applied[micIndex] = defaultMicSensitivity
        state.sliders[micIndex] = sliderState(mic)
        syncTrackerSliders()
        overlay.deckView.state = state
    }

    /// What the tracker puts back when a slider touch turns out to be a swipe.
    private func syncTrackerSliders() {
        var values: [Int: Double] = [:]
        for (i, slider) in state.sliders.enumerated() { values[i] = slider.value }
        tracker.sliderValues = values
    }

    private func flush() {
        for (i, v) in pending {
            if let last = applied[i], abs(last - v) < 0.005, v != 0, v != 1 { continue }
            controls[i].set(v)
            applied[i] = v
            // Raising the volume unmutes the speakers, like the volume keys; only then
            // does the crossed-out icon need redrawing.
            if state.sliders[i].icon.contains(".slash"), controls[i].icon != state.sliders[i].icon {
                state.sliders[i].icon = controls[i].icon
                overlay.deckView.state = state
            }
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
