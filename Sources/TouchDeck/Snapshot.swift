import AppKit
import TouchDeckCore

enum Snapshot {
    /// The app in front for each screen that can be drawn. Controls and Dev show with no
    /// app pad.
    static let fronts: [String: FrontApp?] = [
        "controls": nil,
        "dev": nil,
        "t3": FrontApp(bundleID: "com.t3tools.t3code", name: "T3 Code (Beta)"),
        "youtube": FrontApp(bundleID: "com.apple.Safari", name: "Safari", page: "https://www.youtube.com/watch?v=dQw4w9WgXcQ"),
        "numpad": FrontApp(bundleID: "com.microsoft.Excel", name: "Microsoft Excel"),
        "browser": FrontApp(bundleID: "com.apple.Safari", name: "Safari", page: "https://example.com/"),
        "keynote": FrontApp(bundleID: "com.apple.iWork.Keynote", name: "Keynote"),
        "mail": FrontApp(bundleID: "com.apple.mail", name: "Mail"),
        "powerpoint": FrontApp(bundleID: "com.microsoft.Powerpoint", name: "Microsoft PowerPoint"),
        "preview": FrontApp(bundleID: "com.apple.Preview", name: "Preview"),
    ]

    /// The cell a finger rests on, one per screen with a button panel.
    static let touchedLabels: Set = ["Terminal", "5", "Continue", "Play/Pause", "Prev match", "Copy style", "Flag",
                                     "Actual size"]

    /// Made-up threads for the T3 pad's tiles, one in each state plus an empty tile.
    static let fakeThreads: [T3Thread?] = ([
        ("Approve the database migration plan", .needsYou), ("Fix login redirect", .running),
        ("Add dark mode to the settings page and every dialog that opens from it", .running),
        ("Upgrade the build to Swift 6", .failed), ("Write release notes for 0.2", .unread),
        ("Tidy the README", .idle), ("Profile the startup path", .idle), nil,
    ] as [(String, ThreadState)?]).enumerated().map { i, t in
        t.map { T3Thread(id: "fake-\(i)", title: $0.0, state: $0.1, recency: .distantPast) }
    }

    /// Draws one screen of the deck with fake touches: "controls", "dev", "t3", "youtube",
    /// "numpad", "browser", "keynote", "mail", "powerpoint" or "preview".
    /// Uses the default pads, never the user's files.
    static func render(to path: String, screen name: String = "controls") -> Bool {
        guard let front = fronts[name.lowercased()] else {
            fputs("snapshot: unknown screen \(name)\n", stderr)
            return false
        }
        let devPad = ConfigPanel.parse(name: DevPad.name, text: DevPad.defaultText).panel
        let screens = DeckScreens.compose(front: front, devPad: devPad).screens
        guard let selected = screens.firstIndex(where: { $0.name.lowercased() == name.lowercased() }) else {
            fputs("snapshot: unknown screen \(name)\n", stderr)
            return false
        }
        let slots = screens[selected].threadSlots
        let panel = slots > 0
            ? T3Threads.panel(base: screens[selected].panel, slots: Array(fakeThreads.prefix(slots)), environmentID: "snapshot")
            : screens[selected].panel
        let layout = screens[selected].layout
        let view = DeckView(layout: layout, panel: panel)
        view.frame = NSRect(x: 0, y: 0, width: 640, height: 400)
        view.drawsBackdrop = true

        // A finger resting on the screen's first cell named here, or, on Controls, on the volume
        // slider.
        var tracker = TouchTracker(layout: layout, panel: panel)
        var samples: [TouchSample] = []
        if layout.sliderCount > 0 {
            samples.append(TouchSample(id: 1, x: layout.sliderRect(1).x + layout.sliderRect(1).width / 2,
                                       y: layout.sliderY(value: 0.25), state: 4))
        } else if let touched = panel.cells.firstIndex(where: { touchedLabels.contains($0.label) }) {
            let r = layout.cellRect(panel.cells[touched], in: panel)
            samples.append(TouchSample(id: 2, x: r.x + r.width / 2, y: r.y + r.height / 2, state: 4))
        }
        _ = tracker.process(samples)
        view.state = DeckState(
            sliders: [
                .init(name: "Brightness", icon: "sun.max.fill", value: 0.45),
                .init(name: "Volume", icon: "speaker.slash.fill", value: 0.25, detail: "EarPods", isButton: true),
                .init(name: "Mic", icon: "mic.fill", value: 0.52, detail: "EarPods", isButton: true, live: true),
            ],
            highlightedCells: tracker.highlightedCells,
            touches: tracker.fingers.values.map(\.position),
            hint: TriggerKey.control.closeHint,
            tabs: screens.map(\.name),
            selectedTab: selected,
            cellDetails: [0: "External", 1: "External Headphones"])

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
