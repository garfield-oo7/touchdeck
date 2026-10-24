import AppKit
import TouchDeckCore

enum Snapshot {
    /// Draws one screen of the deck with fake touches: "controls", "dev" or "numpad".
    static func render(to path: String, screen name: String = "dev") -> Bool {
        let devPad = ConfigPanel.parse(name: DevPad.name, text: DevPad.defaultText).panel
        let screens: [(String, Panel, DeckLayout)] = [
            ("Controls", ControlsPanel(), .controlsScreen(tabCount: 3)),
            (DevPad.name, devPad, .panelScreen(tabCount: 3)),
            ("Numpad", NumpadPanel(), .panelScreen(tabCount: 3)),
        ]
        guard let selected = screens.firstIndex(where: { $0.0.lowercased() == name.lowercased() }) else {
            fputs("snapshot: unknown screen \(name)\n", stderr)
            return false
        }
        let (_, panel, layout) = screens[selected]
        let view = DeckView(layout: layout, panel: panel)
        view.frame = NSRect(x: 0, y: 0, width: 640, height: 400)
        view.drawsBackdrop = true

        // A finger resting on a cell (Claude, 5) or, on Controls, on the volume slider.
        var tracker = TouchTracker(layout: layout, panel: panel)
        var samples: [TouchSample] = []
        if layout.sliderCount > 0 {
            samples.append(TouchSample(id: 1, x: layout.sliderRect(1).x + layout.sliderRect(1).width / 2,
                                       y: layout.sliderY(value: 0.25), state: 4))
        } else if let touched = panel.cells.firstIndex(where: { $0.label == "Claude" || $0.label == "5" }) {
            let r = layout.cellRect(panel.cells[touched], in: panel)
            samples.append(TouchSample(id: 2, x: r.x + r.width / 2, y: r.y + r.height / 2, state: 4))
        }
        _ = tracker.process(samples)
        let micUID = "AppleUSBAudioEngine:EarPods:2"
        let earpods = AudioDeviceInfo(id: 1, uid: micUID, name: "EarPods Microphone")
        let murmur = MurmurStatus(state: .listening, microphoneName: earpods.name, microphoneUID: micUID,
                                  microphoneSetting: "auto")
        view.state = DeckState(
            sliders: [
                .init(name: "Brightness", icon: "sun.max.fill", value: 0.45),
                .init(name: "Volume", icon: "speaker.wave.2.fill", value: 0.25, detail: "EarPods", canCycle: true),
                .init(name: "Mic", icon: "mic.fill", value: 0.52, detail: "EarPods", canCycle: true, live: true),
            ],
            highlightedCells: tracker.highlightedCells,
            touches: tracker.fingers.values.map(\.position),
            hint: "Tap ⌃ to close",
            tabs: screens.map(\.0),
            selectedTab: selected,
            cards: deviceCards(mic: MicTarget(device: earpods, source: .murmur), murmur: murmur,
                               systemInput: AudioDeviceInfo(id: 2, uid: "BuiltInMicrophoneDevice",
                                                            name: "MacBook Pro Microphone")),
            cellDetails: [0: "MacBook → EarPods", 1: "EarPods → MacBook"])

        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return false }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let png = rep.representation(using: .png, properties: [:]) else { return false }
        do {
            try png.write(to: URL(fileURLWithPath: path))
            print("wrote \(path)")
            return true
        } catch {
            fputs("snapshot: \(error)\n", stderr)
            return false
        }
    }
}
