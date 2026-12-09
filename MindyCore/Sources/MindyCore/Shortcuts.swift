import Foundation

/// A key and its modifiers. `key` is the key event's `charactersIgnoringModifiers`, which has
/// Shift applied, so ⌘⇧S is "S" with ⌘ and, on a Turkish Q keyboard, ⌘⇧4 is "+" with ⌘. A
/// key that types no text keeps Shift among its modifiers.
public struct Shortcut: Codable, Hashable, Sendable {
    public struct Modifiers: OptionSet, Codable, Hashable, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let command = Modifiers(rawValue: 1)
        public static let option = Modifiers(rawValue: 2)
        public static let control = Modifiers(rawValue: 4)
        public static let shift = Modifiers(rawValue: 8)
    }

    public static let tab = "\t"
    /// What Tab gives with Shift.
    static let backtab = "\u{19}"
    public static let `return` = "\r"
    static let enter = "\u{3}"
    public static let delete = "\u{7F}"
    public static let forwardDelete = "\u{F728}"
    public static let escape = "\u{1B}"
    static let arrows: Set<String> = ["\u{F700}", "\u{F701}", "\u{F702}", "\u{F703}"]

    public let key: String
    public let modifiers: Modifiers

    public init(key: String, modifiers: Modifiers = []) {
        self.key = key
        self.modifiers = key.typesText ? modifiers.subtracting(.shift) : modifiers
    }

    /// `NSMenuItem` names Delete and Forward Delete with other characters than a key event.
    private static let menuKeys = [delete: "\u{8}", forwardDelete: "\u{7F}"]

    /// A menu item gives Shift on a letter either as a capital or in its modifiers, as
    /// AppKit's Show Colors does ("c" with ⌘⇧). Shift on any other key that types is kept
    /// only in a capital.
    public init(menuKey: String, modifiers: Modifiers) {
        let key = Self.menuKeys.first { $0.value == menuKey }?.key ?? menuKey
        self.init(key: modifiers.contains(.shift) && key.typesText ? key.uppercased() : key, modifiers: modifiers)
    }

    public var menuKey: String {
        Self.menuKeys[key] ?? key
    }

    /// Keys a text field needs for itself.
    var isTextFieldKey: Bool {
        [Self.tab, Self.backtab, Self.return, Self.enter, Self.delete, Self.forwardDelete].contains(key) || Self.arrows.contains(key)
    }

    /// As a menu shows it: Shift is shown for a capital letter too.
    public var title: String {
        let shown = key.typesText && key.lowercased() != key ? modifiers.union(.shift) : modifiers
        let symbols: [(Modifiers, String)] = [(.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
        return symbols.filter { shown.contains($0.0) }.map(\.1).joined() + Self.name(of: key)
    }

    private static func name(of key: String) -> String {
        let names = [tab: "⇥", backtab: "⇥", `return`: "↩", enter: "⌤", delete: "⌫", forwardDelete: "⌦", " ": "Space",
                     "\u{F700}": "↑", "\u{F701}": "↓", "\u{F702}": "←", "\u{F703}": "→",
                     "\u{F729}": "↖", "\u{F72B}": "↘", "\u{F72C}": "⇞", "\u{F72D}": "⇟"]
        if let name = names[key] {
            return name
        }
        if let scalar = key.unicodeScalars.first, key.unicodeScalars.count == 1, (0xF704...0xF71A).contains(scalar.value) {
            return "F\(scalar.value - 0xF703)"
        }
        return key.uppercased()
    }
}

extension String {
    /// A printable character, which typing it would put in a title.
    var typesText: Bool {
        guard count == 1, let scalar = unicodeScalars.first else { return false }
        return !CharacterSet.controlCharacters.contains(scalar) && !(0xF700...0xF8FF).contains(scalar.value)
    }
}

public enum ShortcutRejection: Error, Equatable {
    /// Esc cancels everywhere on the Mac.
    case reserved
    /// Without ⌘ or ⌃ the key types a character: on the canvas it would start a title.
    case typesText
    /// Tab, Return, Enter, Delete and the arrows alone are left to text fields, except on the canvas.
    case takesTextFieldKey
    case taken(by: String)
}

/// Every command a shortcut can be given to, its default, and the ones the user chose.
public struct Shortcuts: Equatable, Sendable {
    public struct Command: Hashable, Sendable {
        public let id: String
        public let title: String
        /// Handled by the canvas rather than the menu, so it may take a text field's key.
        public let isCanvas: Bool
        public let defaultShortcut: Shortcut?

        public init(id: String, title: String, isCanvas: Bool, defaultShortcut: Shortcut?) {
            self.id = id
            self.title = title
            self.isCanvas = isCanvas
            self.defaultShortcut = defaultShortcut
        }
    }

    public let commands: [Command]
    /// Only the commands the user changed. Nil is a shortcut the user took away.
    public private(set) var chosen: [String: Shortcut?] = [:]

    public init(commands: [Command]) {
        self.commands = commands
    }

    /// When commands come with the same default, the first of them keeps it and the later
    /// ones come without one. Returns those later ones as they came, too.
    public static func firstKeepsEachDefault(_ commands: [Command]) -> (commands: [Command], cleared: [Command]) {
        var taken: Set<Shortcut> = []
        var cleared: [Command] = []
        let kept = commands.map { command in
            guard let shortcut = command.defaultShortcut, !taken.insert(shortcut).inserted else { return command }
            cleared.append(command)
            return Command(id: command.id, title: command.title, isCanvas: command.isCanvas, defaultShortcut: nil)
        }
        return (kept, cleared)
    }

    public func shortcut(of id: String) -> Shortcut? {
        chosen[id] ?? commands.first { $0.id == id }!.defaultShortcut
    }

    public func command(holding shortcut: Shortcut) -> Command? {
        commands.first { self.shortcut(of: $0.id) == shortcut }
    }

    /// `others` are the shortcuts of menu items that are not commands here, by title, such
    /// as the ones macOS adds to the Edit menu.
    public mutating func set(_ shortcut: Shortcut?, for id: String, others: [String: Shortcut] = [:]) throws(ShortcutRejection) {
        let changed = commands.first { $0.id == id }!
        if let shortcut {
            if shortcut.key == Shortcut.escape {
                throw .reserved
            }
            if shortcut.key.typesText, shortcut.modifiers.isDisjoint(with: [.command, .control]) {
                throw .typesText
            }
            if shortcut.isTextFieldKey, shortcut.modifiers.isDisjoint(with: [.command, .control, .option]), !changed.isCanvas {
                throw .takesTextFieldKey
            }
            if let holder = command(holding: shortcut), holder.id != id {
                throw .taken(by: holder.title)
            }
            if let holder = others.first(where: { $0.value == shortcut }) {
                throw .taken(by: holder.key)
            }
        }
        chosen[id] = shortcut == changed.defaultShortcut ? nil : .some(shortcut)
    }

    /// Turned down like `set(_:for:others:)` when another command now holds the default.
    public mutating func restoreDefault(of id: String, others: [String: Shortcut] = [:]) throws(ShortcutRejection) {
        try set(commands.first { $0.id == id }!.defaultShortcut, for: id, others: others)
    }

    public mutating func restoreAllDefaults() {
        chosen = [:]
    }

    private struct File: Codable {
        let version: Int
        let chosen: [String: Shortcut?]
    }

    public func data() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        return try encoder.encode(File(version: 1, chosen: chosen))
    }

    /// Commands the file names that are no longer here are left out.
    public init(commands: [Command], data: Data) throws {
        self.init(commands: commands)
        let file = try JSONDecoder().decode(File.self, from: data)
        let ids = Set(commands.map(\.id))
        chosen = file.chosen.filter { ids.contains($0.key) }
    }
}
