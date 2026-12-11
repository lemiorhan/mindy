import AppKit
import MindyCore

/// The command that starts Claude Code in a terminal panel, and every command and its
/// shortcut. Clicking a shortcut records the next key pressed, and Esc stops recording
/// without changing it.
@MainActor
final class SettingsWindowController: NSWindowController, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate {
    static let shared = SettingsWindowController()

    private let table = NSTableView()
    private let search = NSSearchField()
    private let claudeCommand = NSTextField()
    private let message = NSTextField(wrappingLabelWithString: "")
    private var shown: [Shortcuts.Command] = []

    private init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 540), styleMask: [.titled, .closable, .resizable],
            backing: .buffered, defer: true
        )
        window.title = "Settings"
        window.isReleasedWhenClosed = false
        super.init(window: window)

        claudeCommand.placeholderString = Claude.defaultCommand
        claudeCommand.stringValue = UserDefaults.standard.string(forKey: Claude.commandKey) ?? ""
        claudeCommand.identifier = NSUserInterfaceItemIdentifier("claudeCommand")
        claudeCommand.delegate = self
        let claudeRow = NSStackView(views: [NSTextField(labelWithString: "Claude Code command:"), claudeCommand])
        let claudeNote = NSTextField(wrappingLabelWithString:
            "Terminal panels start Claude Code with this command, and Mindy adds its own arguments after it.")
        claudeNote.textColor = .secondaryLabelColor

        search.placeholderString = "Search Commands"
        search.identifier = NSUserInterfaceItemIdentifier("shortcutSearch")
        search.delegate = self

        for (id, title, width) in [("command", "Command", 340.0), ("shortcut", "Shortcut", 150.0)] {
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id))
            column.title = title
            column.width = width
            table.addTableColumn(column)
        }
        table.identifier = NSUserInterfaceItemIdentifier("shortcuts")
        table.rowHeight = 26
        table.dataSource = self
        table.delegate = self
        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true

        message.identifier = NSUserInterfaceItemIdentifier("shortcutMessage")
        message.textColor = .secondaryLabelColor

        let buttons = NSStackView(views: [
            NSButton(title: "Remove Shortcut", target: self, action: #selector(removeShortcut(_:))),
            NSButton(title: "Restore Default", target: self, action: #selector(restoreDefault(_:))),
            NSView(),
            NSButton(title: "Restore All Defaults", target: self, action: #selector(restoreAllDefaults(_:))),
        ])
        let stack = NSStackView(views: [claudeRow, claudeNote, search, scroll, message, buttons])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.edgeInsets = NSEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
        stack.setCustomSpacing(20, after: claudeNote)
        for view in [claudeRow, claudeNote, search, scroll, message, buttons] {
            view.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -32).isActive = true
        }
        scroll.setContentHuggingPriority(.defaultLow, for: .vertical)
        window.contentView = stack

        show(ShortcutSettings.shared.shortcuts.commands)
        NotificationCenter.default.addObserver(
            self, selector: #selector(shortcutsChanged(_:)), name: ShortcutSettings.didChange, object: nil
        )
    }

    required init?(coder: NSCoder) {
        fatalError("SettingsWindowController is not loaded from a nib")
    }

    @objc class func showSettings(_ sender: Any?) {
        if shared.window?.isVisible == false {
            shared.window?.center()
        }
        shared.showWindow(sender)
    }

    private func show(_ commands: [Shortcuts.Command]) {
        let words = search.stringValue
        shown = words.isEmpty ? commands : commands.filter { $0.title.localizedCaseInsensitiveContains(words) }
        table.reloadData()
    }

    /// An empty command is the default one.
    func controlTextDidChange(_ notification: Notification) {
        guard notification.object as? NSTextField !== claudeCommand else {
            let command = claudeCommand.stringValue.trimmingCharacters(in: .whitespaces)
            UserDefaults.standard.set(command.isEmpty ? nil : command, forKey: Claude.commandKey)
            return
        }
        show(ShortcutSettings.shared.shortcuts.commands)
    }

    @objc private func shortcutsChanged(_ notification: Notification) {
        let selected = table.selectedRowIndexes
        show(ShortcutSettings.shared.shortcuts.commands)
        table.selectRowIndexes(selected, byExtendingSelection: false)
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        shown.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let command = shown[row]
        if tableColumn?.identifier.rawValue == "command" {
            let label = NSTextField(labelWithString: command.title)
            label.lineBreakMode = .byTruncatingMiddle
            return label
        }
        let recorder = ShortcutRecorder(command: command.id, shortcut: ShortcutSettings.shared.shortcuts.shortcut(of: command.id))
        recorder.target = self
        recorder.action = #selector(startRecording(_:))
        recorder.onRecord = { [weak self] recorder, shortcut in self?.recorded(shortcut, by: recorder) }
        return recorder
    }

    @objc private func startRecording(_ sender: ShortcutRecorder) {
        table.selectRowIndexes([table.row(for: sender)], byExtendingSelection: false)
        message.stringValue = ""
        sender.startRecording()
    }

    private func recorded(_ shortcut: Shortcut?, by recorder: ShortcutRecorder) {
        guard let shortcut else {
            recorder.show(ShortcutSettings.shared.shortcuts.shortcut(of: recorder.command))
            return
        }
        change(showing: shortcut) { shortcuts, others throws(ShortcutRejection) in
            try shortcuts.set(shortcut, for: recorder.command, others: others)
        }
        recorder.show(ShortcutSettings.shared.shortcuts.shortcut(of: recorder.command))
    }

    private var selected: Shortcuts.Command? {
        shown.indices.contains(table.selectedRow) ? shown[table.selectedRow] : nil
    }

    @objc private func removeShortcut(_ sender: Any?) {
        guard let command = selected else { return NSSound.beep() }
        change(showing: nil) { shortcuts, others throws(ShortcutRejection) in
            try shortcuts.set(nil, for: command.id, others: others)
        }
    }

    @objc private func restoreDefault(_ sender: Any?) {
        guard let command = selected else { return NSSound.beep() }
        change(showing: command.defaultShortcut) { shortcuts, others throws(ShortcutRejection) in
            try shortcuts.restoreDefault(of: command.id, others: others)
        }
    }

    @objc private func restoreAllDefaults(_ sender: Any?) {
        change(showing: nil) { shortcuts, _ in shortcuts.restoreAllDefaults() }
    }

    /// `shortcut` is the one being given, which the message names if it is turned down.
    private func change(
        showing shortcut: Shortcut?, _ body: (inout Shortcuts, [String: Shortcut]) throws(ShortcutRejection) -> Void
    ) {
        do {
            try ShortcutSettings.shared.change(body)
            message.stringValue = ""
        } catch {
            let title = shortcut?.title ?? ""
            message.stringValue = switch error {
            case .reserved: "Esc stops recording and can't be a shortcut."
            case .typesText: "\(title) types a character. Use it with ⌘ or ⌃."
            case .takesTextFieldKey: "\(title) is kept for typing. Use it with ⌘, ⌃ or ⌥."
            case .taken(let holder): "\(title) is already used by \(holder)."
            }
        }
    }
}

/// A shortcut in the table. Clicking it starts recording, and while it records it takes
/// every key, key equivalents too, so a shortcut that is already used is recorded rather
/// than run.
final class ShortcutRecorder: NSButton {
    let command: String
    var onRecord: ((ShortcutRecorder, Shortcut?) -> Void)?
    private var isRecording = false

    init(command: String, shortcut: Shortcut?) {
        self.command = command
        super.init(frame: .zero)
        bezelStyle = .push
        identifier = NSUserInterfaceItemIdentifier(command)
        show(shortcut)
    }

    required init?(coder: NSCoder) {
        fatalError("ShortcutRecorder is not loaded from a nib")
    }

    func show(_ shortcut: Shortcut?) {
        isRecording = false
        title = shortcut?.title ?? ""
    }

    func startRecording() {
        isRecording = true
        title = "Type Shortcut"
        window?.makeFirstResponder(self)
    }

    override var acceptsFirstResponder: Bool { true }

    override func keyDown(with event: NSEvent) {
        guard isRecording else { return super.keyDown(with: event) }
        record(event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard isRecording else { return super.performKeyEquivalent(with: event) }
        record(event)
        return true
    }

    override func resignFirstResponder() -> Bool {
        if isRecording {
            isRecording = false
            onRecord?(self, nil)
        }
        return super.resignFirstResponder()
    }

    private func record(_ event: NSEvent) {
        isRecording = false
        let shortcut = Shortcut(event)
        onRecord?(self, shortcut.key == Shortcut.escape ? nil : shortcut)
    }
}
