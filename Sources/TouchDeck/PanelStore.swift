import AppKit
import TouchDeckCore

/// One page of the deck.
struct Screen {
    let name: String
    let panel: Panel
    let layout: DeckLayout
    /// The Controls screen: sliders and device cards, besides its button panel.
    var isControls: Bool { layout.sliderCount > 0 }
}

/// The deck's screens, in swipe order: Controls, Dev, Numpad. The deck opens on Controls.
/// The Dev pad comes from ~/Library/Application Support/TouchDeck/DevPad.txt (bundled
/// default until you edit it) and is re-read when the file changes.
final class PanelStore {
    static let folder = URL(fileURLWithPath: NSHomeDirectory() + "/Library/Application Support/TouchDeck")
    static let devPadFile = folder.appendingPathComponent("DevPad.txt")

    private(set) var screens: [Screen] = []
    /// Lines of DevPad.txt that were skipped ("line 3: unknown action …").
    private(set) var devPadErrors: [String] = []
    /// The screen the deck opens on.
    let defaultIndex = 0
    private var devPadModified: Date?

    init() {
        UserDefaults.standard.removeObject(forKey: "selectedPanel")       // older settings
        UserDefaults.standard.removeObject(forKey: "selectedPanelName")
        load()
        devPadModified = Self.modified()
    }

    private func load() {
        let result = Self.loadDevPad()
        devPadErrors = result.errors
        build(devPad: result.panel)
    }

    private func build(devPad: Panel) {
        let count = 3
        screens = [
            Screen(name: "Controls", panel: ControlsPanel(), layout: .controlsScreen(tabCount: count)),
            Screen(name: DevPad.name, panel: devPad, layout: .panelScreen(tabCount: count)),
            Screen(name: "Numpad", panel: NumpadPanel(), layout: .panelScreen(tabCount: count)),
        ]
    }

    /// Re-reads the Dev pad if its file changed since the last load.
    func reloadIfChanged() {
        let m = Self.modified()
        guard m != devPadModified else { return }
        devPadModified = m
        load()
    }

    /// Opens the Dev pad file in TextEdit, creating it from the default first.
    func editDevPad() {
        let fm = FileManager.default
        if !fm.fileExists(atPath: Self.devPadFile.path) {
            try? fm.createDirectory(at: Self.folder, withIntermediateDirectories: true)
            try? (DevPad.defaultText + "\n").write(to: Self.devPadFile, atomically: true, encoding: .utf8)
        }
        NSWorkspace.shared.open([Self.devPadFile],
                                withApplicationAt: URL(fileURLWithPath: "/System/Applications/TextEdit.app"),
                                configuration: NSWorkspace.OpenConfiguration())
    }

    private static func loadDevPad() -> (panel: ConfigPanel, errors: [String]) {
        let text = (try? String(contentsOf: devPadFile, encoding: .utf8)) ?? DevPad.defaultText
        let result = ConfigPanel.parse(name: DevPad.name, text: text)
        for e in result.errors { Log.app.error("DevPad.txt \(e, privacy: .public)") }
        return result
    }

    private static func modified() -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: devPadFile.path))?[.modificationDate] as? Date
    }
}
