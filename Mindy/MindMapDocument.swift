import AppKit
import MindyCore

final class MindMapDocument: NSDocument {
    static let mindyType = "local.mindy.map"
    static let xmindType = "org.xmind.openformat.xmind"

    private(set) var map = MindMap()
    var importedFrom: URL?
    /// What an imported XMind file has that Mindy did not read, shown once as it opens.
    private var importReport: [String: Int] = [:]
    private weak var canvasView: CanvasView?
    private weak var sidebar: SidebarViewController?
    private weak var sidebarItem: NSSplitViewItem?
    private weak var inspector: InspectorViewController?

    /// Every undo step keeps a whole copy of the map (`docs/plan.md`, T8).
    override init() {
        super.init()
        undoManager?.levelsOfUndo = 100
    }

    /// One undo step. Undo puts back the whole map as it was before the change.
    func change(to newMap: MindMap, named name: String) {
        let previous = map
        undoManager?.registerUndo(withTarget: self) { document in
            document.change(to: previous, named: name)
        }
        undoManager?.setActionName(name)
        show(newMap)
    }

    /// Changes the map inside the last undo step, so a title typed key by key is undone at
    /// once. After a save the change starts a step of its own, so that undoing it goes back
    /// to what was saved.
    func amend(to newMap: MindMap, named name: String) {
        guard isDocumentEdited else { return change(to: newMap, named: name) }
        show(newMap)
    }

    private func show(_ newMap: MindMap) {
        map = newMap
        canvasView?.show(newMap)
    }

    override func makeWindowControllers() {
        let size = NSSize(width: 1024 + SidebarViewController.width, height: 720)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        let scrollView = NSScrollView(frame: window.contentLayoutRect)
        scrollView.setAccessibilityIdentifier("canvasArea")
        scrollView.contentView = CenteringClipView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.allowsMagnification = true
        scrollView.minMagnification = 0.05
        let canvasView = CanvasView(map: map, document: self)
        self.canvasView = canvasView
        scrollView.documentView = canvasView
        let canvasController = NSViewController()
        canvasController.view = scrollView
        let sidebar = SidebarViewController()
        let sidebarItem = NSSplitViewItem(sidebarWithViewController: sidebar)
        sidebarItem.minimumThickness = SidebarViewController.width
        self.sidebar = sidebar
        self.sidebarItem = sidebarItem
        let inspector = InspectorViewController()
        self.inspector = inspector
        let split = NSSplitViewController()
        split.addSplitViewItem(sidebarItem)
        split.addSplitViewItem(NSSplitViewItem(viewController: canvasController))
        let inspectorItem = NSSplitViewItem(inspectorWithViewController: inspector)
        inspectorItem.minimumThickness = InspectorViewController.width
        split.addSplitViewItem(inspectorItem)
        window.contentViewController = split
        window.setContentSize(size)
        window.initialFirstResponder = canvasView
        sidebar.canvasView = canvasView
        inspector.canvasView = canvasView
        window.layoutIfNeeded()
        fit(canvasView, in: scrollView)
        window.center()
        addWindowController(NSWindowController(window: window))
        DispatchQueue.main.async { [weak self] in
            self?.showImportReport(in: window) {
                self?.offerLibraryChanges(in: window)
            }
        }
    }

    @objc func showSearch(_ sender: Any?) {
        canvasView?.endEditing()
        sidebarItem?.isCollapsed = false
        sidebar?.focusSearch()
    }

    @objc func export(_ sender: Any?) {
        guard let window = windowControllers.first?.window, let canvasView else { return }
        let (canvas, selection, _) = canvasView.inspected
        let panel = NSSavePanel()
        panel.nameFieldStringValue = displayName
        if let folder = (fileURL ?? importedFrom)?.deletingLastPathComponent() {
            panel.directoryURL = folder
        }
        let options = ExportOptions(panel: panel, hasSelection: !selection.isEmpty)
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            let drawn = options.selectionOnly ? canvas.part(from: selection) : canvas
            do {
                try options.format.data(of: CanvasExport(canvas: drawn)!).write(to: url, options: .atomic)
            } catch {
                self?.presentError(error, modalFor: window, delegate: nil, didPresent: nil, contextInfo: nil)
            }
        }
    }

    override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(export(_:)) {
            return canvasView.flatMap { CanvasExport(canvas: $0.inspected.canvas) } != nil
        }
        return super.validateUserInterfaceItem(item)
    }

    /// A window shows one sheet at a time, so the next one waits for this one to close.
    private func showImportReport(in window: NSWindow, then next: @escaping () -> Void) {
        guard !importReport.isEmpty else { return next() }
        let alert = NSAlert()
        alert.messageText = "Some of this file was not imported."
        alert.informativeText = importReport.sorted { $0.key < $1.key }
            .map { "\($0.key): \($0.value)" }
            .joined(separator: "\n")
        alert.addButton(withTitle: "OK")
        importReport = [:]
        alert.beginSheetModal(for: window) { _ in next() }
    }

    /// The map keeps its own copy of each theme it uses. When the library's copy of one
    /// differs, the map offers to take it, once, as it opens. Taking it is one undo step.
    private func offerLibraryChanges(in window: NSWindow) {
        let changes = Library.shared.styles.changes(for: map)
        guard !changes.isEmpty else { return }
        let alert = NSAlert()
        alert.messageText = changes.count == 1
            ? "The theme \u{201C}\(changes[0].name)\u{201D} has changed in the library."
            : "\(changes.count) themes this map uses have changed in the library."
        alert.informativeText = "Update the map to the library\u{2019}s version, or keep the map\u{2019}s own copy."
        alert.addButton(withTitle: "Update")
        alert.addButton(withTitle: "Keep Map\u{2019}s Copy")
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .alertFirstButtonReturn else { return }
            var updated = map
            for theme in changes where updated.themes[theme.id] != nil {
                updated.updateTheme(theme)
            }
            change(to: updated, named: "Update Themes")
        }
    }

    /// Shows the whole map, but never larger than its real size.
    private func fit(_ canvasView: CanvasView, in scrollView: NSScrollView) {
        let map = canvasView.mapRect.insetBy(dx: -40, dy: -40)
        let visible = scrollView.contentSize
        scrollView.magnification = min(1, visible.width / map.width, visible.height / map.height)
        let clip = scrollView.contentView
        let centered = CGRect(
            x: map.midX - clip.bounds.width / 2, y: map.midY - clip.bounds.height / 2,
            width: clip.bounds.width, height: clip.bounds.height
        )
        clip.scroll(to: clip.constrainBoundsRect(centered).origin)
        scrollView.reflectScrolledClipView(clip)
    }

    override func read(from data: Data, ofType typeName: String) throws {
        switch typeName {
        case Self.mindyType:
            do {
                map = try MindMap(mindy: data)
            } catch {
                throw CocoaError(.fileReadCorruptFile, userInfo: [NSLocalizedFailureReasonErrorKey: error.message])
            }
        case Self.xmindType:
            do {
                let imported = try XMindImport(data: data)
                map = imported.map
                importReport = imported.skipped
            } catch {
                throw CocoaError(.fileReadCorruptFile, userInfo: [NSLocalizedFailureReasonErrorKey: error.message])
            }
        default:
            throw CocoaError(.featureUnsupported)
        }
    }

    override func data(ofType typeName: String) throws -> Data {
        try map.mindyData()
    }

    override func save(
        to url: URL, ofType typeName: String, for saveOperation: NSDocument.SaveOperationType,
        completionHandler: @escaping ((any Error)?) -> Void
    ) {
        inspector?.commitTyping()
        super.save(to: url, ofType: typeName, for: saveOperation, completionHandler: completionHandler)
    }

    override func prepareSavePanel(_ savePanel: NSSavePanel) -> Bool {
        if fileURL == nil, let importedFrom {
            savePanel.directoryURL = importedFrom.deletingLastPathComponent()
        }
        return super.prepareSavePanel(savePanel)
    }
}
