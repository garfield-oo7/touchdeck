import Foundation

/// The key that opens the deck. Each person picks one; Control is the default.
public enum TriggerKey: String, CaseIterable {
    case control, option, rightOption, rightCommand, fn

    /// The saved choice. A missing or unknown value means Control.
    public init(stored: String?) {
        self = stored.flatMap(TriggerKey.init(rawValue:)) ?? .control
    }

    /// For menus and setup: "Tap or hold Right Option to show the deck".
    public var name: String {
        switch self {
        case .control: return "Control"
        case .option: return "Option"
        case .rightOption: return "Right Option"
        case .rightCommand: return "Right Command"
        case .fn: return "Fn (Globe)"
        }
    }

    /// Shown on a deck opened with a tap.
    public var closeHint: String {
        let glyph: String
        switch self {
        case .control: glyph = "⌃"
        case .option: glyph = "⌥"
        case .rightOption: glyph = "right ⌥"
        case .rightCommand: glyph = "right ⌘"
        case .fn: glyph = "fn"
        }
        return "Tap \(glyph) or Esc to close"
    }

    /// What the person must change for this key to work. By default macOS uses the Globe
    /// key for emoji, dictation or switching input sources.
    public var setupNote: String? {
        self == .fn ? "Set Keyboard → “Press 🌐 key to” → Do Nothing in System Settings." : nil
    }

    /// The physical keys that count as this trigger. Any other held modifier is "others".
    var keys: Set<ModifierKeys.Key> {
        switch self {
        case .control: return [.control]
        case .option: return [.leftOption, .rightOption]
        case .rightOption: return [.rightOption]
        case .rightCommand: return [.rightCommand]
        case .fn: return [.fn]
        }
    }
}

/// Which modifier keys are held, telling left Option and Command apart from right.
///
/// Modifier flags only say that *an* Option key is down, so the side comes from the key code
/// of each modifier change. Feed it modifier changes only: key presses carry flags of their
/// own (arrows and F-keys set Fn) that say nothing about what is held.
public struct ModifierKeys {
    enum Key: Hashable {
        case control, shift, fn, leftOption, rightOption, leftCommand, rightCommand
    }

    /// Option and Command: the key codes of each side and what each counts as.
    private static let sided: [(modifier: KeyModifiers, left: UInt16, right: UInt16, leftKey: Key, rightKey: Key)] = [
        (.option, 0x3A, 0x3D, .leftOption, .rightOption),
        (.command, 0x37, 0x36, .leftCommand, .rightCommand),
    ]

    private var modifiers: KeyModifiers = []
    /// Option and Command key codes seen going down and not yet up.
    private var down: Set<UInt16> = []

    public init() {}

    /// A modifier key went down or up. `modifiers` are the flags after the change.
    public mutating func flagsChanged(keyCode: UInt16, modifiers: KeyModifiers) {
        self.modifiers = modifiers
        if Self.sided.contains(where: { $0.left == keyCode || $0.right == keyCode }) {
            if down.remove(keyCode) == nil { down.insert(keyCode) }
        }
        dropReleased()
    }

    /// Starts over from a snapshot of the keyboard, e.g. after events may have been missed.
    public mutating func resync(modifiers: KeyModifiers, heldKeyCodes: Set<UInt16>) {
        self.modifiers = modifiers
        down = heldKeyCodes
        dropReleased()
    }

    /// Whether `trigger` is held, and whether any other modifier is.
    public func read(_ trigger: TriggerKey) -> (trigger: Bool, others: Bool) {
        let held = self.held
        return (!held.isDisjoint(with: trigger.keys), !held.subtracting(trigger.keys).isEmpty)
    }

    private var held: Set<Key> {
        var keys: Set<Key> = []
        if modifiers.contains(.control) { keys.insert(.control) }
        if modifiers.contains(.shift) { keys.insert(.shift) }
        if modifiers.contains(.fn) { keys.insert(.fn) }
        for s in Self.sided where modifiers.contains(s.modifier) {
            if down.contains(s.right) { keys.insert(s.rightKey) }
            // With no side recorded (a missed event), assume the left key, which never
            // triggers on its own.
            if down.contains(s.left) || !down.contains(s.right) { keys.insert(s.leftKey) }
        }
        return keys
    }

    /// Once a modifier's flag is clear, neither of its keys is down, whatever was missed.
    private mutating func dropReleased() {
        down = down.filter { code in
            Self.sided.contains { ($0.left == code || $0.right == code) && modifiers.contains($0.modifier) }
        }
    }
}
