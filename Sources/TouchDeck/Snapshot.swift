import AppKit
import TouchDeckCore

enum Snapshot {
    /// Draws the deck with fake touches: the numpad, or with `devPad` the default Dev pad.
    static func render(to path: String, devPad: Bool = false) -> Bool {
        let panels: [Panel] = [ConfigPanel.parse(name: DevPad.name, text: DevPad.defaultText).panel, NumpadPanel()]
        let selected = devPad ? 0 : 1
        let panel = panels[selected]
        let layout = DeckLayout(tabCount: panels.count)
        let view = DeckView(layout: layout, panel: panel)
        view.frame = NSRect(x: 0, y: 0, width: 640, height: 400)
        view.drawsBackdrop = true

        // One finger on the volume slider at 70%, one resting on a cell ("5", or "Claude"
        // on the Dev pad), another cell just tapped, Murmur recording from the EarPods mic.
        let touched = panel.cells.firstIndex { $0.label == (devPad ? "Claude" : "5") }!
        let flashed = panel.cells.firstIndex { $0.label == (devPad ? "T3 Box" : "8") }!
        let r = layout.cellRect(panel.cells[touched], in: panel)
        var tracker = TouchTracker(layout: layout, panel: panel)
        _ = tracker.process([
            TouchSample(id: 1, x: layout.sliderRect(1).x + 0.07, y: layout.sliderY(value: 0.7), state: 4),
            TouchSample(id: 2, x: r.x + r.width / 2, y: r.y + r.height / 2, state: 4),
        ])
        view.state = DeckState(
            sliders: [
                .init(name: "Brightness", icon: "sun.max.fill", value: 0.45),
                .init(name: "Volume", icon: "speaker.wave.2.fill", value: 0.7, detail: "EarPods", canCycle: true),
                .init(name: "Mic", icon: "mic.fill", value: 0.52, detail: "EarPods", canCycle: true, live: true),
            ],
            highlightedCells: tracker.highlightedCells,
            flashedCells: [flashed],
            touches: tracker.fingers.values.map(\.position),
            hint: devPad ? "Tap ⌃ to close" : "System mic: MacBook · Murmur stays on EarPods",
            tabs: panels.map(\.name),
            selectedTab: selected)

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
