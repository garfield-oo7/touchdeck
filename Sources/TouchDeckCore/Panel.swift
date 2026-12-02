/// Modifier keys, either held for a synthesized keystroke (⌘K, ⇧⇥, …) or seen held on the
/// keyboard. Pads never produce `fn`; it exists for reading the keyboard.
public struct KeyModifiers: OptionSet, Equatable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }
    public static let command = KeyModifiers(rawValue: 1)
    public static let shift = KeyModifiers(rawValue: 2)
    public static let option = KeyModifiers(rawValue: 4)
    public static let control = KeyModifiers(rawValue: 8)
    public static let fn = KeyModifiers(rawValue: 16)
}

/// A keystroke to synthesize. Core stays free of CoreGraphics, so this is just the
/// macOS virtual key code, whether it is a keypad key, and any modifiers.
public struct KeyStroke: Equatable {
    public var keyCode: UInt16
    public var numericPad: Bool
    public var modifiers: KeyModifiers
    public init(keyCode: UInt16, numericPad: Bool = false, modifiers: KeyModifiers = []) {
        self.keyCode = keyCode; self.numericPad = numericPad; self.modifiers = modifiers
    }
}

/// What a cell does when a finger lifts inside it.
public enum CellAction: Equatable {
    /// Type a key into the frontmost app.
    case key(KeyStroke)
    /// Type text into the frontmost app (e.g. a prompt into T3's message box).
    case type(String)
    /// Type text, then press Return: a slash command or a ready-made prompt.
    case send(String)
    /// Open a URL in Safari, switching to an existing tab whose URL starts with it.
    case safari(String)
    /// Open a URL in the default browser.
    case url(String)
    /// Open or bring forward an app, by name ("Cursor"), bundle id or path.
    case app(String)
    /// Run a shell command (zsh, in the background).
    case shell(String)
    /// Run a shortcut from the Shortcuts app, by name.
    case shortcut(String)
    /// Several actions, one after another (e.g. open two T3 Code tabs).
    case sequence([CellAction])
    /// Something the deck itself does (the Controls screen's buttons).
    case command(DeckCommand)

    /// Launch-type actions close a tapped-open deck; you're off to another app. So do
    /// typed text, prompts and shortcuts (⌘⇧M opens a picker you'll want to use). Plain
    /// keys (the numpad), deck commands and shortcuts (mostly toggles, such as a Focus)
    /// keep it open.
    public var closesDeck: Bool {
        switch self {
        case let .key(key): return !key.modifiers.isEmpty
        case .command, .shortcut: return false
        case let .sequence(actions): return actions.contains { $0.closesDeck }
        default: return true
        }
    }
}

/// Deck actions for the Controls screen's buttons.
public enum DeckCommand: Equatable {
    /// "Switch mic": the system input moves to the next real mic.
    case nextInput
    /// "Switch speakers": the system output moves to the next device.
    case nextOutput
}

/// A cell in a panel grid. Rows count from the top (row 0 is the top row).
public struct PanelCell: Equatable {
    public var label: String
    public var action: CellAction
    /// SF Symbol drawn above the label, if any.
    public var icon: String?
    public var column: Int
    public var row: Int
    public var columnSpan: Int
    public var rowSpan: Int
    /// Keeps typing while a finger rests on it, like holding a key down.
    public var repeats: Bool
    /// Keeps the deck open after a tap, whatever `action.closesDeck` says (`stay` in a pad
    /// file), for a button you press several times in a row.
    public var staysOpen: Bool
    /// Set on the T3 pad's thread tiles: the thread's state, or an empty tile.
    public var threadTile: ThreadTile? = nil

    public init(_ label: String, _ key: KeyStroke, column: Int, row: Int, columnSpan: Int = 1, rowSpan: Int = 1,
                repeats: Bool = false) {
        self.init(label, action: .key(key), column: column, row: row, columnSpan: columnSpan, rowSpan: rowSpan,
                  repeats: repeats)
    }

    public init(_ label: String, action: CellAction, icon: String? = nil, column: Int, row: Int,
                columnSpan: Int = 1, rowSpan: Int = 1, repeats: Bool = false, staysOpen: Bool = false) {
        self.label = label; self.action = action; self.icon = icon
        self.column = column; self.row = row
        self.columnSpan = columnSpan; self.rowSpan = rowSpan
        self.repeats = repeats
        self.staysOpen = staysOpen
    }

    /// A key a web page may take as its own shortcut: no Command or Control held.
    public var isPlainKey: Bool {
        guard case let .key(k) = action else { return false }
        return k.modifiers.isDisjoint(with: [.command, .control])
    }

    /// The keystroke, for key cells.
    public var key: KeyStroke? {
        if case let .key(k) = action { return k }
        return nil
    }

    public func covers(column c: Int, row r: Int) -> Bool {
        c >= column && c < column + columnSpan && r >= row && r < row + rowSpan
    }
}

/// The right-hand side of the deck. The numpad is the first one; others (media keys,
/// app launchers, ...) only need a different grid of cells.
public protocol Panel {
    var name: String { get }
    var columns: Int { get }
    var rows: Int { get }
    var cells: [PanelCell] { get }
}

/// Keypad virtual key codes (kVK_ANSI_Keypad*), so digits work on any keyboard layout.
public enum KeyCode {
    public static let keypad: [Character: UInt16] = [
        "0": 0x52, "1": 0x53, "2": 0x54, "3": 0x55, "4": 0x56,
        "5": 0x57, "6": 0x58, "7": 0x59, "8": 0x5B, "9": 0x5C,
        ".": 0x41,
    ]
    public static let returnKey: UInt16 = 0x24
    public static let delete: UInt16 = 0x33
}

/// ```
/// 7 8 9 ⌫
/// 4 5 6 ⌫
/// 1 2 3 ⏎
/// 0 0 . ⏎
/// ```
public struct NumpadPanel: Panel {
    public let name = "Numpad"
    public let columns = 4
    public let rows = 4
    public let cells: [PanelCell]

    public init() {
        func digit(_ d: Character, _ c: Int, _ r: Int, span: Int = 1) -> PanelCell {
            PanelCell(String(d), KeyStroke(keyCode: KeyCode.keypad[d]!, numericPad: true),
                      column: c, row: r, columnSpan: span)
        }
        cells = [
            digit("7", 0, 0), digit("8", 1, 0), digit("9", 2, 0),
            digit("4", 0, 1), digit("5", 1, 1), digit("6", 2, 1),
            digit("1", 0, 2), digit("2", 1, 2), digit("3", 2, 2),
            digit("0", 0, 3, span: 2), digit(".", 2, 3),
            PanelCell("⌫", KeyStroke(keyCode: KeyCode.delete), column: 3, row: 0, rowSpan: 2, repeats: true),
            PanelCell("⏎", KeyStroke(keyCode: KeyCode.returnKey), column: 3, row: 2, rowSpan: 2),
        ]
    }
}

/// The Controls screen's buttons, beside the sliders:
/// ```
/// Switch mic
/// Switch speakers
/// ```
/// Muting is the icon button under the Volume and Mic sliders.
public struct ControlsPanel: Panel {
    public let name = "Controls"
    public let columns = 1
    public let rows = 2
    public let cells: [PanelCell] = [
        PanelCell("Switch mic", action: .command(.nextInput), column: 0, row: 0),
        PanelCell("Switch speakers", action: .command(.nextOutput), column: 0, row: 1),
    ]

    /// Index of the button that runs `command`.
    public func index(of command: DeckCommand) -> Int? {
        cells.firstIndex { $0.action == .command(command) }
    }

    public init() {}
}
