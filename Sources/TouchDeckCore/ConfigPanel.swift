import Foundation

/// A panel defined by a text file, one cell per line:
///
///     # comments and blank lines are ignored
///     T3 Mac   | laptopcomputer | safari http://localhost:3773/
///     Cursor   | -              | app Cursor
///
/// Fields: label, SF Symbol name ("-" for none), action. Actions: `safari URL`,
/// `url URL`, `app NAME-OR-BUNDLE-ID-OR-PATH`, `shell COMMAND`. Cells fill a grid of
/// `columns` columns left to right, top to bottom, up to `columns × maxRows` cells.
public struct ConfigPanel: Panel {
    public let name: String
    public let columns: Int
    public let rows: Int
    public let cells: [PanelCell]

    public static let maxRows = 4

    /// Parses `text`; `errors` describes lines that were skipped ("line 3: …").
    public static func parse(name: String, text: String, columns: Int = 4) -> (panel: ConfigPanel, errors: [String]) {
        var cells: [PanelCell] = []
        var errors: [String] = []
        let capacity = columns * maxRows

        for (i, raw) in text.components(separatedBy: .newlines).enumerated() {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            let fields = line.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespaces) }
            guard fields.count == 3, !fields[0].isEmpty else {
                errors.append("line \(i + 1): expected \"label | icon | action\"")
                continue
            }
            guard let action = parseAction(fields[2]) else {
                errors.append("line \(i + 1): unknown action \"\(fields[2])\"")
                continue
            }
            guard cells.count < capacity else {
                errors.append("line \(i + 1): more than \(capacity) cells; ignored")
                continue
            }
            let n = cells.count
            cells.append(PanelCell(fields[0], action: action, icon: fields[1] == "-" || fields[1].isEmpty ? nil : fields[1],
                                   column: n % columns, row: n / columns))
        }
        let rows = max(1, (cells.count + columns - 1) / columns)
        return (ConfigPanel(name: name, columns: columns, rows: rows, cells: cells), errors)
    }

    static func parseAction(_ s: String) -> CellAction? {
        let parts = s.split(separator: " ", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return nil }
        let arg = parts[1].trimmingCharacters(in: .whitespaces)
        guard !arg.isEmpty else { return nil }
        switch parts[0].lowercased() {
        case "safari": return .safari(arg)
        case "url": return .url(arg)
        case "app": return .app(arg)
        case "shell": return .shell(arg)
        default: return nil
        }
    }
}

/// The Dev pad's starting contents, written to the user's config file on first edit.
public enum DevPad {
    public static let name = "Dev"

    public static let defaultText = """
        # TouchDeck Dev pad: one cell per line, filled 4 per row (up to 16).
        #   label | SF Symbol (or -) | action
        # Actions:
        #   safari URL   open in Safari, or switch to a tab already on that URL
        #   url URL      open in the default browser
        #   app NAME     open or bring forward an app (name, bundle id or path)
        #   shell CMD    run a shell command in the background
        # Changes apply the next time the deck opens.

        T3 Mac     | laptopcomputer            | safari http://localhost:3773/
        T3 Box     | server.rack               | safari http://100.70.46.2:3773/
        T3 App     | macwindow                 | app T3 Code (Nightly)
        Cursor     | cursorarrow.rays          | app Cursor
        Ghostty    | terminal                  | app Ghostty
        Claude     | sparkle                   | app Claude
        ChatGPT    | bubble.left.and.bubble.right | app ChatGPT
        Safari     | safari                    | app Safari

        # More ideas:
        # SSH Box  | terminal.fill             | shell open -na Ghostty --args -e ssh lostcase
        # Murmur   | mic                       | app Murmur
        """
}
