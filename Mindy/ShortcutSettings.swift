import AppKit
import MindyCore

/// The keys the canvas handles itself rather than through the menu.
enum CanvasCommand: String, CaseIterable {
    case addNode, addSiblingNode, deleteNode

    var id: String { "canvas.\(rawValue)" }

    var command: Shortcuts.Command {
        let (title, key) = switch self {
        case .addNode: ("Add Node", Shortcut.tab)
        case .addSiblingNode: ("Add Sibling Node", Shortcut.return)
        case .deleteNode: ("Delete Node", Shortcut.delete)
        }
        return Shortcuts.Command(id: id, title: "Canvas › \(title)", isCanvas: true, defaultShortcut: Shortcut(key: key))
    }
}

/// The shortcut of every command: each menu item that has an action, as `MainMenu` made it,
/// and each `CanvasCommand`. Read from Application Support, or from the file the
/// `MindyShortcuts` argument names, which UI tests pass. A missing file is the defaults,
/// and nothing is written until a shortcut changes. A file that is there but cannot be read
/// is the user's all the same, and is never written over.
///
/// A command's id is its menu item's action, with the item's represented object or tag
/// when other items share the action. The id is also the item's `identifier`, which UI
/// tests read from the menu bar. The items macOS adds to the menu when the app starts, such
/// as Open Recent and Enter Full Screen, are not commands; their shortcuts are only kept
/// from being given to a command.
///
/// Two commands with the same default stop a debug build when it starts. A release build
/// leaves the later one, in menu order, without a shortcut: AppKit gives some items'
/// shortcuts itself, and a clash there must not keep Mindy from opening.
@MainActor
final class ShortcutSettings {
    /// Made in `main.swift`, right after the menu and before macOS adds its own items.
    static let shared = ShortcutSettings(menu: NSApp.mainMenu!)
    static let didChange = Notification.Name("MindyShortcutsDidChange")

    private(set) var shortcuts: Shortcuts
    private var items: [String: NSMenuItem] = [:]
    private var url: URL?

    private init(menu: NSMenu) {
        var commands: [Shortcuts.Command] = []
        var items: [String: NSMenuItem] = [:]
        let leaves = Self.leaves(of: menu, path: [])
        let actions = leaves.map { NSStringFromSelector($0.item.action!) }
        for (leaf, action) in zip(leaves, actions) {
            let shared = actions.filter { $0 == action }.count > 1
            let id = shared ? "\(action)#\(leaf.item.representedObject as? String ?? String(leaf.item.tag))" : action
            leaf.item.identifier = NSUserInterfaceItemIdentifier(id)
            items[id] = leaf.item
            let shortcut = leaf.item.keyEquivalent.isEmpty
                ? nil : Shortcut(menuKey: leaf.item.keyEquivalent, modifiers: .init(leaf.item.keyEquivalentModifierMask))
            commands.append(Shortcuts.Command(id: id, title: leaf.title, isCanvas: false, defaultShortcut: shortcut))
        }
        self.items = items
        let (kept, cleared) = Shortcuts.firstKeepsEachDefault(commands + CanvasCommand.allCases.map(\.command))
        assert(cleared.isEmpty, "Commands whose default shortcut an earlier command has: \(cleared.map(\.title))")
        shortcuts = Shortcuts(commands: kept)
        url = UserDefaults.standard.string(forKey: "MindyShortcuts").map { URL(filePath: $0) }
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "Mindy/Shortcuts.json")
        if let url {
            do {
                shortcuts = try Shortcuts(commands: shortcuts.commands, data: Data(contentsOf: url))
            } catch CocoaError.fileReadNoSuchFile {
            } catch {
                self.url = nil
                let alert = NSAlert()
                alert.messageText = "Mindy couldn't read its shortcuts."
                alert.informativeText = error.localizedDescription
                    + " Mindy uses its own shortcuts until the file is fixed, and won't save changes to them."
                DispatchQueue.main.async { alert.runModal() }
            }
        }
        applyToMenu()
    }

    private static func leaves(of menu: NSMenu, path: [String]) -> [(item: NSMenuItem, title: String)] {
        menu.items.flatMap { item -> [(item: NSMenuItem, title: String)] in
            if let submenu = item.submenu {
                return leaves(of: submenu, path: path + [submenu.title])
            }
            return item.action == nil ? [] : [(item, (path + [item.title]).joined(separator: " › "))]
        }
    }

    func canvasCommand(for event: NSEvent) -> CanvasCommand? {
        canvasCommand(holding: Shortcut(event))
    }

    func canvasCommand(holding shortcut: Shortcut) -> CanvasCommand? {
        shortcuts.command(holding: shortcut).flatMap { command in
            CanvasCommand.allCases.first { $0.id == command.id }
        }
    }

    /// A canvas key whose command has another shortcut now does nothing.
    func isLeftByItsCanvasCommand(_ event: NSEvent) -> Bool {
        let shortcut = Shortcut(event)
        return canvasCommand(for: event) == nil && CanvasCommand.allCases.contains { $0.command.defaultShortcut == shortcut }
    }

    func change(_ body: (inout Shortcuts, [String: Shortcut]) throws(ShortcutRejection) -> Void) throws(ShortcutRejection) {
        var changed = shortcuts
        try body(&changed, othersInMenu())
        guard changed != shortcuts else { return }
        shortcuts = changed
        if let url {
            do {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try shortcuts.data().write(to: url, options: .atomic)
            } catch {
                self.url = nil
                let alert = NSAlert()
                alert.messageText = "Mindy couldn't save its shortcuts."
                alert.informativeText = error.localizedDescription
                    + " Changes to shortcuts won't be saved until Mindy is opened again."
                DispatchQueue.main.async { alert.runModal() }
            }
        }
        applyToMenu()
        NotificationCenter.default.post(name: Self.didChange, object: self)
    }

    private func applyToMenu() {
        for (id, item) in items {
            let shortcut = shortcuts.shortcut(of: id)
            item.keyEquivalent = shortcut?.menuKey ?? ""
            item.keyEquivalentModifierMask = shortcut?.modifiers.flags ?? []
        }
    }

    /// The items macOS added to the menu, such as Emoji & Symbols, by title.
    private func othersInMenu() -> [String: Shortcut] {
        let ours = Set(items.values.map(ObjectIdentifier.init))
        var others: [String: Shortcut] = [:]
        for leaf in NSApp.mainMenu.map({ Self.leaves(of: $0, path: []) }) ?? []
        where !ours.contains(ObjectIdentifier(leaf.item)) && !leaf.item.keyEquivalent.isEmpty {
            others[leaf.title] = Shortcut(menuKey: leaf.item.keyEquivalent, modifiers: .init(leaf.item.keyEquivalentModifierMask))
        }
        return others
    }
}

extension Shortcut {
    init(_ event: NSEvent) {
        self.init(key: event.charactersIgnoringModifiers ?? "", modifiers: .init(event.modifierFlags))
    }
}

extension Shortcut.Modifiers {
    init(_ flags: NSEvent.ModifierFlags) {
        self = []
        if flags.contains(.command) { insert(.command) }
        if flags.contains(.option) { insert(.option) }
        if flags.contains(.control) { insert(.control) }
        if flags.contains(.shift) { insert(.shift) }
    }

    var flags: NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        if contains(.command) { flags.insert(.command) }
        if contains(.option) { flags.insert(.option) }
        if contains(.control) { flags.insert(.control) }
        if contains(.shift) { flags.insert(.shift) }
        return flags
    }
}
