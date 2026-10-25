import Foundation


/// Parses shortcuts written in the Dev pad file: `cmd+k`, `esc`, `shift+tab`, `cmd+shift+o`.
public enum KeyNames {
    /// ANSI virtual key codes (kVK_*), by name.
    public static let codes: [String: UInt16] = {
        var c: [String: UInt16] = [
            "return": 0x24, "enter": 0x24, "tab": 0x30, "space": 0x31, "delete": 0x33,
            "backspace": 0x33, "esc": 0x35, "escape": 0x35, "forwarddelete": 0x75,
            "left": 0x7B, "right": 0x7C, "down": 0x7D, "up": 0x7E,
            "home": 0x73, "end": 0x77, "pageup": 0x74, "pagedown": 0x79,
            "-": 0x1B, "=": 0x18, "[": 0x21, "]": 0x1E, ";": 0x29, "'": 0x27,
            ",": 0x2B, ".": 0x2F, "/": 0x2C, "\\": 0x2A, "`": 0x32,
        ]
        let letters: [(Character, UInt16)] = [
            ("a", 0x00), ("s", 0x01), ("d", 0x02), ("f", 0x03), ("h", 0x04), ("g", 0x05), ("z", 0x06),
            ("x", 0x07), ("c", 0x08), ("v", 0x09), ("b", 0x0B), ("q", 0x0C), ("w", 0x0D), ("e", 0x0E),
            ("r", 0x0F), ("y", 0x10), ("t", 0x11), ("o", 0x1F), ("u", 0x20), ("i", 0x22), ("p", 0x23),
            ("l", 0x25), ("j", 0x26), ("k", 0x28), ("n", 0x2D), ("m", 0x2E),
            ("1", 0x12), ("2", 0x13), ("3", 0x14), ("4", 0x15), ("6", 0x16), ("5", 0x17),
            ("9", 0x19), ("7", 0x1A), ("8", 0x1C), ("0", 0x1D),
        ]
        for (ch, code) in letters { c[String(ch)] = code }
        return c
    }()

    static let modifiers: [String: KeyModifiers] = [
        "cmd": .command, "command": .command, "⌘": .command,
        "shift": .shift, "⇧": .shift,
        "opt": .option, "option": .option, "alt": .option, "⌥": .option,
        "ctrl": .control, "control": .control, "⌃": .control,
    ]

    /// Nil unless every part is known and exactly one is a key.
    public static func parse(_ s: String) -> KeyStroke? {
        let parts = s.lowercased().split(separator: "+", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        var mods: KeyModifiers = []
        var key: UInt16?
        for part in parts {
            if let m = modifiers[part] { mods.insert(m) }
            else if key == nil, let code = codes[part] { key = code }
            else { return nil }
        }
        return key.map { KeyStroke(keyCode: $0, modifiers: mods) }
    }
}
