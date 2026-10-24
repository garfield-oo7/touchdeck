import AppKit
import TouchDeckCore

enum Snapshot {
    static func render(to path: String) -> Bool {
        let layout = DeckLayout()
        let panel = NumpadPanel()
        let view = DeckView(layout: layout, panel: panel)
        view.frame = NSRect(x: 0, y: 0, width: 640, height: 400)
        view.drawsBackdrop = true

        // One finger on the volume slider at 70%, one resting on "5", "8" just typed,
        // Murmur recording from the EarPods mic (tinted icon), note after a mic switch.
        var tracker = TouchTracker(layout: layout, panel: panel)
        let five = panel.cells.firstIndex { $0.label == "5" }!
        let fiveRect = layout.cellRect(panel.cells[five], in: panel)
        _ = tracker.process([
            TouchSample(id: 1, x: layout.sliderRect(1).x + 0.07, y: layout.sliderY(value: 0.7), state: 4),
            TouchSample(id: 2, x: fiveRect.x + fiveRect.width / 2, y: fiveRect.y + fiveRect.height / 2, state: 4),
        ])
        view.state = DeckState(
            sliders: [
                .init(name: "Brightness", icon: "sun.max.fill", value: 0.45),
                .init(name: "Volume", icon: "speaker.wave.2.fill", value: 0.7, detail: "EarPods", canCycle: true),
                .init(name: "Mic", icon: "mic.fill", value: 0.52, detail: "EarPods", canCycle: true, live: true),
            ],
            highlightedCells: tracker.highlightedCells,
            flashedCells: [panel.cells.firstIndex { $0.label == "8" }!],
            touches: tracker.fingers.values.map(\.position),
            hint: "System mic: MacBook · Murmur stays on EarPods")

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
