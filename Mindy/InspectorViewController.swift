import AppKit
import MindyCore

/// The window's inspector: the colors of the selected nodes and links, the map's
/// background, the themes of the map and of the selected centers and free nodes, and
/// the web address and note of a single selected node.
/// A field shows what is drawn, so a node without a fill of its own shows its theme's.
@MainActor
final class InspectorViewController: NSViewController, NSTextViewDelegate {
    enum Field: String, CaseIterable {
        case color, fill, text, border, link, background

        var title: String {
            switch self {
            case .color: "Color"
            case .fill: "Fill"
            case .text: "Text"
            case .border: "Border"
            case .link: "Link"
            case .background: "Background"
            }
        }
    }

    private struct ColorRow {
        let well: NSColorWell
        let hex: NSTextField
        let reset: NSButton
    }

    weak var canvasView: CanvasView? {
        didSet {
            NotificationCenter.default.removeObserver(self, name: CanvasView.inspectedDidChange, object: nil)
            if let canvasView {
                NotificationCenter.default.addObserver(
                    self, selector: #selector(refresh), name: CanvasView.inspectedDidChange, object: canvasView
                )
            }
            refresh()
        }
    }

    static let width: CGFloat = 340

    private var rows: [Field: ColorRow] = [:]
    private let mapTheme = NSPopUpButton()
    private let nodeTheme = NSPopUpButton()
    private lazy var saveTheme = button("Save to Library", "saveTheme", #selector(saveMapThemeToLibrary(_:)))
    private lazy var removeTheme = button("Remove from Library", "removeTheme", #selector(removeMapThemeFromLibrary(_:)))
    private lazy var mainNodesUsePalette: NSButton = {
        let box = NSButton(checkboxWithTitle: "Color Main Nodes from Palette", target: self, action: #selector(toggleMainNodesUsePalette(_:)))
        box.setAccessibilityIdentifier("mainNodesUsePalette")
        box.controlSize = .small
        return box
    }()
    private let webAddress = NSTextField(string: "")
    private let linkText = NSTextField(string: "")
    private let noteScroll = NSTextView.scrollableTextView()
    private var note: NSTextView { noteScroll.documentView as! NSTextView }

    override func loadView() {
        let grid = NSGridView()
        grid.rowSpacing = 8
        grid.columnSpacing = 6
        grid.addRow(with: [label("Map"), NSGridCell.emptyContentView])
        grid.addRow(with: [label("Theme"), popUp(mapTheme, "mapTheme", #selector(chooseMapTheme(_:)))])
        grid.addRow(with: [NSGridCell.emptyContentView, NSStackView(views: [saveTheme, removeTheme])])
        grid.addRow(with: [label(Field.background.title), colorRow(.background)])
        grid.addRow(with: [NSGridCell.emptyContentView, mainNodesUsePalette])
        grid.addRow(with: [label("Selection"), NSGridCell.emptyContentView])
        grid.addRow(with: [label("Theme"), popUp(nodeTheme, "nodeTheme", #selector(chooseNodeTheme(_:)))])
        for field in [Field.color, .fill, .text, .border, .link] {
            grid.addRow(with: [label(field.title), colorRow(field)])
        }
        grid.addRow(with: [label("Link Text"), textField(linkText, "linkText", #selector(linkTextEntered(_:)))])
        grid.addRow(with: [label("Web Address"), webAddressField()])
        grid.addRow(with: [label("Note"), noteView()])
        for index in [0, 5] {
            grid.row(at: index).topPadding = index == 0 ? 0 : 12
            grid.cell(atColumnIndex: 0, rowIndex: index).contentView.map { ($0 as? NSTextField)?.font = .boldSystemFont(ofSize: 0) }
        }
        grid.column(at: 0).xPlacement = .trailing
        let view = NSView()
        view.setAccessibilityIdentifier("inspector")
        grid.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(grid)
        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            grid.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            grid.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -12),
            view.widthAnchor.constraint(greaterThanOrEqualToConstant: Self.width),
        ])
        self.view = view
        NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: Library.didChange, object: nil)
    }

    private func label(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        return label
    }

    private func button(_ title: String, _ identifier: String, _ action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.setAccessibilityIdentifier(identifier)
        button.controlSize = .small
        button.setContentCompressionResistancePriority(.required, for: .horizontal)
        return button
    }

    private func popUp(_ button: NSPopUpButton, _ identifier: String, _ action: Selector) -> NSPopUpButton {
        button.setAccessibilityIdentifier(identifier)
        button.target = self
        button.action = action
        return button
    }

    /// The hex field takes `RRGGBB`, with or without `#`, when Return is pressed.
    private func colorRow(_ field: Field) -> NSView {
        let well = NSColorWell(style: .default)
        well.setAccessibilityIdentifier("\(field.rawValue)Well")
        well.target = self
        well.action = #selector(wellChanged(_:))
        well.isContinuous = true
        let hex = NSTextField(string: "")
        hex.setAccessibilityIdentifier("\(field.rawValue)Hex")
        hex.placeholderString = "None"
        hex.target = self
        hex.action = #selector(hexEntered(_:))
        hex.cell?.sendsActionOnEndEditing = false
        hex.widthAnchor.constraint(equalToConstant: 90).isActive = true
        let reset = NSButton(title: "Reset", target: self, action: #selector(resetPressed(_:)))
        reset.setAccessibilityIdentifier("\(field.rawValue)Reset")
        reset.controlSize = .small
        rows[field] = ColorRow(well: well, hex: hex, reset: reset)
        let stack = NSStackView(views: [well, hex, reset])
        stack.spacing = 6
        return stack
    }

    private func webAddressField() -> NSView {
        textField(webAddress, "webAddress", #selector(webAddressEntered(_:)))
    }

    /// Applied on Return and when the field loses the keyboard.
    private func textField(_ field: NSTextField, _ identifier: String, _ action: Selector) -> NSView {
        field.setAccessibilityIdentifier(identifier)
        field.placeholderString = "None"
        field.target = self
        field.action = action
        field.cell?.sendsActionOnEndEditing = true
        field.widthAnchor.constraint(equalToConstant: 220).isActive = true
        return field
    }

    /// Applied when the note loses the keyboard.
    private func noteView() -> NSView {
        note.setAccessibilityIdentifier("note")
        note.isRichText = false
        note.allowsUndo = true
        note.delegate = self
        noteScroll.borderType = .bezelBorder
        noteScroll.widthAnchor.constraint(equalToConstant: 220).isActive = true
        noteScroll.heightAnchor.constraint(equalToConstant: 90).isActive = true
        return noteScroll
    }

    private func field(of control: NSView) -> Field? {
        rows.first { $0.value.well === control || $0.value.hex === control || $0.value.reset === control }?.key
    }

    // MARK: Showing

    @objc func refresh() {
        guard isViewLoaded else { return }
        guard let canvasView else {
            for row in rows.values {
                show(Shown<RGBAColor?>.none, enabled: false, in: row)
            }
            return
        }
        let (canvas, nodes, links) = canvasView.inspected
        let single = nodes.count == 1 ? canvas.map.nodes[nodes.first!] : nil
        if webAddress.currentEditor() == nil {
            webAddress.stringValue = single?.webAddress ?? ""
        }
        webAddress.isEnabled = single != nil
        let singleRelationship = links.count == 1 ? canvas.map.link(links.first!).flatMap { $0.isStructural ? nil : $0 } : nil
        if linkText.currentEditor() == nil {
            linkText.stringValue = singleRelationship?.text ?? ""
        }
        linkText.isEnabled = singleRelationship != nil
        if view.window?.firstResponder !== note {
            note.string = single?.note ?? ""
        }
        note.isEditable = single != nil
        let looks = canvas.looks
        let nodeLooks = nodes.compactMap { looks.nodes[$0] }
        show(.one(looks.background), enabled: true, in: rows[.background]!)
        show(common(nodeLooks.map(\.color)), enabled: !nodes.isEmpty, in: rows[.color]!)
        show(common(nodeLooks.map(\.fill)), enabled: !nodes.isEmpty, in: rows[.fill]!)
        show(common(nodeLooks.map(\.text)), enabled: !nodes.isEmpty, in: rows[.text]!)
        show(common(nodeLooks.map(\.border)), enabled: !nodes.isEmpty, in: rows[.border]!)
        show(common(links.compactMap { looks.links[$0]?.color }), enabled: !links.isEmpty, in: rows[.link]!)

        let map = canvas.map
        fill(mapTheme, map: map, withMapsTheme: false)
        mapTheme.selectItem(at: mapTheme.indexOfItem(withRepresentedObject: map.defaultTheme.value))
        let themeHasPalette = map.themes[map.defaultTheme]!.palette?.colors.isEmpty == false
        mainNodesUsePalette.state = (map.mainNodesUsePalette ?? themeHasPalette) ? .on : .off
        let inLibrary = Library.shared.styles.theme(map.defaultTheme)
        saveTheme.isEnabled = inLibrary != map.themes[map.defaultTheme]
        removeTheme.isEnabled = inLibrary != nil && map.defaultTheme != Theme.mindy.id
        let themed = nodes.allSatisfy { map.structuralSources(of: $0).isEmpty }
        fill(nodeTheme, map: map, withMapsTheme: true)
        nodeTheme.isEnabled = !nodes.isEmpty && themed
        switch common(nodes.map { map.nodes[$0]!.ownTheme }) {
        case .one(let own):
            nodeTheme.selectItem(at: nodeTheme.indexOfItem(withRepresentedObject: own?.value ?? ""))
        case .none, .mixed:
            nodeTheme.select(nil)
        }
    }

    private enum Shown<Value: Equatable> {
        case none
        case one(Value)
        case mixed
    }

    private func common<Value: Equatable>(_ values: [Value]) -> Shown<Value> {
        guard let first = values.first else { return .none }
        return values.allSatisfy { $0 == first } ? .one(first) : .mixed
    }

    private func show(_ shown: Shown<RGBAColor>, enabled: Bool, in row: ColorRow) {
        switch shown {
        case .none: show(Shown<RGBAColor?>.none, enabled: enabled, in: row)
        case .one(let color): show(Shown<RGBAColor?>.one(color), enabled: enabled, in: row)
        case .mixed: show(Shown<RGBAColor?>.mixed, enabled: enabled, in: row)
        }
    }

    private func show(_ shown: Shown<RGBAColor?>, enabled: Bool, in row: ColorRow) {
        for control in [row.well, row.hex, row.reset] as [NSControl] {
            control.isEnabled = enabled
        }
        guard row.hex.currentEditor() == nil else { return }
        switch shown {
        case .one(let color?):
            row.well.color = NSColor(cgColor: color.cgColor)!
            row.hex.stringValue = color.hex
            row.hex.placeholderString = "None"
        case .one(nil), .none:
            row.well.color = .clear
            row.hex.stringValue = ""
            row.hex.placeholderString = "None"
        case .mixed:
            row.well.color = .clear
            row.hex.stringValue = ""
            row.hex.placeholderString = "Mixed"
        }
    }

    /// The map's copies first, then the library's themes the map has no copy of. Themes
    /// read from XMind are all named "XMind", so a name that repeats is numbered.
    private func fill(_ button: NSPopUpButton, map: MindMap, withMapsTheme: Bool) {
        button.removeAllItems()
        if withMapsTheme {
            add("Map\u{2019}s Theme", "", to: button)
        }
        let copies = map.themes.values.sorted { ($0.name, $0.id.value) < ($1.name, $1.id.value) }
        let library = Library.shared.styles.themes.filter { map.themes[$0.id] == nil }
        var seen: [String: Int] = [:]
        for theme in copies + library {
            seen[theme.name, default: 0] += 1
            let count = seen[theme.name]!
            add(count == 1 ? theme.name : "\(theme.name) \(count)", theme.id.value, to: button)
        }
    }

    /// `addItem(withTitle:)` would drop an item whose title is already there.
    private func add(_ title: String, _ value: String, to button: NSPopUpButton) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.representedObject = value
        button.menu!.addItem(item)
    }

    // MARK: Editing

    @objc private func wellChanged(_ sender: NSColorWell) {
        guard let field = field(of: sender), let color = RGBAColor(sender.color) else { return }
        apply(color, to: field, continuing: true)
    }

    @objc private func hexEntered(_ sender: NSTextField) {
        guard let field = field(of: sender) else { return }
        let text = sender.stringValue.trimmingCharacters(in: .whitespaces)
        guard let color = RGBAColor(hex: text) else {
            NSSound.beep()
            return
        }
        apply(color, to: field, continuing: false)
        view.window?.makeFirstResponder(canvasView)
    }

    @objc private func resetPressed(_ sender: NSButton) {
        guard let field = field(of: sender) else { return }
        apply(nil, to: field, continuing: false)
    }

    private func apply(_ color: RGBAColor?, to field: Field, continuing: Bool) {
        guard let canvasView else { return }
        let (_, nodes, links) = canvasView.inspected
        canvasView.editFromInspector("\(field.title) Color", field: field.rawValue, continuing: continuing) { map in
            switch field {
            case .color:
                for id in nodes {
                    map.setColor(color, of: id)
                }
            case .fill, .text, .border:
                for id in nodes {
                    var style = map.nodes[id]!.style
                    switch field {
                    case .fill: style.fill = color
                    case .text: style.text = color
                    default: style.border = color
                    }
                    map.setStyle(style, of: id)
                }
            case .link:
                for id in links {
                    var style = map.links.first { $0.id == id }!.style
                    style.color = color
                    map.setStyle(style, ofLink: id)
                }
            case .background:
                map.setBackground(color)
            }
        }
    }

    private var selectedNode: NodeID? {
        guard let nodes = canvasView?.inspected.nodes, nodes.count == 1 else { return nil }
        return nodes.first
    }

    @objc private func webAddressEntered(_ sender: NSTextField) {
        let address = sender.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        commitToSelectedNode("Web Address", field: "webAddress") { map, node in
            map.setWebAddress(address, of: node)
        }
    }

    @objc private func linkTextEntered(_ sender: NSTextField) {
        guard let canvasView, canvasView.inspected.links.count == 1, let link = canvasView.inspected.links.first else { return }
        let text = sender.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        canvasView.editFromInspector("Link Text", field: "linkText", continuing: false) { (map) throws(EditRejection) in
            try map.setText(text, ofLink: link)
        }
    }

    func textDidEndEditing(_ notification: Notification) {
        guard notification.object as? NSTextView === note else { return }
        noteEntered()
    }

    private func noteEntered() {
        let text = note.string
        commitToSelectedNode("Note", field: "note") { map, node in
            map.setNote(text, of: node)
        }
    }

    /// True while the note, the web address or the link text is being typed, and not yet
    /// applied.
    var isTyping: Bool {
        webAddress.currentEditor() != nil || linkText.currentEditor() != nil || note.window?.firstResponder === note
    }

    /// The note, the web address and the link text are applied when they lose the
    /// keyboard, which saving does not wait for.
    func commitTyping() {
        if webAddress.currentEditor() != nil {
            webAddressEntered(webAddress)
        }
        if linkText.currentEditor() != nil {
            linkTextEntered(linkText)
        }
        if note.window?.firstResponder === note {
            noteEntered()
        }
    }

    private func commitToSelectedNode(_ name: String, field: String, _ change: (inout MindMap, NodeID) -> Void) {
        guard let canvasView, let node = selectedNode else { return }
        canvasView.editFromInspector(name, field: field, continuing: false) { map in
            change(&map, node)
        }
    }

    private func chosenTheme(_ button: NSPopUpButton, in map: MindMap) -> Theme? {
        guard let value = button.selectedItem?.representedObject as? String, !value.isEmpty else { return nil }
        let id = ThemeID(value)
        return map.themes[id] ?? Library.shared.styles.theme(id)
    }

    @objc private func chooseMapTheme(_ sender: NSPopUpButton) {
        guard let canvasView, let theme = chosenTheme(sender, in: canvasView.inspected.canvas.map) else { return }
        canvasView.editFromInspector("Map Theme", field: "mapTheme", continuing: false) { map in
            map.setDefaultTheme(theme)
        }
    }

    @objc private func toggleMainNodesUsePalette(_ sender: NSButton) {
        canvasView?.editFromInspector("Main Node Colors", field: "mainNodesUsePalette", continuing: false) { map in
            map.setMainNodesUsePalette(sender.state == .on)
        }
    }

    @objc private func saveMapThemeToLibrary(_ sender: NSButton) {
        guard let map = canvasView?.inspected.canvas.map else { return }
        Library.shared.change { $0.save(map.themes[map.defaultTheme]!) }
    }

    @objc private func removeMapThemeFromLibrary(_ sender: NSButton) {
        guard let map = canvasView?.inspected.canvas.map else { return }
        Library.shared.change { $0.deleteTheme(map.defaultTheme) }
    }

    @objc private func chooseNodeTheme(_ sender: NSPopUpButton) {
        guard let canvasView else { return }
        let (canvas, nodes, _) = canvasView.inspected
        let theme = chosenTheme(sender, in: canvas.map)
        canvasView.editFromInspector("Theme", field: "nodeTheme", continuing: false) { (map) throws(EditRejection) in
            for id in nodes {
                try map.setOwnTheme(theme, of: id)
            }
        }
    }
}
