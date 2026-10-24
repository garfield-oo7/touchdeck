import AppKit
import TouchDeckCore

/// The panels on the deck's right side: the Dev pad (first, and the default) and the
/// numpad. The Dev pad comes
/// from ~/Library/Application Support/TouchDeck/DevPad.txt (bundled default until you
/// edit it) and is re-read when the file changes.
final class PanelStore {
    static let folder = URL(fileURLWithPath: NSHomeDirectory() + "/Library/Application Support/TouchDeck")
    static let devPadFile = folder.appendingPathComponent("DevPad.txt")
    /// Stored by name so reordering panels doesn't change the selection.
    private static let selectedKey = "selectedPanelName"

    private(set) var panels: [Panel]
    private var devPadModified: Date?

    init() {
        panels = [Self.loadDevPad().panel, NumpadPanel()]
        UserDefaults.standard.removeObject(forKey: "selectedPanel")   // old index-based setting
        devPadModified = Self.modified()
    }

    var selectedIndex: Int {
        get {
            let name = UserDefaults.standard.string(forKey: Self.selectedKey) ?? DevPad.name
            return panels.firstIndex { $0.name == name } ?? 0
        }
        set { UserDefaults.standard.set(panels[newValue].name, forKey: Self.selectedKey) }
    }

    var selected: Panel { panels[selectedIndex] }

    /// Re-reads the Dev pad if its file changed since the last load.
    func reloadIfChanged() {
        let m = Self.modified()
        guard m != devPadModified else { return }
        devPadModified = m
        panels[0] = Self.loadDevPad().panel
    }

    /// Opens the Dev pad file in the default text editor, creating it from the default first.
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
