import AppKit
import MindyCore

/// Exposes every visible node as an accessibility element, because the canvas's nodes
/// are layers, not views, and accessibility finds only views. The e2e tests find nodes
/// through these elements.
final class CanvasView: NSView, NSTextViewDelegate, NSMenuItemValidation, NSToolbarItemValidation {
    private static let margin: CGFloat = 100
    /// How far from a link, on screen, a click still selects it.
    private static let linkReach: CGFloat = 4
    /// How far the mouse moves, on screen, before a press on a node becomes a drag.
    private static let dragThreshold: CGFloat = 3

    private weak var document: MindMapDocument?
    private var measurer: NodeMeasurer
    private var canvas: Canvas
    /// The canvas point at the view's top-left corner.
    private var origin: CGPoint
    private let content: CanvasLayer
    private var nodeElements: [NodeID: NodeElement] = [:]
    private var elementOrder: [NodeID] = []
    private var isMagnifying = false
    private var backingScale: CGFloat?
    private var visibleSize: CGSize?
    private var editor: Editor?
    private var drag: Drag?
    /// The node a link being drawn starts from. The next click on a node ends it there.
    private var linkSource: NodeID?
    /// The second click of a double click on a fold badge finds the badge gone, and
    /// must not add a node or edit one there.
    private var unfoldedByLastClick = false
    /// Kept by the layer that draws it, so accessibility reports what the canvas shows.
    private var selection: Set<NodeID> {
        get { content.selection }
        set {
            content.selection = newValue
            NSAccessibility.post(element: self, notification: .selectedChildrenChanged)
            NotificationCenter.default.post(name: Self.inspectedDidChange, object: self)
        }
    }

    private var linkSelection: Set<LinkID> {
        get { content.linkSelection }
        set {
            content.linkSelection = newValue
            NotificationCenter.default.post(name: Self.inspectedDidChange, object: self)
        }
    }

    static let inspectedDidChange = Notification.Name("MindyCanvasInspectedDidChange")

    /// What the inspector shows: the map as drawn, and what is selected in it.
    var inspected: (canvas: Canvas, nodes: Set<NodeID>, links: Set<LinkID>) {
        (canvas, selection, linkSelection)
    }

    /// Counts the maps shown, so an inspector run knows whether anything else was shown
    /// since its last change, an undo included.
    private var shownMaps = 0
    private var inspectorRun: InspectorRun?

    /// Continuous changes to one field of one selection, such as a drag in the color
    /// panel, are one undo step, until anything else is shown.
    private struct InspectorRun: Equatable {
        let field: String
        let nodes: Set<NodeID>
        let links: Set<LinkID>
        let shownMaps: Int
    }

    private struct Drag {
        let node: NodeID
        let start: CGPoint
        var isMoving = false
    }

    /// The first keystroke in an editor is an undo step of its own; the rest amend it.
    private struct Editor {
        let node: NodeID
        let textView: NSTextView
        /// The node's font and text color, which a run's format is over.
        let font: TextFont
        let color: RGBAColor
        var hasChanged = false
    }

    /// Each run in the editor carries the format it was drawn in, which `reading` needs.
    private static let drawnFormat = NSAttributedString.Key("MindyDrawnFormat")

    init(map: MindMap, document: MindMapDocument) {
        self.document = document
        var measurer = NodeMeasurer()
        canvas = Canvas(map: map, measurer: &measurer)
        self.measurer = measurer
        let area = Self.mapArea(of: canvas)
        origin = area.origin
        content = CanvasLayer(canvas: canvas)
        content.anchorPoint = .zero
        content.bounds = area
        super.init(frame: CGRect(origin: .zero, size: area.size))
        wantsLayer = true
        updateElements()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("CanvasView is not loaded from a nib")
    }

    /// The part of the view the map covers, without the margin around it.
    var mapRect: CGRect {
        (canvas.bounds.isNull ? .zero : canvas.bounds).offsetBy(dx: -origin.x, dy: -origin.y)
    }

    private static func mapArea(of canvas: Canvas) -> CGRect {
        (canvas.bounds.isNull ? .zero : canvas.bounds).insetBy(dx: -margin, dy: -margin).integral
    }

    /// Ends a drag and a link being drawn, since the node they hold may be gone.
    func show(_ map: MindMap) {
        drag = nil
        endLinking()
        canvas = Canvas(map: map, measurer: &measurer)
        selection = selection.filter { canvas.boxes[$0] != nil }
        linkSelection = linkSelection.filter { canvas.structuralLinks[$0] != nil || canvas.relationshipLinks[$0] != nil }
        if let editor, canvas.boxes[editor.node] == nil || map.nodes[editor.node]?.title != editor.textView.string {
            endEditing()
        }
        content.update(to: canvas)
        showBackground()
        fitFrame()
        updateElements()
        placeEditor()
        shownMaps += 1
        NotificationCenter.default.post(name: Self.inspectedDidChange, object: self)
    }

    /// Scrolls the middle of the map to the middle of the clip view. A clip view cannot scroll
    /// past its document, so the view first grows to cover where the clip view goes, and then
    /// fits what is on screen again: a map smaller than the canvas leaves nothing to scroll.
    func centerMap() {
        guard let scrollView = enclosingScrollView else { return }
        let clip = scrollView.contentView
        func centered() -> CGRect {
            CGRect(
                x: mapRect.midX - clip.bounds.width / 2, y: mapRect.midY - clip.bounds.height / 2,
                width: clip.bounds.width, height: clip.bounds.height
            )
        }
        fitFrame(covering: centered().offsetBy(dx: origin.x, dy: origin.y))
        clip.scroll(to: clip.constrainBoundsRect(centered()).origin)
        scrollView.reflectScrolledClipView(clip)
        fitFrame()
    }

    /// Covers the map and everything on screen, so a click anywhere on screen lands on
    /// the canvas. When the covered area grows to the left or top, everything moves
    /// in the view, and the view scrolls by as much, so nothing moves on screen.
    private func fitFrame(covering extra: CGRect = .null) {
        let clip = enclosingScrollView?.contentView
        var covered = Self.mapArea(of: canvas).union(extra)
        if let clip {
            covered = covered.union(clip.bounds.offsetBy(dx: origin.x, dy: origin.y)).integral
        }
        guard covered != CGRect(origin: origin, size: frame.size) else { return }
        let scrolled = clip.map { CGPoint(x: $0.bounds.minX + origin.x - covered.minX, y: $0.bounds.minY + origin.y - covered.minY) }
        origin = covered.origin
        content.bounds = covered
        setFrameSize(covered.size)
        placeEditor()
        if let clip, let scrolled {
            clip.scroll(to: scrolled)
            enclosingScrollView?.reflectScrolledClipView(clip)
        }
    }

    private func updateElements() {
        var elements: [NodeID: NodeElement] = [:]
        for id in canvas.boxes.keys {
            let element = nodeElements[id] ?? NodeElement(id: id, canvasView: self)
            element.setAccessibilityLabel(canvas.map.nodes[id]!.title)
            elements[id] = element
        }
        nodeElements = elements
        elementOrder = elements.keys.sorted { $0.value < $1.value }
    }

    override var isFlipped: Bool { true }

    override var acceptsFirstResponder: Bool { true }

    override func makeBackingLayer() -> CALayer {
        let layer = super.makeBackingLayer()
        layer.addSublayer(content)
        return layer
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.backgroundColor = canvas.looks.background.cgColor
    }

    /// The scroll view shows it past the canvas's edges, when zoomed out.
    private func showBackground() {
        needsDisplay = true
        enclosingScrollView?.backgroundColor = NSColor(cgColor: canvas.looks.background.cgColor) ?? .white
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil, let scrollView = enclosingScrollView else { return }
        showBackground()
        let center = NotificationCenter.default
        scrollView.contentView.postsBoundsChangedNotifications = true
        center.addObserver(self, selector: #selector(visibleAreaChanged), name: NSView.boundsDidChangeNotification, object: scrollView.contentView)
        center.addObserver(self, selector: #selector(magnifyingStarted), name: NSScrollView.willStartLiveMagnifyNotification, object: scrollView)
        center.addObserver(self, selector: #selector(magnifyingEnded), name: NSScrollView.didEndLiveMagnifyNotification, object: scrollView)
        visibleAreaChanged()
    }

    /// AppKit calls this on every zoom step too, with the backing scale unchanged.
    /// Updating the text there would draw all visible text again at each step.
    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        if window?.backingScaleFactor != backingScale {
            updateTextScale()
        }
    }

    /// Scrolling keeps the frame: only a zoom or a resize changes what is on screen enough to cover.
    @objc private func visibleAreaChanged() {
        guard !isMagnifying else { return }
        if let size = enclosingScrollView?.contentView.bounds.size, size != visibleSize {
            visibleSize = size
            fitFrame()
        }
        updateTextScale()
    }

    @objc private func magnifyingStarted() {
        isMagnifying = true
    }

    @objc private func magnifyingEnded() {
        isMagnifying = false
        visibleAreaChanged()
    }

    private func updateTextScale() {
        guard let window, let scrollView = enclosingScrollView else { return }
        backingScale = window.backingScaleFactor
        content.updateTextScale(
            visible: visibleRect.offsetBy(dx: origin.x, dy: origin.y),
            magnification: scrollView.magnification,
            backingScale: window.backingScaleFactor
        )
    }

    // MARK: Navigation

    /// The part of the canvas on screen, in canvas points.
    var visibleCanvasRect: CGRect {
        guard let clip = enclosingScrollView?.contentView else { return .null }
        return clip.bounds.offsetBy(dx: origin.x, dy: origin.y)
    }

    /// Selects the node and scrolls it to the middle of the window, at the same zoom.
    /// Unfolding a node that hides it is an undo step.
    func reveal(_ id: NodeID) {
        edit("Unfold") { $0.reveal(id) }
        linkSelection = []
        selection = [id]
        let box = canvas.boxes[id]!
        center(on: CGPoint(x: box.midX, y: box.midY))
    }

    /// `point` is in canvas points.
    func center(on point: CGPoint) {
        guard let scrollView = enclosingScrollView else { return }
        let clip = scrollView.contentView
        let centered = CGRect(
            x: point.x - origin.x - clip.bounds.width / 2, y: point.y - origin.y - clip.bounds.height / 2,
            width: clip.bounds.width, height: clip.bounds.height
        )
        clip.scroll(to: clip.constrainBoundsRect(centered).origin)
        scrollView.reflectScrolledClipView(clip)
    }

    // MARK: Editing

    /// Makes the change on a copy of the map and hands the copy to the document, which
    /// keeps the undo step and shows the copy here.
    @discardableResult
    private func edit(_ name: String, _ change: (inout MindMap) throws(EditRejection) -> Void) -> Bool {
        endEditing()
        var map = canvas.map
        do {
            try change(&map)
        } catch {
            presentRejection(error)
            return false
        }
        // A node dropped back into its own gap among its siblings changes nothing, and
        // must not leave an undo step or an unsaved document behind.
        guard map != canvas.map else { return true }
        document?.change(to: map, named: name)
        return true
    }

    func editFromInspector(
        _ name: String, field: String, continuing: Bool, _ change: (inout MindMap) throws(EditRejection) -> Void
    ) {
        endEditing()
        var map = canvas.map
        do {
            try change(&map)
        } catch {
            presentRejection(error)
            return
        }
        guard map != canvas.map else { return }
        if continuing, inspectorRun == InspectorRun(field: field, nodes: selection, links: linkSelection, shownMaps: shownMaps) {
            document?.amend(to: map, named: name)
        } else {
            document?.change(to: map, named: name)
        }
        inspectorRun = continuing ? InspectorRun(field: field, nodes: selection, links: linkSelection, shownMaps: shownMaps) : nil
    }

    private func presentRejection(_ rejection: EditRejection) {
        let alert = NSAlert()
        alert.messageText = rejection.message
        if let window {
            alert.beginSheetModal(for: window)
        } else {
            alert.runModal()
        }
    }

    private var onlySelected: NodeID? {
        selection.count == 1 ? selection.first : nil
    }

    private func addFreeNode(at point: CGPoint) {
        var added: NodeID?
        edit("New Node") { map in
            added = map.addFreeNode(at: point)
        }
        if let added {
            selection = [added]
            beginEditing(added)
        }
    }

    /// A folded node opens, so the new node is not hidden as soon as it is made.
    private func addChild(to id: NodeID) {
        var child: NodeID?
        edit("New Node") { map in
            if map.nodes[id]!.isFolded {
                map.setFolded(false, node: id)
            }
            child = map.tab(from: id)
        }
        if let child {
            selection = [child]
            beginEditing(child)
        }
    }

    /// A node with several structural sources is pinned, so a sibling it gets is put
    /// right under it.
    private func addSibling(of id: NodeID) {
        let box = canvas.boxes[id]!
        let underneath = CGPoint(x: box.midX, y: box.maxY + box.height / 2 + 10)
        var sibling: NodeID?
        edit("New Node") { map in
            sibling = map.enter(from: id, placeIfPinned: underneath)
        }
        if let sibling {
            selection = [sibling]
            beginEditing(sibling)
        }
    }

    private func deleteSelection() {
        let nodes = selection
        let links = linkSelection
        guard !nodes.isEmpty || !links.isEmpty else {
            NSSound.beep()
            return
        }
        let places = canvas.places
        edit("Delete") { map in
            map.deleteNodes(nodes)
            map.deleteLinks(links, places: places)
        }
    }

    private func drawLink(from source: NodeID, to target: NodeID) {
        var link: LinkID?
        edit("Draw Link") { (map) throws(EditRejection) in
            link = try map.drawLink(from: source, to: target)
        }
        if let link {
            selection = []
            linkSelection = [link]
        }
    }

    /// The selected nodes the layout can place again: a pinned node with more than one
    /// structural source stays pinned.
    private var unpinnable: Set<NodeID> {
        selection.filter { canvas.map.isPinned($0) && canvas.map.structuralSources(of: $0).count == 1 }
    }

    private var onlySelectedLink: Link? {
        linkSelection.count == 1 ? canvas.map.link(linkSelection.first!) : nil
    }

    // MARK: Menu commands

    @objc func toggleCenter(_ sender: Any?) {
        let nodes = selection
        guard !nodes.isEmpty else { return NSSound.beep() }
        let unmark = nodes.allSatisfy { canvas.map.nodes[$0]!.isCenter }
        let places = canvas.places
        edit(unmark ? "Unmark Central Node" : "Central Node") { map in
            for id in nodes {
                if unmark {
                    map.unmarkCenter(id)
                } else {
                    map.markCenter(id, places: places)
                }
            }
        }
    }

    @objc func toggleFolded(_ sender: Any?) {
        let nodes = selection
        guard !nodes.isEmpty else { return NSSound.beep() }
        let unfold = nodes.allSatisfy { canvas.map.nodes[$0]!.isFolded }
        edit(unfold ? "Unfold" : "Fold") { map in
            for id in nodes {
                map.setFolded(!unfold, node: id)
            }
        }
    }

    /// Adds the marker to every selected node, or removes it when they all have it.
    @objc func chooseMarker(_ sender: NSMenuItem) {
        let marker = Marker.all[sender.tag]
        let nodes = selection
        guard !nodes.isEmpty else { return NSSound.beep() }
        let remove = nodes.allSatisfy { canvas.map.nodes[$0]!.markers.contains(marker) }
        edit(remove ? "Remove Marker" : "Add Marker") { map in
            for id in nodes where map.nodes[id]!.markers.contains(marker) == remove {
                map.toggleMarker(marker, of: id)
            }
        }
    }

    static let largestInsertedImage: CGFloat = 320

    @objc func insertImage(_ sender: Any?) {
        guard let node = onlySelected, let window else { return NSSound.beep() }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .OK, let url = panel.url else { return }
            guard let data = try? Data(contentsOf: url), let image = NodeImage(data: data, maxSide: Self.largestInsertedImage) else {
                let alert = NSAlert()
                alert.messageText = "\u{201C}\(url.lastPathComponent)\u{201D} is not an image Mindy can read."
                alert.beginSheetModal(for: window)
                return
            }
            edit("Insert Image") { map in
                map.setImage(image, of: node)
            }
        }
    }

    @objc func removeImage(_ sender: Any?) {
        let nodes = selection.filter { canvas.map.nodes[$0]?.image != nil }
        guard !nodes.isEmpty else { return NSSound.beep() }
        edit("Remove Image") { map in
            for id in nodes {
                map.setImage(nil, of: id)
            }
        }
    }

    @objc func openWebAddress(_ sender: Any?) {
        guard let node = onlySelected.flatMap({ canvas.map.nodes[$0] }), let address = node.webAddress,
              let url = URL(string: address)
        else {
            return NSSound.beep()
        }
        if !node.webAddressOpensWithoutAsking {
            let alert = NSAlert()
            alert.messageText = "This address is not a web page. Open it anyway?"
            alert.informativeText = address
            alert.addButton(withTitle: "Cancel")
            alert.addButton(withTitle: "Open")
            guard alert.runModal() == .alertSecondButtonReturn else { return }
        }
        NSWorkspace.shared.open(url)
    }

    @objc func unpinSelection(_ sender: Any?) {
        let nodes = unpinnable
        guard !nodes.isEmpty else { return NSSound.beep() }
        edit("Unpin") { map in
            map.unpin(nodes)
        }
    }

    @objc func startDrawingLink(_ sender: Any?) {
        guard let id = onlySelected else { return NSSound.beep() }
        endEditing()
        endLinking()
        linkSource = id
        NSCursor.crosshair.push()
    }

    private func endLinking() {
        guard linkSource != nil else { return }
        linkSource = nil
        content.guide = nil
        NSCursor.pop()
    }

    @objc func toggleStructural(_ sender: Any?) {
        guard let link = onlySelectedLink else { return NSSound.beep() }
        let places = canvas.places
        edit("Structural Link") { (map) throws(EditRejection) in
            try map.setStructural(!link.isStructural, link: link.id, places: places)
        }
    }

    /// The Layout menu's items, in order; an item's tag is its index here.
    static let layoutChoices: [(title: String, layout: Layout)] = [
        ("Map", .map(.balanced)), ("Logic Right", .logicRight), ("Logic Left", .logicLeft), ("Org Chart", .orgChart),
    ]

    /// Choosing the map for a node that already lays out as one keeps its balance.
    @objc func chooseLayout(_ sender: NSMenuItem) {
        let nodes = selection
        guard !nodes.isEmpty else { return NSSound.beep() }
        let layout = Self.layoutChoices[sender.tag].layout
        edit(sender.title) { (map) throws(EditRejection) in
            for id in nodes where !(Self.isMap(layout) && map.mapBalance(of: id) != nil) {
                try map.setOwnLayout(layout, of: id)
            }
        }
    }

    /// A folded map hides its main nodes, so there is no side to keep them on when it
    /// stops being balanced.
    private var togglableMap: (id: NodeID, balance: MapBalance)? {
        guard let id = onlySelected, let balance = canvas.map.mapBalance(of: id),
              balance != .balanced || !canvas.map.nodes[id]!.isFolded
        else { return nil }
        return (id, balance)
    }

    @objc func toggleBalanced(_ sender: Any?) {
        guard let (id, balance) = togglableMap else { return NSSound.beep() }
        let layout: Layout = balance == .balanced ? .map(.unbalanced(rightCount: canvas.rightCount(of: id))) : .map(.balanced)
        edit("Balanced Map") { (map) throws(EditRejection) in
            try map.setOwnLayout(layout, of: id)
        }
    }

    private static func isMap(_ layout: Layout) -> Bool {
        if case .map = layout { true } else { false }
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        let nodes = selection.compactMap { canvas.map.nodes[$0] }
        switch item.action {
        case #selector(toggleCenter(_:)):
            item.state = !nodes.isEmpty && nodes.allSatisfy(\.isCenter) ? .on : .off
            return !nodes.isEmpty
        case #selector(toggleFolded(_:)):
            item.state = !nodes.isEmpty && nodes.allSatisfy(\.isFolded) ? .on : .off
            return !nodes.isEmpty
        case #selector(unpinSelection(_:)):
            return !unpinnable.isEmpty
        case #selector(toggleStrikethrough(_:)):
            return editor != nil
        case #selector(chooseMarker(_:)):
            let marker = Marker.all[item.tag]
            item.state = !nodes.isEmpty && nodes.allSatisfy { $0.markers.contains(marker) } ? .on : .off
            return !nodes.isEmpty
        case #selector(insertImage(_:)):
            return onlySelected != nil
        case #selector(removeImage(_:)):
            return nodes.contains { $0.image != nil }
        case #selector(openWebAddress(_:)):
            return onlySelected.flatMap { canvas.map.nodes[$0]?.webAddress } != nil
        case #selector(startDrawingLink(_:)):
            return onlySelected != nil
        case #selector(toggleStructural(_:)):
            item.state = onlySelectedLink?.isStructural == true ? .on : .off
            return onlySelectedLink != nil
        case #selector(chooseLayout(_:)):
            let choice = Self.layoutChoices[item.tag].layout
            let places = canvas.places
            let layouts = nodes.map { canvas.map.layout(of: $0.id, places: places) }
            let chosen = !layouts.isEmpty && layouts.allSatisfy { Self.isMap(choice) ? Self.isMap($0) : $0 == choice }
            item.state = chosen ? .on : .off
            return !nodes.isEmpty && (!Self.isMap(choice) || nodes.allSatisfy { canvas.map.structuralSources(of: $0.id).isEmpty })
        case #selector(toggleBalanced(_:)):
            item.state = onlySelected.flatMap(canvas.map.mapBalance) == .balanced ? .on : .off
            return togglableMap != nil
        case #selector(delete(_:)):
            return !selection.isEmpty || !linkSelection.isEmpty
        default:
            return true
        }
    }

    private func beginEditing(_ id: NodeID, typing text: String? = nil) {
        endEditing()
        guard let area = content.textArea(of: id) else { return }
        let textView = NSTextView(frame: .zero)
        textView.isRichText = true
        textView.importsGraphics = false
        textView.allowsUndo = false
        textView.drawsBackground = false
        textView.isVerticallyResizable = false
        textView.insertionPointColor = NSColor(area.color)
        textView.textContainerInset = .zero
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = switch area.alignment {
        case .left: .left
        case .center: .center
        case .right: .right
        }
        let node = canvas.map.nodes[id]!
        let runs = node.titleRuns.isEmpty ? [TitleRun(text: node.title)] : node.titleRuns
        let attributes = { (format: TextFormat) in
            Self.attributes(of: format, over: area.font, color: area.color, paragraph: paragraph)
        }
        textView.textStorage?.setAttributedString(runs.reduce(into: NSMutableAttributedString()) { title, run in
            title.append(NSAttributedString(string: run.text, attributes: attributes(run.format)))
        })
        textView.typingAttributes = attributes(runs[0].format)
        textView.delegate = self
        addSubview(textView)
        editor = Editor(node: id, textView: textView, font: area.font, color: area.color)
        content.editing = id
        placeEditor()
        window?.makeFirstResponder(textView)
        textView.selectAll(nil)
        if let text {
            textView.insertText(text, replacementRange: textView.selectedRange())
        }
    }

    /// The editor is a little wider than the text area, so it does not break a line
    /// the measured text did not break.
    private func placeEditor() {
        guard let editor, let area = content.textArea(of: editor.node) else { return }
        editor.textView.frame = area.frame.offsetBy(dx: -origin.x, dy: -origin.y).insetBy(dx: -2, dy: 0)
    }

    func endEditing() {
        guard let editor else { return }
        self.editor = nil
        content.editing = nil
        let wasFirstResponder = window?.firstResponder === editor.textView
        editor.textView.delegate = nil
        editor.textView.removeFromSuperview()
        if wasFirstResponder {
            window?.makeFirstResponder(self)
        }
    }

    private static func attributes(
        of format: TextFormat, over font: TextFont, color: RGBAColor, paragraph: NSParagraphStyle
    ) -> [NSAttributedString.Key: Any] {
        var attributes: [NSAttributedString.Key: Any] = [
            .font: NodeMeasurer.font(format.font(over: font)) as NSFont,
            .foregroundColor: NSColor(format.color ?? color),
            .paragraphStyle: paragraph,
            drawnFormat: format,
        ]
        if format.underline == true {
            attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue
        }
        if format.strikethrough == true {
            attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
        }
        return attributes
    }

    /// Text pasted from elsewhere carries no drawn format, and is read as it shows.
    private func editedRuns(_ editor: Editor) -> [TitleRun] {
        let storage = editor.textView.textStorage!
        var runs: [TitleRun] = []
        storage.enumerateAttributes(in: NSRange(location: 0, length: storage.length)) { attributes, range, _ in
            let drawn = attributes[Self.drawnFormat] as? TextFormat ?? TextFormat()
            let font = attributes[.font] as? NSFont ?? NodeMeasurer.font(drawn.font(over: editor.font)) as NSFont
            let text = storage.attributedSubstring(from: range).string
            let format = drawn.reading(
                font: font as CTFont, text: text,
                color: (attributes[.foregroundColor] as? NSColor).flatMap(RGBAColor.init) ?? editor.color,
                underline: (attributes[.underlineStyle] as? Int ?? 0) != 0,
                strikethrough: (attributes[.strikethroughStyle] as? Int ?? 0) != 0,
                over: editor.font, textColor: editor.color
            )
            runs.append(TitleRun(text: text, format: format))
        }
        return runs
    }

    /// Strikes the selected text through, or clears it when the selection starts struck.
    @objc func toggleStrikethrough(_ sender: Any?) {
        guard let textView = editor?.textView else { return NSSound.beep() }
        let range = textView.selectedRange()
        guard range.length > 0 else {
            let struck = (textView.typingAttributes[.strikethroughStyle] as? Int ?? 0) != 0
            textView.typingAttributes[.strikethroughStyle] = struck ? nil : NSUnderlineStyle.single.rawValue
            return
        }
        let storage = textView.textStorage!
        let struck = (storage.attribute(.strikethroughStyle, at: range.location, effectiveRange: nil) as? Int ?? 0) != 0
        guard textView.shouldChangeText(in: range, replacementString: nil) else { return }
        if struck {
            storage.removeAttribute(.strikethroughStyle, range: range)
        } else {
            storage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: range)
        }
        textView.didChangeText()
    }

    func textDidChange(_ notification: Notification) {
        guard let editor, let document else { return }
        var map = canvas.map
        map.setTitle(editedRuns(editor), of: editor.node)
        if editor.hasChanged {
            document.amend(to: map, named: "Typing")
        } else {
            self.editor?.hasChanged = true
            document.change(to: map, named: "Typing")
        }
    }

    func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard let node = editor?.node else { return false }
        switch selector {
        case #selector(insertTab(_:)):
            endEditing()
            addChild(to: node)
        case #selector(insertNewline(_:)) where NSApp.currentEvent?.modifierFlags.contains(.shift) == true:
            textView.insertNewlineIgnoringFieldEditor(nil)
        case #selector(insertNewline(_:)):
            endEditing()
            addSibling(of: node)
        case #selector(cancelOperation(_:)):
            endEditing()
        case #selector(insertBacktab(_:)):
            break
        default:
            return false
        }
        return true
    }

    // MARK: Keys

    override func keyDown(with event: NSEvent) {
        interpretKeyEvents([event])
    }

    override func insertTab(_ sender: Any?) {
        guard let id = onlySelected else { return NSSound.beep() }
        addChild(to: id)
    }

    override func insertNewline(_ sender: Any?) {
        guard let id = onlySelected else { return NSSound.beep() }
        addSibling(of: id)
    }

    /// Tab, for a toolbar button. A button leaves the keyboard where it was, so a note
    /// still being typed is first applied to its own node, before the selection moves.
    @objc func addNode(_ sender: Any?) {
        window?.makeFirstResponder(self)
        insertTab(sender)
    }

    /// Return, for a toolbar button, as `addNode(_:)` is Tab.
    @objc func addSiblingNode(_ sender: Any?) {
        window?.makeFirstResponder(self)
        insertNewline(sender)
    }

    /// Draw Link, for a toolbar button. A note still being typed is applied before drawing
    /// starts: applying it shows the map again, and that ends a link being drawn.
    @objc func drawLinkFromToolbar(_ sender: Any?) {
        window?.makeFirstResponder(self)
        startDrawingLink(sender)
    }

    /// Every toolbar button aimed at the canvas acts on the one selected node.
    func validateToolbarItem(_ item: NSToolbarItem) -> Bool {
        onlySelected != nil
    }

    override func deleteBackward(_ sender: Any?) {
        deleteSelection()
    }

    override func deleteForward(_ sender: Any?) {
        deleteSelection()
    }

    @objc func delete(_ sender: Any?) {
        deleteSelection()
    }

    /// Typing on a selected node replaces its title.
    override func insertText(_ insertString: Any) {
        let text = (insertString as? String) ?? (insertString as? NSAttributedString)?.string
        guard let id = onlySelected, let text else { return NSSound.beep() }
        beginEditing(id, typing: text)
    }

    // MARK: Mouse

    private func canvasPoint(of event: NSEvent) -> CGPoint {
        let point = convert(event.locationInWindow, from: nil)
        return CGPoint(x: point.x + origin.x, y: point.y + origin.y)
    }

    /// A length on screen, in canvas units.
    private func onCanvas(_ length: CGFloat) -> CGFloat {
        length / (enclosingScrollView?.magnification ?? 1)
    }

    override func mouseDown(with event: NSEvent) {
        endEditing()
        let point = canvasPoint(of: event)
        if event.clickCount > 1, unfoldedByLastClick {
            return
        }
        unfoldedByLastClick = false
        if linkSource == nil, let folded = canvas.foldBadge(at: point) {
            unfoldedByLastClick = true
            edit("Unfold") { map in
                map.setFolded(false, node: folded)
            }
            return
        }
        let hit = canvas.node(at: point)
        if let source = linkSource {
            endLinking()
            if let hit {
                drawLink(from: source, to: hit)
            }
            return
        }
        if event.clickCount == 2 {
            if let hit {
                selection = [hit]
                beginEditing(hit)
            } else {
                addFreeNode(at: point)
            }
            return
        }
        let link = hit == nil ? canvas.link(at: point, tolerance: onCanvas(Self.linkReach)) : nil
        if event.modifierFlags.contains(.shift) {
            if let hit {
                selection.formSymmetricDifference([hit])
            } else if let link {
                linkSelection.formSymmetricDifference([link])
            }
        } else {
            selection = hit.map { [$0] } ?? []
            linkSelection = link.map { [$0] } ?? []
            drag = hit.map { Drag(node: $0, start: point) }
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard var drag else { return }
        let point = canvasPoint(of: event)
        let offset = CGSize(width: point.x - drag.start.x, height: point.y - drag.start.y)
        if !drag.isMoving {
            guard hypot(offset.width, offset.height) >= onCanvas(Self.dragThreshold) else { return }
            drag.isMoving = true
            self.drag = drag
        }
        content.dragged = (drag.node, offset)
        content.guide = canvas.reorderSlot(for: drag.node, at: point).map { ($0.lineStart, $0.lineEnd) }
        autoscroll(with: event)
    }

    /// Dropped between the nodes a source stacks, the node takes that place in the
    /// source's order. Dropped anywhere else, it stays where it was dropped.
    override func mouseUp(with event: NSEvent) {
        guard let drag else { return }
        self.drag = nil
        guard drag.isMoving else { return }
        content.dragged = nil
        content.guide = nil
        let point = canvasPoint(of: event)
        if let slot = canvas.reorderSlot(for: drag.node, at: point) {
            edit("Reorder") { map in
                map.reorder(drag.node, under: slot.source, to: slot.index, rightCount: slot.rightCount)
            }
        } else {
            let box = canvas.boxes[drag.node]!
            let place = CGPoint(x: box.midX + point.x - drag.start.x, y: box.midY + point.y - drag.start.y)
            edit("Move") { map in
                map.pin(drag.node, at: place)
            }
        }
    }

    override func mouseMoved(with event: NSEvent) {
        guard let source = linkSource, let box = canvas.boxes[source] else { return }
        content.guide = (CGPoint(x: box.midX, y: box.midY), canvasPoint(of: event))
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if trackingAreas.isEmpty {
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect], owner: self))
        }
    }

    override func cancelOperation(_ sender: Any?) {
        if drag?.isMoving == true {
            drag = nil
            content.dragged = nil
            content.guide = nil
        }
        endLinking()
    }

    // MARK: Accessibility

    fileprivate func isSelected(_ id: NodeID) -> Bool {
        selection.contains(id)
    }

    fileprivate func screenFrame(of id: NodeID) -> NSRect {
        guard let window, let box = canvas.boxes[id] else { return .zero }
        return window.convertToScreen(convert(box.offsetBy(dx: -origin.x, dy: -origin.y), to: nil))
    }

    override func isAccessibilityElement() -> Bool { true }

    override func accessibilityRole() -> NSAccessibility.Role? { .layoutArea }

    override func accessibilityIdentifier() -> String { "canvas" }

    override func accessibilityChildren() -> [Any]? {
        elementOrder.compactMap { nodeElements[$0] } + (editor.map { [$0.textView] } ?? [])
    }

    override func accessibilitySelectedChildren() -> [Any]? {
        elementOrder.filter { selection.contains($0) }.compactMap { nodeElements[$0] }
    }
}

/// Asks the canvas view when asked, so the frame follows scrolling and zooming.
private final class NodeElement: NSAccessibilityElement {
    let id: NodeID
    private weak var canvasView: CanvasView?

    init(id: NodeID, canvasView: CanvasView) {
        self.id = id
        self.canvasView = canvasView
        super.init()
        setAccessibilityRole(.layoutItem)
        setAccessibilityParent(canvasView)
    }

    override func accessibilityFrame() -> NSRect {
        canvasView?.screenFrame(of: id) ?? .zero
    }

    override func isAccessibilitySelected() -> Bool {
        canvasView?.isSelected(id) ?? false
    }
}

/// Keeps a map smaller than the window in the window's middle instead of its top-left corner.
final class CenteringClipView: NSClipView {
    override func constrainBoundsRect(_ proposedBounds: NSRect) -> NSRect {
        var rect = super.constrainBoundsRect(proposedBounds)
        guard let documentView else { return rect }
        if rect.width > documentView.frame.width {
            rect.origin.x = (documentView.frame.width - rect.width) / 2
        }
        if rect.height > documentView.frame.height {
            rect.origin.y = (documentView.frame.height - rect.height) / 2
        }
        return rect
    }
}
