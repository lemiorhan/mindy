import AppKit
import MindyCore

/// The window's sidebar: a search field, a list and the minimap. The list shows the
/// center nodes while the search field is empty, and the nodes found otherwise.
/// Clicking a row, or Return in the search field, shows a node (`CanvasView.reveal`).
@MainActor
final class SidebarViewController: NSViewController, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate {
    weak var canvasView: CanvasView? {
        didSet {
            let center = NotificationCenter.default
            center.removeObserver(self)
            if let canvasView, let clip = canvasView.enclosingScrollView?.contentView {
                center.addObserver(self, selector: #selector(canvasChanged), name: CanvasView.inspectedDidChange, object: canvasView)
                center.addObserver(self, selector: #selector(visibleAreaChanged), name: NSView.boundsDidChangeNotification, object: clip)
            }
            minimap.canvasView = canvasView
            canvasChanged()
        }
    }

    static let width: CGFloat = 240
    private static let minimapHeight: CGFloat = 160

    private let search = NSSearchField()
    private let list = NSTableView()
    private let minimap = MinimapView()
    private var rows: [(id: NodeID, title: String)] = []
    private var listedMap: MindMap?

    override func loadView() {
        search.setAccessibilityIdentifier("search")
        search.placeholderString = "Search"
        search.sendsSearchStringImmediately = true
        search.delegate = self
        search.target = self
        search.action = #selector(searchChanged(_:))
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("title"))
        column.resizingMask = .autoresizingMask
        list.addTableColumn(column)
        list.headerView = nil
        list.style = .sourceList
        list.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        list.setAccessibilityIdentifier("sidebarList")
        list.dataSource = self
        list.delegate = self
        list.target = self
        list.action = #selector(rowClicked(_:))
        let scroll = NSScrollView()
        scroll.documentView = list
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        let view = NSView()
        for part in [search, scroll, minimap] {
            part.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(part)
        }
        NSLayoutConstraint.activate([
            search.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            search.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            search.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),
            scroll.topAnchor.constraint(equalTo: search.bottomAnchor, constant: 8),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            minimap.topAnchor.constraint(equalTo: scroll.bottomAnchor, constant: 8),
            minimap.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            minimap.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),
            minimap.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -8),
            minimap.heightAnchor.constraint(equalToConstant: Self.minimapHeight),
            view.widthAnchor.constraint(greaterThanOrEqualToConstant: Self.width),
        ])
        self.view = view
    }

    func focusSearch() {
        view.window?.makeFirstResponder(search)
    }

    /// Selection changes post this too, and they leave the map, and so the list, as it was.
    @objc private func canvasChanged() {
        minimap.needsDisplay = true
        guard let map = canvasView?.inspected.canvas.map, map != listedMap else { return }
        listedMap = map
        listRows()
    }

    @objc private func visibleAreaChanged() {
        minimap.needsDisplay = true
    }

    @objc private func searchChanged(_ sender: Any?) {
        listRows()
    }

    private func listRows() {
        guard let map = listedMap else { return }
        let query = search.stringValue
        rows = query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? map.centerList()
            : map.search(query).map { ($0, map.nodes[$0]!.title) }
        list.reloadData()
    }

    @objc private func rowClicked(_ sender: Any?) {
        guard list.clickedRow >= 0 else { return }
        canvasView?.reveal(rows[list.clickedRow].id)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard selector == #selector(NSResponder.insertNewline(_:)) else { return false }
        if let first = rows.first {
            list.selectRowIndexes([0], byExtendingSelection: false)
            canvasView?.reveal(first.id)
        }
        return true
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        rows.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let identifier = NSUserInterfaceItemIdentifier("row")
        let cell = tableView.makeView(withIdentifier: identifier, owner: self) as? NSTableCellView ?? {
            let cell = NSTableCellView()
            cell.identifier = identifier
            let text = NSTextField(labelWithString: "")
            text.lineBreakMode = .byTruncatingTail
            text.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(text)
            cell.textField = text
            NSLayoutConstraint.activate([
                text.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4),
                text.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4),
                text.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            ])
            return cell
        }()
        cell.textField?.stringValue = rows[row].title
        return cell
    }
}

/// The minimap (`Minimap`), with a frame around the part of the canvas on screen. A
/// click or a drag in it scrolls the canvas there.
private final class MinimapView: NSView {
    weak var canvasView: CanvasView?

    init() {
        super.init(frame: .zero)
        clipsToBounds = true
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel("Minimap")
        setAccessibilityIdentifier("minimap")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("MinimapView is not loaded from a nib")
    }

    override var isFlipped: Bool { true }

    private var minimap: Minimap? {
        canvasView.map { Minimap(canvas: $0.inspected.canvas, size: bounds.size) }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let canvasView, let minimap else { return }
        let background = canvasView.inspected.canvas.looks.background
        let shown = { (color: RGBAColor) in canvasView.drawsDark ? DarkMode.color(color) : color }
        NSColor(shown(background)).setFill()
        bounds.fill()
        for box in minimap.boxes {
            NSColor(shown(box.color)).setFill()
            box.frame.fill()
        }
        NSColor.controlAccentColor.setStroke()
        NSBezierPath(rect: minimap.frame(of: canvasView.visibleCanvasRect).insetBy(dx: 0.5, dy: 0.5)).stroke()
        NSColor.separatorColor.setStroke()
        NSBezierPath(rect: bounds.insetBy(dx: 0.5, dy: 0.5)).stroke()
    }

    override func mouseDown(with event: NSEvent) {
        scroll(to: event)
    }

    override func mouseDragged(with event: NSEvent) {
        scroll(to: event)
    }

    private func scroll(to event: NSEvent) {
        guard let canvasView, let minimap else { return }
        canvasView.center(on: minimap.canvasPoint(at: convert(event.locationInWindow, from: nil)))
    }
}
