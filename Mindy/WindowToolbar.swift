import AppKit

extension NSToolbarItem.Identifier {
    static let addNode = Self("addNode")
    static let addSiblingNode = Self("addSiblingNode")
    static let drawLink = Self("drawLink")
    static let marker = Self("marker")
    static let insertImage = Self("insertImage")
    static let zoom = Self("zoom")
    static let export = Self("export")
    static let terminal = Self("terminal")
}

/// The user can rearrange the toolbar, and the arrangement is saved under the toolbar's
/// identifier. UI tests name their own toolbar with `MindyToolbar`, and turn saving off with
/// `MindyToolbarDoesNotSave` unless saving is what they test, so neither the user's
/// arrangement nor an earlier test changes what they find. A test about saving runs the same
/// code as the user, under its own name.
///
/// The buttons that act on nodes are aimed at the canvas itself, so they still work while
/// the keyboard is in the inspector. The document's buttons find it along the responder
/// chain, as its menu items do.
@MainActor
final class WindowToolbar: NSObject, NSToolbarDelegate {
    let toolbar: NSToolbar
    private weak var canvasView: CanvasView?

    init(canvasView: CanvasView) {
        let defaults = UserDefaults.standard
        toolbar = NSToolbar(identifier: defaults.string(forKey: "MindyToolbar") ?? "Mindy")
        self.canvasView = canvasView
        super.init()
        toolbar.delegate = self
        toolbar.allowsUserCustomization = true
        toolbar.displayMode = .iconOnly
        toolbar.autosavesConfiguration = !defaults.bool(forKey: "MindyToolbarDoesNotSave")
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [
            .toggleSidebar, .sidebarTrackingSeparator, .addNode, .addSiblingNode, .drawLink, .marker, .insertImage,
            .flexibleSpace, .zoom, .export, .terminal, .inspectorTrackingSeparator, .toggleInspector,
        ]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar) + [.space]
    }

    func toolbar(
        _ toolbar: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool
    ) -> NSToolbarItem? {
        switch identifier {
        case .addNode:
            button(identifier, "Add Node", symbol: "rectangle.badge.plus", toolTip: "Add a node the selected node links to (Tab)",
                   action: #selector(CanvasView.addNode(_:)), target: canvasView)
        case .addSiblingNode:
            button(identifier, "Add Sibling", symbol: "rectangle.stack.badge.plus", toolTip: "Add a sibling of the selected node (Return)",
                   action: #selector(CanvasView.addSiblingNode(_:)), target: canvasView)
        case .drawLink:
            button(identifier, "Draw Link", symbol: "point.topleft.down.to.point.bottomright.curvepath",
                   toolTip: "Draw a link from the selected node", action: #selector(CanvasView.drawLinkFromToolbar(_:)), target: canvasView)
        case .insertImage:
            button(identifier, "Insert Image", symbol: "photo.badge.plus", toolTip: "Insert an image into the selected node",
                   action: #selector(CanvasView.insertImage(_:)), target: canvasView)
        case .export:
            button(identifier, "Export", symbol: "square.and.arrow.up", toolTip: "Export the map as PNG or PDF",
                   action: #selector(MindMapDocument.export(_:)), target: nil)
        case .terminal:
            button(identifier, "Terminal", symbol: "terminal", toolTip: "Show or hide the terminal",
                   action: #selector(MindMapDocument.toggleTerminal(_:)), target: nil)
        case .marker:
            markerItem()
        case .zoom:
            zoomItem()
        default:
            nil
        }
    }

    /// The terminal button shows that Claude is working, even with the panel hidden.
    func showClaudeWorking(_ isWorking: Bool) {
        guard let item = toolbar.items.first(where: { $0.itemIdentifier == .terminal }) else { return }
        item.image = NSImage(
            systemSymbolName: isWorking ? "terminal.fill" : "terminal", accessibilityDescription: isWorking ? "Claude is working" : "Terminal")
        item.toolTip = isWorking ? "Claude is working. Show or hide the terminal" : "Show or hide the terminal"
    }

    private func button(
        _ identifier: NSToolbarItem.Identifier, _ label: String, symbol: String, toolTip: String, action: Selector, target: AnyObject?
    ) -> NSToolbarItem {
        let item = NSToolbarItem(itemIdentifier: identifier)
        item.label = label
        item.toolTip = toolTip
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        item.action = action
        item.target = target
        return item
    }

    private func markerItem() -> NSToolbarItem {
        let item = NSMenuToolbarItem(itemIdentifier: .marker)
        item.label = "Marker"
        item.toolTip = "Add or remove a marker on the selected nodes"
        item.image = NSImage(systemSymbolName: "flag", accessibilityDescription: "Marker")
        item.menu = MainMenu.markerMenu(target: canvasView)
        return item
    }

    private func zoomItem() -> NSToolbarItem {
        let group = NSToolbarItemGroup(
            itemIdentifier: .zoom,
            images: [
                NSImage(systemSymbolName: "minus.magnifyingglass", accessibilityDescription: "Zoom Out")!,
                NSImage(systemSymbolName: "plus.magnifyingglass", accessibilityDescription: "Zoom In")!,
            ],
            selectionMode: .momentary,
            labels: ["Zoom Out", "Zoom In"],
            target: nil,
            action: nil
        )
        group.label = "Zoom"
        // With an action on each button, AppKit validates the two one by one, as it does the
        // View menu's commands. An action on the group would be validated once, for both.
        group.subitems[0].action = #selector(MindMapDocument.zoomOut(_:))
        group.subitems[1].action = #selector(MindMapDocument.zoomIn(_:))
        return group
    }
}
