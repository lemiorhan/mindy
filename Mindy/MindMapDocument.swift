import AppKit
import MindyCore

final class MindMapDocument: NSDocument {
    static let mindyType = "io.github.lemiorhan.mindy.map"
    static let xmindType = "org.xmind.openformat.xmind"

    private(set) var map = MindMap()
    var importedFrom: URL?
    /// What an imported XMind file has that Mindy did not read, shown once as it opens.
    private var importReport: [String: Int] = [:]
    private weak var canvasView: CanvasView?
    private weak var sidebar: SidebarViewController?
    private weak var sidebarItem: NSSplitViewItem?
    private weak var inspector: InspectorViewController?
    private var toolbar: WindowToolbar?
    private var terminal: TerminalPanel?
    private var requests = ClaudeRequests()
    private var claudeMeasurer = NodeMeasurer()
    /// The conversation Claude Code last reported for this map, which the next start
    /// continues.
    private(set) var claudeSession: ClaudeSession?

    private var registeredKey: String?

    /// The key that reaches this map through the server, and no other map.
    var claudeKey: String {
        if let registeredKey {
            return registeredKey
        }
        let key = Claude.server.register(self)
        registeredKey = key
        return key
    }

    /// Every undo step keeps a whole copy of the map (`docs/plan.md`, T8).
    override init() {
        super.init()
        undoManager?.levelsOfUndo = 100
    }

    /// One undo step. Undo puts back the whole map as it was before the change. Undo and
    /// redo come back here, so they too end the step Claude's changes go into.
    func change(to newMap: MindMap, named name: String) {
        requests.userChanged()
        step(to: newMap, named: name)
    }

    private func step(to newMap: MindMap, named name: String) {
        let previous = map
        undoManager?.registerUndo(withTarget: self) { document in
            document.change(to: previous, named: name)
        }
        undoManager?.setActionName(name)
        show(newMap)
    }

    /// A step whose undo group closes at once. A change of Claude's comes outside an event,
    /// and AppKit closes the group it opens by itself only at the next event, so the next
    /// request would join it, and the map would not count as edited until then.
    private func stepNow(to newMap: MindMap, named name: String) {
        undoManager?.groupsByEvent = false
        undoManager?.beginUndoGrouping()
        step(to: newMap, named: name)
        undoManager?.endUndoGrouping()
        undoManager?.groupsByEvent = true
    }

    /// Changes the map inside the last undo step, so a title typed key by key is undone at
    /// once. After a save the change starts a step of its own, so that undoing it goes back
    /// to what was saved.
    func amend(to newMap: MindMap, named name: String) {
        requests.userChanged()
        guard isDocumentEdited else { return step(to: newMap, named: name) }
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
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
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
        // The canvas reaches under the toolbar, and the clip view's bounds would take in the
        // hidden strip. Fitting, the minimap and centering a node take those bounds to be the
        // visible canvas. Pinned to the safe area, the scroll view starts below the toolbar;
        // the plain view around it is what it is pinned to.
        let canvasArea = NSView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        canvasArea.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: canvasArea.safeAreaLayoutGuide.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: canvasArea.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: canvasArea.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: canvasArea.trailingAnchor),
        ])
        // A plain split view, not a controller: a split view controller here would answer
        // Show Sidebar and Show Inspector for the canvas, and it has neither.
        let middle = NSSplitView()
        middle.isVertical = false
        middle.dividerStyle = .thin
        middle.addArrangedSubview(canvasArea)
        let canvasController = NSViewController()
        canvasController.view = middle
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
        let toolbar = WindowToolbar(canvasView: canvasView)
        self.toolbar = toolbar
        window.toolbar = toolbar.toolbar
        window.toolbarStyle = .unified
        window.setContentSize(size)
        window.initialFirstResponder = canvasView
        sidebar.canvasView = canvasView
        inspector.canvasView = canvasView
        terminal = TerminalPanel(document: self, canvasView: canvasView, split: split, middle: middle)
        window.layoutIfNeeded()
        fit(canvasView, in: scrollView)
        window.center()
        // The terminal panel's own window is the document's too, so closing the map's must
        // still close the document.
        let windowController = NSWindowController(window: window)
        windowController.shouldCloseDocument = true
        addWindowController(windowController)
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

    static let zoomStep: CGFloat = 1.25

    @objc func zoomIn(_ sender: Any?) {
        zoom(to: (canvasView?.enclosingScrollView?.magnification ?? 1) * Self.zoomStep)
    }

    @objc func zoomOut(_ sender: Any?) {
        zoom(to: (canvasView?.enclosingScrollView?.magnification ?? 1) / Self.zoomStep)
    }

    @objc func zoomToActualSize(_ sender: Any?) {
        zoom(to: 1)
    }

    @objc func zoomToFit(_ sender: Any?) {
        guard let canvasView, let scrollView = canvasView.enclosingScrollView else { return }
        fit(canvasView, in: scrollView)
    }

    @objc func toggleTerminal(_ sender: Any?) {
        terminal?.toggle()
    }

    @objc func placeTerminal(_ sender: NSMenuItem) {
        terminal?.place(TerminalPlacement(rawValue: sender.representedObject as! String)!)
    }

    /// The terminal in its own window takes the keyboard without changing the map
    /// window's first responder, so an editor left open there would keep Claude waiting.
    /// A field that does not, such as the search, keeps the keyboard.
    func endEditing() {
        guard isUserEditing else { return }
        canvasView?.endEditing()
        canvasView?.window?.makeFirstResponder(canvasView)
    }

    override func close() {
        terminal?.end()
        if let registeredKey {
            Claude.server.unregister(registeredKey)
        }
        super.close()
    }

    /// Closing the map's window while Claude works asks first. Claude stops with the
    /// window (docs/kararlar.md, "Terminal paneli").
    override func canClose(
        withDelegate delegate: Any, shouldClose shouldCloseSelector: Selector?, contextInfo: UnsafeMutableRawPointer?
    ) {
        guard requests.isClaudeWorking, let window = windowControllers.first(where: \.shouldCloseDocument)?.window else {
            return super.canClose(withDelegate: delegate, shouldClose: shouldCloseSelector, contextInfo: contextInfo)
        }
        let alert = NSAlert()
        alert.messageText = "Claude is still working on \u{201C}\(displayName ?? "this map")\u{201D}."
        alert.informativeText = "Closing the map stops Claude."
        alert.addButton(withTitle: "Close")
        alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: window) { response in
            if response == .alertFirstButtonReturn {
                super.canClose(withDelegate: delegate, shouldClose: shouldCloseSelector, contextInfo: contextInfo)
            } else if let shouldCloseSelector {
                let object = delegate as! NSObject
                typealias ShouldClose = @convention(c) (NSObject, Selector, NSDocument, Bool, UnsafeMutableRawPointer?) -> Void
                unsafeBitCast(object.method(for: shouldCloseSelector), to: ShouldClose.self)(
                    object, shouldCloseSelector, self, false, contextInfo)
            }
        }
    }

    override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        switch item.action {
        case #selector(toggleTerminal(_:)):
            (item as? NSMenuItem)?.title = terminal?.isShown == true ? "Hide Terminal" : "Show Terminal"
            return terminal != nil
        case #selector(placeTerminal(_:)):
            if let item = item as? NSMenuItem {
                item.state = item.representedObject as? String == terminal?.placement.rawValue ? .on : .off
            }
            return terminal != nil
        case #selector(export(_:)):
            return canvasView.flatMap { CanvasExport(canvas: $0.inspected.canvas) } != nil
        case #selector(zoomIn(_:)):
            return canvasView?.enclosingScrollView?.canZoomIn ?? false
        case #selector(zoomOut(_:)):
            return canvasView?.enclosingScrollView?.canZoomOut ?? false
        default:
            return super.validateUserInterfaceItem(item)
        }
    }

    private func zoom(to magnification: CGFloat) {
        guard let scrollView = canvasView?.enclosingScrollView else { return }
        let visible = scrollView.contentView.bounds
        scrollView.setMagnification(magnification, centeredAt: NSPoint(x: visible.midX, y: visible.midY))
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

    /// Shows the whole map in the middle of the canvas, but never larger than its real size.
    private func fit(_ canvasView: CanvasView, in scrollView: NSScrollView) {
        let map = canvasView.mapRect.insetBy(dx: -40, dy: -40)
        let visible = scrollView.contentSize
        scrollView.magnification = min(1, visible.width / map.width, visible.height / map.height)
        canvasView.centerMap()
    }

    /// AppKit reads on the main thread while `canConcurrentlyReadDocuments(ofType:)`
    /// returns false, which Mindy does not override.
    override func read(from data: Data, ofType typeName: String) throws {
        switch typeName {
        case Self.mindyType:
            let decoded: MindMap
            do {
                decoded = try MindMap(mindy: data)
            } catch {
                throw CocoaError(.fileReadCorruptFile, userInfo: [NSLocalizedFailureReasonErrorKey: error.message])
            }
            MainActor.assumeIsolated { map = decoded }
        case Self.xmindType:
            let imported: XMindImport
            do {
                imported = try XMindImport(data: data)
            } catch {
                throw CocoaError(.fileReadCorruptFile, userInfo: [NSLocalizedFailureReasonErrorKey: error.message])
            }
            let (decoded, skipped) = (imported.map, imported.skipped)
            MainActor.assumeIsolated {
                map = decoded
                importReport = skipped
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
        // A map saved under a new path continues the same conversation there.
        super.save(to: url, ofType: typeName, for: saveOperation) { [weak self] error in
            if error == nil, saveOperation != .autosaveElsewhereOperation, let session = self?.claudeSession {
                Claude.remember(session, of: url)
            }
            completionHandler(error)
        }
    }

    override func prepareSavePanel(_ savePanel: NSSavePanel) -> Bool {
        if fileURL == nil, let importedFrom {
            savePanel.directoryURL = importedFrom.deletingLastPathComponent()
        }
        return super.prepareSavePanel(savePanel)
    }
}

/// Claude Code reads and changes the map through the server (ADR 0004). What Claude changes
/// in one request is one undo step, "Undo Claude" (docs/kararlar.md, "Claude ve harita").
extension MindMapDocument: MapHost {
    var selection: Set<NodeID> { canvasView?.inspected.nodes ?? [] }
    var linkSelection: Set<LinkID> { canvasView?.inspected.links ?? [] }
    var isUserEditing: Bool { (canvasView?.isUserEditing ?? false) || (inspector?.isTyping ?? false) }

    /// After a save the change starts a step of its own, as the user's do in `amend`.
    func apply(_ changes: [MapChange]) throws(MapChangeRejection) -> [String: NodeID] {
        var newMap = map
        let labels = try newMap.apply(changes, measurer: &claudeMeasurer)
        guard newMap != map else { return labels }
        let changed = newMap.changedNodes(since: map)
        if requests.claudeChanges() || !isDocumentEdited {
            stepNow(to: newMap, named: "Claude")
        } else {
            show(newMap)
        }
        canvasView?.highlight(changed)
        return labels
    }

    func claudeHook(_ hook: ClaudeHook) {
        switch hook {
        case .sessionStarted(let session):
            claudeSession = session
            if let fileURL {
                Claude.remember(session, of: fileURL)
            }
            terminal?.claudeStarted()
        case .requestStarted:
            requests.requestStarted()
        case .requestEnded:
            requests.requestEnded()
        }
        toolbar?.showClaudeWorking(requests.isClaudeWorking)
    }

    /// The shell has the terminal again, so Claude is not working, whatever the hooks said.
    func claudeQuit() {
        requests.requestEnded()
        toolbar?.showClaudeWorking(false)
    }
}

/// Read from the scroll view rather than kept beside it, since a pinch zooms without going
/// through the zoom commands.
extension NSScrollView {
    var canZoomIn: Bool { magnification < maxMagnification }
    var canZoomOut: Bool { magnification > minMagnification }
}
