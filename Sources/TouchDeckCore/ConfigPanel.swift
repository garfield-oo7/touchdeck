import Foundation

/// A panel defined by a text file, one cell per line:
///
///     # comments and blank lines are ignored
///     T3 Mac   | laptopcomputer | safari http://localhost:3773/
///     Cursor   | -              | app Cursor
///
/// Fields: label, icon, action. The icon is an SF Symbol name, `@app` for the icon of
/// the app an `app` cell opens, `@app:NAME` for another app's icon, or "-" for none. Actions: `safari URL`, `url URL`,
/// `app NAME-OR-BUNDLE-ID-OR-PATH`, `shell COMMAND`, `type TEXT`, `send TEXT` (types it,
/// then Return), `keys SHORTCUT` (`cmd+k`, `esc`, `shift+tab`). Several actions run in order when
/// joined with `;` (each part must start with an action name). Cells fill the grid left to right,
/// top to bottom: 2 columns for up to 4 cells, 3 for up to 9, else 4 (max 16).
public struct ConfigPanel: Panel {
    public let name: String
    public let columns: Int
    public let rows: Int
    public let cells: [PanelCell]

    public static let maxCells = 16
    /// Icon value meaning "the icon of the app this cell opens".
    public static let appIcon = "@app"

    /// The app whose icon to show for an icon value: `@app` → the app the cell opens
    /// (first `app` action), `@app:NAME` → NAME. Nil for SF Symbols.
    public static func iconApp(_ icon: String, action: CellAction) -> String? {
        if icon.hasPrefix(appIcon + ":") {
            let name = icon.dropFirst(appIcon.count + 1).trimmingCharacters(in: .whitespaces)
            return name.isEmpty ? nil : name
        }
        guard icon == appIcon else { return nil }
        switch action {
        case let .app(name): return name
        case let .sequence(actions):
            for a in actions { if case let .app(name) = a { return name } }
            return nil
        default: return nil
        }
    }

    /// Columns for `count` cells: big targets when there are few.
    public static func columns(for count: Int) -> Int {
        count <= 4 ? 2 : count <= 9 ? 3 : 4
    }

    /// Parses `text`; `errors` describes lines that were skipped ("line 3: …").
    public static func parse(name: String, text: String) -> (panel: ConfigPanel, errors: [String]) {
        var parsed: [(label: String, icon: String?, action: CellAction)] = []
        var errors: [String] = []
        let capacity = maxCells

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
            guard parsed.count < capacity else {
                errors.append("line \(i + 1): more than \(capacity) cells; ignored")
                continue
            }
            parsed.append((fields[0], fields[1] == "-" || fields[1].isEmpty ? nil : fields[1], action))
        }
        let columns = columns(for: parsed.count)
        let cells = parsed.enumerated().map { n, c in
            PanelCell(c.label, action: c.action, icon: c.icon, column: n % columns, row: n / columns)
        }
        let rows = max(1, (cells.count + columns - 1) / columns)
        return (ConfigPanel(name: name, columns: columns, rows: rows, cells: cells), errors)
    }

    static func parseAction(_ s: String) -> CellAction? {
        // Split on ";" only where an action name follows, so URLs and most shell
        // commands keep their semicolons.
        let pieces = s.replacingOccurrences(of: #";\s*(?=(?i:safari|url|app|shell|type|send|keys)\s)"#, with: "\u{1F}",
                                            options: .regularExpression)
            .split(separator: "\u{1F}").map { $0.trimmingCharacters(in: .whitespaces) }
        if pieces.count > 1 {
            let actions = pieces.compactMap(parseSingleAction)
            return actions.count == pieces.count ? .sequence(actions) : nil
        }
        return parseSingleAction(s)
    }

    static func parseSingleAction(_ s: String) -> CellAction? {
        let parts = s.split(separator: " ", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return nil }
        let arg = parts[1].trimmingCharacters(in: .whitespaces)
        guard !arg.isEmpty else { return nil }
        switch parts[0].lowercased() {
        case "safari": return .safari(arg)
        case "url": return .url(arg)
        case "app": return .app(arg)
        case "shell": return .shell(arg)
        case "type": return .type(arg)
        case "send": return .send(arg)
        case "keys": return KeyNames.parse(arg).map(CellAction.key)
        default: return nil
        }
    }
}

/// The Dev pad's starting contents, written to the user's config file on first edit.
public enum DevPad {
    public static let name = "Dev"

    public static let defaultText = """
        # TouchDeck Dev pad: one cell per line, up to 16. The grid adapts: 2 per row for
        # up to 4 cells, 3 for up to 9, else 4.
        #   label | icon | action
        # Icon: an SF Symbol name, @app for the app's own icon, @app:NAME for another
        # app's icon, or - for none.
        # Actions (join several with ; to run them in order):
        #   safari URL   open in Safari, or switch to a tab already on that URL
        #   url URL      open in the default browser
        #   app NAME     open or bring forward an app (name, bundle id or path)
        #   shell CMD    run a shell command in the background
        #   type TEXT    type text into the front app
        #   send TEXT    type text, then press Return (slash commands, prompts)
        #   keys KEYS    press a shortcut: cmd+k, esc, shift+tab, cmd+shift+o
        # Changes apply the next time the deck opens.

        T3       | @app:T3 Code (Nightly) | safari http://localhost:3773/ ; safari http://100.70.46.2:3773/
        Cursor   | @app           | app Cursor
        Claude   | @app           | app Claude
        Terminal | @app           | app Terminal

        # T3 Code: these type into the focused T3 window (the message box for prompts).
        Continue | play.fill            | send Continue where you left off.
        Retry    | arrow.clockwise      | send Try again.
        Fable    | sparkles             | send Get Fable to look at this and recommend a fix. Report what it finds.
        Review   | checkmark.shield     | send Use GPT-6.1 Sol in fast mode to review the current changes. Report findings before changing anything.
        New      | plus.bubble          | keys cmd+shift+o
        Model    | cpu                  | keys cmd+shift+m
        Compact  | arrow.down.right.and.arrow.up.left | send /compact ; keys return
        Push     | arrow.up.circle      | send Commit the current changes and push them to the remote.

        # More ideas:
        # T3 Mac   | laptopcomputer | safari http://localhost:3773/
        # T3 Box   | server.rack    | safari http://100.70.46.2:3773/
        # Advisor  | lightbulb      | send /advisor
        # Tests    | testtube.2     | send Run the relevant tests and report any failures.
        # Settle   | checkmark.circle | keys cmd+shift+s
        # Palette  | command        | keys cmd+k
        # SSH Box  | terminal.fill  | shell open -na Ghostty --args -e ssh lostcase
        # Murmur   | @app           | app Murmur
        """
}
