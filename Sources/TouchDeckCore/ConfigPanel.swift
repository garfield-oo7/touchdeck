import Foundation

/// A panel defined by a text file, one cell per line:
///
///     # comments and blank lines are ignored
///     T3 Mac   | laptopcomputer | safari http://localhost:3773/
///     Cursor   | -              | app Cursor
///
/// Fields: label, icon, action. The icon is an SF Symbol name, `@app` for the icon of
/// the app an `app` cell opens, `@app:NAME` for another app's icon, or "-" for none. Actions: `safari URL`, `url URL`,
/// `app NAME-OR-BUNDLE-ID-OR-PATH`, `shell COMMAND`, `shortcut NAME` (Shortcuts app), `type TEXT`,
/// `send TEXT` (types it, then Return), `keys SHORTCUT` (`cmd+k`, `esc`, `shift+tab`). Several actions
/// run in order when joined with `;` (each part must start with an action name). `shell` takes the
/// rest of the line, semicolons and all, so it goes last. An action starting with `stay ` keeps
/// the deck open when tapped. Cells fill the grid left to right, top to bottom: 2 per row for
/// up to 4 cells, 3 for up to 9, else 4 (max 16). A short last row stretches to fill the pad.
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
        let result = parse(name: name, text: text, directives: [])
        return (result.panel, result.errors)
    }

    /// Parses `text` that may also hold `@NAME VALUE` lines for the names in `allowed`
    /// (an app pad's `@app`). Their values come back in file order with their line
    /// numbers; any other `@` line is an error. `leading` reads the directives and says how
    /// many empty cells start the grid (an app pad's thread tiles); they count towards the 16.
    static func parse(name: String, text: String, directives allowed: Set<String>,
                      leading: ([(line: Int, name: String, value: String)]) -> Int = { _ in 0 })
        -> (panel: ConfigPanel, directives: [(line: Int, name: String, value: String)], errors: [String]) {
        var parsed: [(line: Int, label: String, icon: String?, action: CellAction, staysOpen: Bool)] = []
        var directives: [(line: Int, name: String, value: String)] = []
        var errors: [String] = []

        for (i, raw) in text.components(separatedBy: .newlines).enumerated() {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            if line.hasPrefix("@") {
                let parts = line.dropFirst().split(maxSplits: 1, whereSeparator: \.isWhitespace)
                let key = parts.first.map(String.init) ?? ""
                let value = parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespaces) : ""
                guard allowed.contains(key.lowercased()) else {
                    errors.append("line \(i + 1): unknown directive \"@\(key)\"")
                    continue
                }
                guard !value.isEmpty else {
                    errors.append("line \(i + 1): @\(key) needs a value")
                    continue
                }
                directives.append((i + 1, key.lowercased(), value))
                continue
            }
            let fields = line.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespaces) }
            guard fields.count == 3, !fields[0].isEmpty else {
                errors.append("line \(i + 1): expected \"label | icon | action\"")
                continue
            }
            var actionText = fields[2]
            let staysOpen = actionText.range(of: #"^(?i)stay\s+"#, options: .regularExpression).map {
                actionText.removeSubrange($0)
                return true
            } ?? false
            guard let action = parseAction(actionText) else {
                errors.append("line \(i + 1): unknown action \"\(fields[2])\"")
                continue
            }
            parsed.append((i + 1, fields[0], fields[1] == "-" || fields[1].isEmpty ? nil : fields[1], action, staysOpen))
        }
        let empty = leading(directives)
        let capacity = maxCells - empty
        for c in parsed.dropFirst(capacity) {
            errors.append("line \(c.line): more than \(maxCells) cells; ignored")
        }
        let blanks = (0..<empty).map { _ in PanelCell("", action: .sequence([]), column: 0, row: 0) }
        let kept = parsed.prefix(capacity).map {
            PanelCell($0.label, action: $0.action, icon: $0.icon, column: 0, row: 0, staysOpen: $0.staysOpen)
        }
        // A short last row stretches to fill the pad, so no corner is left empty. The grid
        // is counted in units fine enough for both widths: with 3 cells, 2 per row, the
        // first two are 1 unit wide and the third is 2.
        let all = blanks + kept
        let perRow = columns(for: all.count)
        let short = all.count % perRow
        let shared = gcd(perRow, max(short, 1))
        let (fullSpan, shortSpan) = short == 0 ? (1, 1) : (short / shared, perRow / shared)
        let columns = perRow * fullSpan
        let cells = all.enumerated().map { n, c in
            var cell = c
            let span = short > 0 && n >= all.count - short ? shortSpan : fullSpan
            cell.column = (n % perRow) * span
            cell.columnSpan = span
            cell.row = n / perRow
            return cell
        }
        let rows = max(1, (cells.count + perRow - 1) / perRow)
        return (ConfigPanel(name: name, columns: columns, rows: rows, cells: cells), directives, errors)
    }

    private static func gcd(_ a: Int, _ b: Int) -> Int { b == 0 ? a : gcd(b, a % b) }

    static func parseAction(_ s: String) -> CellAction? {
        // Split on ";" only where an action name follows, so URLs keep their semicolons.
        // A shell command is everything after `shell`, so `cd x; type -a node` stays one
        // command.
        var head = Substring(s)
        var shellTail: String?
        if let r = s.range(of: #"(?i)(?:^|;)\s*shell\s"#, options: .regularExpression) {
            head = s[..<r.lowerBound]
            shellTail = s[r.lowerBound...].drop { $0 == ";" }.trimmingCharacters(in: .whitespaces)
        }
        var pieces = head.replacingOccurrences(of: #";\s*(?=(?i:safari|url|app|shortcut|type|send|keys)\s)"#,
                                               with: "\u{1F}", options: .regularExpression)
            .split(separator: "\u{1F}").map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        if let shellTail { pieces.append(shellTail) }
        if pieces.count > 1 {
            let actions = pieces.compactMap(parseSingleAction)
            return actions.count == pieces.count ? .sequence(actions) : nil
        }
        return pieces.first.flatMap(parseSingleAction)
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
        case "shortcut": return .shortcut(arg)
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
        #   shell CMD    run a shell command in the background (takes the rest of the
        #                line, so put it last when joining actions)
        #   shortcut NAME  run a shortcut from the Shortcuts app (Focus, Home, scripts);
        #                the deck stays open
        #   type TEXT    type text into the front app
        #   send TEXT    type text, then press Return (slash commands, prompts)
        #   keys KEYS    press a shortcut: cmd+k, esc, shift+tab, cmd+shift+o
        # Start the action with "stay" to keep the deck open after the tap:
        #   Next tab | arrow.right | stay keys ctrl+tab
        # Changes apply the next time the deck opens. Pads for one app go in the Pads
        # folder (menu bar: Open Pads Folder…).

        Finder     | @app              | app Finder
        Terminal   | @app              | app Terminal
        Settings   | @app              | app System Settings
        Notes      | @app              | app Notes
        Screenshot | camera.viewfinder | keys cmd+shift+5
        Lock       | lock.fill         | keys ctrl+cmd+q

        # More ideas:
        # Mail     | @app       | app Mail
        # Calendar | @app       | app Calendar
        # Docs     | book       | url https://support.apple.com/guide/mac-help/welcome/mac
        # Focus    | moon.fill  | shortcut Toggle Focus
        """
}
