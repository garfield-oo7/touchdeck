import AppKit
import TouchDeckCore

/// Reads the pad files the deck's screens come from, and re-reads them when they change.
/// The Dev pad is ~/Library/Application Support/TouchDeck/DevPad.txt (bundled default
/// until you edit it); app pads are the `.txt` files in its `Pads` folder.
final class PanelStore {
    static let folder = URL(fileURLWithPath: NSHomeDirectory() + "/Library/Application Support/TouchDeck")
    static let devPadFile = folder.appendingPathComponent("DevPad.txt")
    static let padsFolder = folder.appendingPathComponent("Pads")

    private var devPad: (panel: ConfigPanel, errors: [String])
    /// Pads from the Pads folder; errors carry the file name ("T3.txt line 3: …").
    private(set) var userPads: [AppPad]
    private var stamps: [String: Date]

    init() {
        stamps = Self.stamps()
        devPad = Self.loadDevPad()
        userPads = Self.loadPads()
    }

    /// The screens for `front`, in swipe order, and the one the deck opens on.
    func screens(for front: FrontApp?) -> (screens: [DeckScreen], opening: Int) {
        DeckScreens.compose(front: front, devPad: devPad.panel, devPadErrors: devPad.errors, userPads: userPads)
    }

    /// The app in front, from the deck's point of view (TouchDeck itself never is), with
    /// the page it shows if it's a browser.
    static func frontApp() -> FrontApp? {
        NSWorkspace.shared.frontmostApplication.map {
            FrontApp(bundleID: $0.bundleIdentifier, name: $0.localizedName, page: BrowserPage.address(of: $0))
        }
    }

    /// Re-reads the pad files if any was added, removed or changed since the last load.
    func reloadIfChanged() {
        let s = Self.stamps()
        guard s != stamps else { return }
        stamps = s
        devPad = Self.loadDevPad()
        userPads = Self.loadPads()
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

    /// Opens the Pads folder in Finder, creating it and writing any default pad it lacks
    /// (`AppPad.defaultTexts`).
    func openPadsFolder() {
        try? FileManager.default.createDirectory(at: Self.padsFolder, withIntermediateDirectories: true)
        for (name, text) in AppPad.defaultTexts {
            let file = Self.padsFolder.appendingPathComponent(name + ".txt")
            guard !FileManager.default.fileExists(atPath: file.path) else { continue }
            try? (text + "\n").write(to: file, atomically: true, encoding: .utf8)
        }
        NSWorkspace.shared.open(Self.padsFolder)
    }

    private static func loadDevPad() -> (panel: ConfigPanel, errors: [String]) {
        let text = (try? String(contentsOf: devPadFile, encoding: .utf8)) ?? DevPad.defaultText
        let result = ConfigPanel.parse(name: DevPad.name, text: text)
        let errors = result.errors.map { "DevPad.txt \($0)" }
        for e in errors { Log.app.error("\(e, privacy: .public)") }
        return (result.panel, errors)
    }

    private static func loadPads() -> [AppPad] {
        padFiles().compactMap { url in
            guard let text = try? String(contentsOf: url, encoding: .utf8) else {
                Log.app.error("can't read \(url.path, privacy: .public)")
                return nil
            }
            var pad = AppPad.parse(name: url.deletingPathExtension().lastPathComponent, text: text)
            pad.errors = pad.errors.map { "\(url.lastPathComponent) \($0)" }
            for e in pad.errors { Log.app.error("\(e, privacy: .public)") }
            return pad
        }
    }

    private static func padFiles() -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(at: padsFolder, includingPropertiesForKeys: nil,
                                                                  options: .skipsHiddenFiles)) ?? []
        return files.filter { $0.pathExtension.lowercased() == "txt" }
    }

    /// Modification date of every file the screens come from, by path.
    private static func stamps() -> [String: Date] {
        var stamps: [String: Date] = [:]
        for url in [devPadFile] + padFiles() {
            stamps[url.path] = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
        }
        return stamps
    }
}
