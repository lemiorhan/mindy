import AppKit
import MindyCore

final class MindMapDocument: NSDocument {
    static let mindyType = "local.mindy.map"
    static let xmindType = "org.xmind.openformat.xmind"

    private(set) var map = MindMap()
    var importedFrom: URL?
    private weak var canvasView: CanvasView?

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
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1024, height: 720),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        let scrollView = NSScrollView(frame: window.contentLayoutRect)
        scrollView.contentView = CenteringClipView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.allowsMagnification = true
        scrollView.minMagnification = 0.05
        scrollView.backgroundColor = .white
        let canvasView = CanvasView(map: map, document: self)
        self.canvasView = canvasView
        scrollView.documentView = canvasView
        window.contentView = scrollView
        fit(canvasView, in: scrollView)
        window.center()
        addWindowController(NSWindowController(window: window))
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
                map = try MindMap(xmind: data)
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

    override func prepareSavePanel(_ savePanel: NSSavePanel) -> Bool {
        if fileURL == nil, let importedFrom {
            savePanel.directoryURL = importedFrom.deletingLastPathComponent()
        }
        return super.prepareSavePanel(savePanel)
    }
}
