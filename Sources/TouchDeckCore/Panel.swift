/// A keystroke to synthesize. Core stays free of CoreGraphics, so this is just the
/// macOS virtual key code plus whether it is a keypad key.
public struct KeyStroke: Equatable {
    public var keyCode: UInt16
    public var numericPad: Bool
    public init(keyCode: UInt16, numericPad: Bool = false) {
        self.keyCode = keyCode; self.numericPad = numericPad
    }
}

/// What a cell does when a finger lifts inside it.
public enum CellAction: Equatable {
    /// Type a key into the frontmost app.
    case key(KeyStroke)
    /// Open a URL in Safari, switching to an existing tab whose URL starts with it.
    case safari(String)
    /// Open a URL in the default browser.
    case url(String)
    /// Open or bring forward an app, by name ("Cursor"), bundle id or path.
    case app(String)
    /// Run a shell command (zsh, in the background).
    case shell(String)
    /// Several actions, one after another (e.g. open two T3 Code tabs).
    case sequence([CellAction])
    /// Something the deck itself does (the Controls screen's buttons).
    case command(DeckCommand)

    /// Launch-type actions close a tapped-open deck; you're off to another app.
    public var closesDeck: Bool {
        switch self {
        case .key, .command: return false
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
    /// Set the mic slider's device to `defaultMicSensitivity`.
    case resetMic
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

    public init(_ label: String, _ key: KeyStroke, column: Int, row: Int, columnSpan: Int = 1, rowSpan: Int = 1,
                repeats: Bool = false) {
        self.init(label, action: .key(key), column: column, row: row, columnSpan: columnSpan, rowSpan: rowSpan,
                  repeats: repeats)
    }

    public init(_ label: String, action: CellAction, icon: String? = nil, column: Int, row: Int,
                columnSpan: Int = 1, rowSpan: Int = 1, repeats: Bool = false) {
        self.label = label; self.action = action; self.icon = icon
        self.column = column; self.row = row
        self.columnSpan = columnSpan; self.rowSpan = rowSpan
        self.repeats = repeats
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

/// The Controls screen's buttons, under the device cards:
/// ```
/// Switch mic   Switch speakers
/// Reset mic to 52%
/// ```
public struct ControlsPanel: Panel {
    public let name = "Controls"
    public let columns = 2
    public let rows = 2
    public let cells: [PanelCell] = [
        PanelCell("Switch mic", action: .command(.nextInput), column: 0, row: 0),
        PanelCell("Switch speakers", action: .command(.nextOutput), column: 1, row: 0),
        PanelCell("Reset mic to \(Int((defaultMicSensitivity * 100).rounded()))%", action: .command(.resetMic),
                  column: 0, row: 1, columnSpan: 2),
    ]

    public init() {}
}
