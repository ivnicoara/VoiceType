import AppKit

/// The key (or key combination) that starts dictation, recorded by the user in Settings.
/// Either a lone modifier key (fn, right ⌥, …) or a regular key with optional modifiers (F5, ⌃Space, …).
struct Shortcut: Codable, Equatable {
    let keyCode: UInt16
    /// CGEventFlags bits for ⌘⌥⌃⇧ that must be held with the key. Always 0 for a lone modifier.
    let modifiers: UInt64
    let isModifierOnly: Bool
    let displayName: String

    static let defaultsKey = "shortcut"
    static let modifierMask = CGEventFlags.maskCommand.rawValue | CGEventFlags.maskAlternate.rawValue
        | CGEventFlags.maskControl.rawValue | CGEventFlags.maskShift.rawValue

    private static let modifierKeys: [UInt16: (name: String, flag: CGEventFlags)] = [
        54: ("right ⌘", .maskCommand), 55: ("left ⌘", .maskCommand),
        56: ("left ⇧", .maskShift), 60: ("right ⇧", .maskShift),
        58: ("left ⌥", .maskAlternate), 61: ("right ⌥", .maskAlternate),
        59: ("left ⌃", .maskControl), 62: ("right ⌃", .maskControl),
        63: ("fn", .maskSecondaryFn),
    ]

    private static let functionKeys: [UInt16: String] = [
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
        101: "F9", 109: "F10", 103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15",
        106: "F16", 64: "F17", 79: "F18", 80: "F19", 90: "F20",
    ]

    private static let namedKeys: [UInt16: String] = [
        49: "Space", 36: "Return", 48: "Tab", 51: "Delete", 117: "Fwd Delete", 53: "Esc",
        123: "←", 124: "→", 125: "↓", 126: "↑", 115: "Home", 119: "End", 116: "Page Up", 121: "Page Down",
    ]

    // MARK: Storage

    /// The event tap reads this on every key press, so keep it in memory instead of decoding each time.
    private static var cache: Shortcut?

    static var current: Shortcut {
        if let cache { return cache }
        let loaded = decode(UserDefaults.standard.data(forKey: defaultsKey)) ?? legacy
        cache = loaded
        return loaded
    }

    /// Earlier versions stored a key picked from a list under "hotkeyKeyCode".
    private static var legacy: Shortcut {
        let old = UInt16(clamping: UserDefaults.standard.integer(forKey: "hotkeyKeyCode"))
        return modifierOnly(keyCode: old) ?? modifierOnly(keyCode: 61)!
    }

    static func decode(_ data: Data?) -> Shortcut? {
        guard let data, !data.isEmpty else { return nil }
        return try? JSONDecoder().decode(Shortcut.self, from: data)
    }

    func save() {
        Shortcut.cache = self
        UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: Shortcut.defaultsKey)
    }

    // MARK: Building from key presses

    static func isModifierKey(_ keyCode: UInt16) -> Bool { modifierKeys[keyCode] != nil }

    static func modifierOnly(keyCode: UInt16) -> Shortcut? {
        guard let key = modifierKeys[keyCode] else { return nil }
        return Shortcut(keyCode: keyCode, modifiers: 0, isModifierOnly: true, displayName: key.name)
    }

    static func fromKeyDown(_ event: NSEvent) -> Shortcut {
        let flags = event.modifierFlags
        var raw: UInt64 = 0
        var symbols = ""
        if flags.contains(.control) { raw |= CGEventFlags.maskControl.rawValue; symbols += "⌃" }
        if flags.contains(.option) { raw |= CGEventFlags.maskAlternate.rawValue; symbols += "⌥" }
        if flags.contains(.shift) { raw |= CGEventFlags.maskShift.rawValue; symbols += "⇧" }
        if flags.contains(.command) { raw |= CGEventFlags.maskCommand.rawValue; symbols += "⌘" }

        let keyName = functionKeys[event.keyCode]
            ?? namedKeys[event.keyCode]
            ?? event.charactersIgnoringModifiers?.uppercased().nilIfBlank
            ?? "key \(event.keyCode)"
        return Shortcut(keyCode: event.keyCode, modifiers: raw, isModifierOnly: false, displayName: symbols + keyName)
    }

    var modifierFlag: CGEventFlags? { Shortcut.modifierKeys[keyCode]?.flag }

    /// A bare letter, number or symbol key gets swallowed by the shortcut, so it stops typing everywhere.
    var blocksTyping: Bool {
        !isModifierOnly && modifiers == 0 && Shortcut.functionKeys[keyCode] == nil
    }
}

private extension String {
    var nilIfBlank: String? { trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : self }
}
