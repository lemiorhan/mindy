import Foundation
import Testing
@testable import MindyCore

private let save = Shortcuts.Command(id: "save:", title: "File › Save", isCanvas: false, defaultShortcut: Shortcut(key: "s", modifiers: .command))
private let zoomOut = Shortcuts.Command(id: "zoomOut:", title: "View › Zoom Out", isCanvas: false, defaultShortcut: Shortcut(key: "-", modifiers: .command))
private let fold = Shortcuts.Command(id: "toggleFolded:", title: "Map › Fold", isCanvas: false, defaultShortcut: nil)
private let addNode = Shortcuts.Command(id: "canvas.addNode", title: "Canvas › Add Node", isCanvas: true, defaultShortcut: Shortcut(key: "\t"))
private let delete = Shortcuts.Command(id: "canvas.delete", title: "Canvas › Delete", isCanvas: true, defaultShortcut: Shortcut(key: "\u{7F}"))

/// Key events' characters on this Mac's Turkish Q keyboard, read on 2026-12-09 from an
/// `NSEvent` made from a `CGEvent` for each key.
private enum Event {
    static let delete = "\u{7F}"
    static let forwardDelete = "\u{F728}"
    static let shiftTab = "\u{19}"
    static let keypadEnter = "\u{3}"
    static let f5 = "\u{F708}"
}

@Suite("Shortcuts")
struct ShortcutsTests {
    private var shortcuts = Shortcuts(commands: [save, zoomOut, fold, addNode, delete])

    @Test mutating func aChosenShortcutReplacesTheDefaultAndRestoringBringsItBack() throws {
        let chosen = Shortcut(key: "j", modifiers: [.command, .control])
        try shortcuts.set(Shortcut(key: "-", modifiers: .command), for: zoomOut.id)
        #expect(shortcuts.chosen.isEmpty)
        try shortcuts.set(chosen, for: zoomOut.id)
        #expect(shortcuts.shortcut(of: zoomOut.id) == chosen)
        #expect(shortcuts.shortcut(of: save.id) == Shortcut(key: "s", modifiers: .command))
        try shortcuts.set(nil, for: save.id)
        #expect(shortcuts.shortcut(of: save.id) == nil)

        try shortcuts.restoreDefault(of: zoomOut.id)
        #expect(shortcuts.shortcut(of: zoomOut.id) == Shortcut(key: "-", modifiers: .command))
        #expect(shortcuts.shortcut(of: save.id) == nil)
        shortcuts.restoreAllDefaults()
        #expect(shortcuts.shortcut(of: save.id) == Shortcut(key: "s", modifiers: .command))
        #expect(shortcuts.chosen.isEmpty)
    }

    @Test mutating func aDefaultAnotherCommandNowHoldsIsNotRestored() throws {
        try shortcuts.set(nil, for: save.id)
        try shortcuts.set(Shortcut(key: "s", modifiers: .command), for: fold.id)
        #expect(throws: ShortcutRejection.taken(by: "Map › Fold")) { try shortcuts.restoreDefault(of: save.id) }
        #expect(shortcuts.shortcut(of: save.id) == nil)
    }

    /// AppKit gives some items' shortcuts itself, so Mindy cannot rule out two of the same.
    @Test func aDefaultAnEarlierCommandAlsoHasIsLeftEmpty() {
        let copy = Shortcuts.Command(id: "copy:", title: "Edit › Copy", isCanvas: false, defaultShortcut: Shortcut(key: "c", modifiers: .command))
        let colors = Shortcuts.Command(id: "orderFrontColorPanel:", title: "Format › Show Colors", isCanvas: false, defaultShortcut: Shortcut(key: "c", modifiers: .command))
        let paste = Shortcuts.Command(id: "paste:", title: "Edit › Paste", isCanvas: false, defaultShortcut: Shortcut(key: "v", modifiers: .command))
        let style = Shortcuts.Command(id: "copyStyle:", title: "Format › Copy Style", isCanvas: false, defaultShortcut: Shortcut(key: "c", modifiers: .command))

        let (commands, cleared) = Shortcuts.firstKeepsEachDefault([copy, fold, colors, paste, style])

        #expect(commands.map(\.id) == ["copy:", "toggleFolded:", "orderFrontColorPanel:", "paste:", "copyStyle:"])
        #expect(commands.map(\.defaultShortcut) == [Shortcut(key: "c", modifiers: .command), nil, nil, Shortcut(key: "v", modifiers: .command), nil])
        #expect(cleared == [colors, style])
        let shortcuts = Shortcuts(commands: commands)
        #expect(shortcuts.command(holding: Shortcut(key: "c", modifiers: .command)) == commands[0])
        #expect(shortcuts.shortcut(of: colors.id) == nil)
    }

    /// Every sequence of three changes, each to any command.
    @Test func noTwoCommandsEverHoldTheSameShortcut() {
        let choices: [Shortcut?] = [Shortcut(key: "s", modifiers: .command), Shortcut(key: "j", modifiers: [.command, .control]), Shortcut(key: "\t"), nil]
        var changes: [(inout Shortcuts) -> Void] = []
        for command in shortcuts.commands {
            for choice in choices {
                changes.append { try? $0.set(choice, for: command.id) }
            }
            changes.append { try? $0.restoreDefault(of: command.id) }
        }
        var shared = 0
        for first in changes {
            for second in changes {
                for third in changes {
                    var changed = shortcuts
                    for change in [first, second, third] {
                        change(&changed)
                        let held = changed.commands.compactMap { changed.shortcut(of: $0.id) }
                        if Set(held).count != held.count { shared += 1 }
                    }
                }
            }
        }
        #expect(changes.count == 25)
        #expect(shared == 0)
    }

    @Test mutating func aShortcutThatTypesTakesATextFieldsKeyIsEscOrIsTakenIsTurnedDown() throws {
        #expect(throws: ShortcutRejection.typesText) { try shortcuts.set(Shortcut(key: "k"), for: fold.id) }
        #expect(throws: ShortcutRejection.typesText) { try shortcuts.set(Shortcut(key: "k", modifiers: .option), for: fold.id) }
        #expect(throws: ShortcutRejection.typesText) { try shortcuts.set(Shortcut(key: "K", modifiers: .shift), for: fold.id) }
        for key in ["\r", "\t", Event.delete, Event.forwardDelete, Event.keypadEnter, "\u{F702}"] {
            #expect(throws: ShortcutRejection.takesTextFieldKey) { try shortcuts.set(Shortcut(key: key), for: fold.id) }
        }
        #expect(throws: ShortcutRejection.takesTextFieldKey) { try shortcuts.set(Shortcut(key: Event.shiftTab, modifiers: .shift), for: fold.id) }
        #expect(throws: ShortcutRejection.reserved) { try shortcuts.set(Shortcut(key: "\u{1B}", modifiers: .command), for: fold.id) }
        #expect(throws: ShortcutRejection.taken(by: "File › Save")) { try shortcuts.set(Shortcut(key: "s", modifiers: .command), for: fold.id) }
        #expect(throws: ShortcutRejection.taken(by: "Edit › Emoji & Symbols")) {
            try shortcuts.set(Shortcut(key: " ", modifiers: [.command, .control]), for: fold.id, others: ["Edit › Emoji & Symbols": Shortcut(key: " ", modifiers: [.command, .control])])
        }
        #expect(throws: ShortcutRejection.taken(by: "Canvas › Add Node")) { try shortcuts.set(Shortcut(key: "\t"), for: delete.id) }
        #expect(shortcuts.chosen.isEmpty)

        try shortcuts.set(Shortcut(key: Event.f5), for: fold.id)
        try shortcuts.set(Shortcut(key: "\r"), for: addNode.id)
        try shortcuts.set(Shortcut(key: "\t"), for: delete.id)
        try shortcuts.set(Shortcut(key: "k", modifiers: .control), for: zoomOut.id)
        #expect(shortcuts.shortcut(of: delete.id) == Shortcut(key: "\t"))
    }

    @Test mutating func theCanvasFindsTheCommandAKeyNowBelongsTo() throws {
        #expect(shortcuts.command(holding: Shortcut(key: "\t"))?.id == addNode.id)
        #expect(shortcuts.command(holding: Shortcut(key: Event.delete))?.id == delete.id)
        try shortcuts.set(Shortcut(key: "k", modifiers: [.command, .control]), for: addNode.id)
        #expect(shortcuts.command(holding: Shortcut(key: "\t")) == nil)
        #expect(shortcuts.command(holding: Shortcut(key: "k", modifiers: [.command, .control]))?.id == addNode.id)
    }

    /// A menu shows ⇧⌘S for Save As and ⌘+ for Zoom In.
    @Test func aShortcutIsShownTheWayAMenuShowsIt() {
        #expect(Shortcut(key: "S", modifiers: [.command, .shift]) == Shortcut(key: "S", modifiers: .command))
        #expect(Shortcut(key: "\r", modifiers: .shift) != Shortcut(key: "\r"))
        #expect(Shortcut(key: "S", modifiers: .command).title == "⇧⌘S")
        #expect(Shortcut(key: "s", modifiers: .command).title == "⌘S")
        #expect(Shortcut(key: "+", modifiers: .command).title == "⌘+")
        #expect(Shortcut(key: "\r", modifiers: [.shift, .control]).title == "⌃⇧↩")
        #expect(Shortcut(key: Event.shiftTab, modifiers: .shift).title == "⇧⇥")
        #expect(Shortcut(key: Event.delete).title == "⌫")
        #expect(Shortcut(key: Event.f5).title == "F5")
    }

    /// `NSMenuItem.keyEquivalent` takes 0x08 for Delete and 0x7F for Forward Delete.
    @Test func deleteAndForwardDeleteAreNamedTheMenusWayOnAMenuItem() {
        #expect(Shortcut(key: Event.delete, modifiers: .command).menuKey == "\u{8}")
        #expect(Shortcut(key: Event.forwardDelete, modifiers: .command).menuKey == "\u{7F}")
        #expect(Shortcut(key: "s", modifiers: .command).menuKey == "s")
        #expect(Shortcut(menuKey: "\u{8}", modifiers: .command) == Shortcut(key: Event.delete, modifiers: .command))
        #expect(Shortcut(menuKey: "\u{7F}", modifiers: .command) == Shortcut(key: Event.forwardDelete, modifiers: .command))
        #expect(Shortcut(menuKey: "S", modifiers: .command) == Shortcut(key: "S", modifiers: .command))
    }

    /// AppKit's font menu gives Show Colors "c" with ⌘⇧ (read 2026-12-09), and Copy is ⌘C.
    @Test func shiftInAMenuItemsModifiersIsACapitalLetter() {
        #expect(Shortcut(menuKey: "c", modifiers: [.command, .shift]) == Shortcut(key: "C", modifiers: .command))
        #expect(Shortcut(menuKey: "c", modifiers: [.command, .shift]) != Shortcut(menuKey: "c", modifiers: .command))
        #expect(Shortcut(menuKey: "c", modifiers: [.command, .shift]).title == "⇧⌘C")
    }

    @Test mutating func theChosenShortcutsAreReadBackAsTheyWereWrittenAndUnknownCommandsAreLeftOut() throws {
        try shortcuts.set(Shortcut(key: "j", modifiers: [.command, .control]), for: zoomOut.id)
        try shortcuts.set(nil, for: save.id)
        let read = try Shortcuts(commands: shortcuts.commands, data: shortcuts.data())
        #expect(read == shortcuts)

        let fewer = try Shortcuts(commands: [save, fold, addNode, delete], data: shortcuts.data())
        #expect(fewer.chosen.keys.sorted() == [save.id])
        #expect(fewer.shortcut(of: save.id) == nil)
    }
}
