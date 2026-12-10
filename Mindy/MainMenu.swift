import AppKit
import MindyCore

@MainActor
enum MainMenu {
    static func make() -> NSMenu {
        let mainMenu = NSMenu()
        for submenu in [appMenu(), fileMenu(), editMenu(), formatMenu(), viewMenu(), mapMenu()] {
            let item = NSMenuItem()
            item.submenu = submenu
            mainMenu.addItem(item)
        }
        return mainMenu
    }

    private static func appMenu() -> NSMenu {
        let menu = NSMenu(title: "Mindy")
        menu.addItem(withTitle: "About Mindy", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        menu.addItem(.separator())
        // The class rather than its window controller: that reads the shortcuts, which are
        // made from this menu once it is finished.
        menu.addItem(withTitle: "Settings…", action: #selector(SettingsWindowController.showSettings(_:)), keyEquivalent: ",")
            .target = SettingsWindowController.self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Hide Mindy", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Mindy", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        return menu
    }

    private static func fileMenu() -> NSMenu {
        let menu = NSMenu(title: "File")
        menu.addItem(withTitle: "New", action: #selector(NSDocumentController.newDocument(_:)), keyEquivalent: "n")
        menu.addItem(withTitle: "Open…", action: #selector(NSDocumentController.openDocument(_:)), keyEquivalent: "o")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        menu.addItem(withTitle: "Save", action: #selector(NSDocument.save(_:)), keyEquivalent: "s")
        menu.addItem(withTitle: "Save As…", action: #selector(NSDocument.saveAs(_:)), keyEquivalent: "S")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Export…", action: #selector(MindMapDocument.export(_:)), keyEquivalent: "")
        return menu
    }

    private static func editMenu() -> NSMenu {
        let menu = NSMenu(title: "Edit")
        menu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        menu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        menu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        menu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        menu.addItem(withTitle: "Delete", action: #selector(NSText.delete(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Find…", action: #selector(MindMapDocument.showSearch(_:)), keyEquivalent: "f")
        return menu
    }

    /// For the title being edited. AppKit's own font menu also has kerning, ligatures,
    /// baselines, outlines and styles, which a title cannot keep, so only the items a
    /// run's format holds are taken from it, still wired to the font manager.
    private static func formatMenu() -> NSMenu {
        let menu = NSMenu(title: "Format")
        let fonts = NSFontManager.shared.fontMenu(true)!
        let kept: Set = ["orderFrontFontPanel:", "addFontTrait:", "underline:", "modifyFont:", "orderFrontColorPanel:"]
        for item in fonts.items where item.action.map({ kept.contains(NSStringFromSelector($0)) }) == true {
            fonts.removeItem(item)
            // Larger and Smaller come with ⌘+ and ⌘−, which zoom the map (docs/kararlar.md). Format
            // is before View in the menu bar, so it would take both keys, even while disabled.
            if item.action == #selector(NSFontManager.modifyFont(_:)) {
                item.keyEquivalent = ""
            }
            menu.addItem(item)
            if item.action == #selector(NSText.underline(_:)) {
                menu.addItem(withTitle: "Strikethrough", action: #selector(CanvasView.toggleStrikethrough(_:)), keyEquivalent: "")
            }
        }
        return menu
    }

    private static func viewMenu() -> NSMenu {
        let menu = NSMenu(title: "View")
        menu.addItem(withTitle: "Show Sidebar", action: #selector(NSSplitViewController.toggleSidebar(_:)), keyEquivalent: "s")
            .keyEquivalentModifierMask = [.command, .control]
        menu.addItem(withTitle: "Show Inspector", action: #selector(NSSplitViewController.toggleInspector(_:)), keyEquivalent: "i")
            .keyEquivalentModifierMask = [.command, .option]
        menu.addItem(withTitle: "Show Terminal", action: #selector(MindMapDocument.toggleTerminal(_:)), keyEquivalent: "")
        let positions = NSMenu(title: "Terminal Position")
        for (title, placement) in [("Right", TerminalPlacement.right), ("Bottom", .bottom), ("Separate Window", .window)] {
            positions.addItem(withTitle: title, action: #selector(MindMapDocument.placeTerminal(_:)), keyEquivalent: "")
                .representedObject = placement.rawValue
        }
        menu.addItem(withTitle: positions.title, action: nil, keyEquivalent: "").submenu = positions
        menu.addItem(.separator())
        menu.addItem(withTitle: "Zoom In", action: #selector(MindMapDocument.zoomIn(_:)), keyEquivalent: "+")
        menu.addItem(withTitle: "Zoom Out", action: #selector(MindMapDocument.zoomOut(_:)), keyEquivalent: "-")
        menu.addItem(withTitle: "Actual Size", action: #selector(MindMapDocument.zoomToActualSize(_:)), keyEquivalent: "0")
        menu.addItem(withTitle: "Zoom to Fit", action: #selector(MindMapDocument.zoomToFit(_:)), keyEquivalent: "")
        return menu
    }

    private static func mapMenu() -> NSMenu {
        let menu = NSMenu(title: "Map")
        menu.addItem(withTitle: "Central Node", action: #selector(CanvasView.toggleCenter(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "Fold", action: #selector(CanvasView.toggleFolded(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "Unpin", action: #selector(CanvasView.unpinSelection(_:)), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Marker", action: nil, keyEquivalent: "").submenu = markerMenu()
        menu.addItem(withTitle: "Insert Image…", action: #selector(CanvasView.insertImage(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "Remove Image", action: #selector(CanvasView.removeImage(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "Open Web Address", action: #selector(CanvasView.openWebAddress(_:)), keyEquivalent: "")
        menu.addItem(.separator())
        let layouts = NSMenu(title: "Layout")
        for (index, choice) in CanvasView.layoutChoices.enumerated() {
            layouts.addItem(withTitle: choice.title, action: #selector(CanvasView.chooseLayout(_:)), keyEquivalent: "").tag = index
        }
        menu.addItem(withTitle: "Layout", action: nil, keyEquivalent: "").submenu = layouts
        menu.addItem(withTitle: "Balanced Map", action: #selector(CanvasView.toggleBalanced(_:)), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Draw Link", action: #selector(CanvasView.startDrawingLink(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "Structural Link", action: #selector(CanvasView.toggleStructural(_:)), keyEquivalent: "")
        return menu
    }

    /// A submenu for each family. An item's tag is its marker's index in `Marker.all`, and
    /// its represented object the marker's id, which names its shortcut in `ShortcutSettings`.
    static func markerMenu(target: AnyObject? = nil) -> NSMenu {
        let menu = NSMenu(title: "Marker")
        for family in Marker.Family.allCases {
            let markers = NSMenu(title: family.rawValue.capitalized)
            for (index, marker) in Marker.all.enumerated() where marker.family == family {
                let item = markers.addItem(withTitle: title(of: marker), action: #selector(CanvasView.chooseMarker(_:)), keyEquivalent: "")
                item.target = target
                item.tag = index
                item.representedObject = marker.id
                item.image = NSImage(size: NSSize(width: 16, height: 16), flipped: true) { rect in
                    Glyphs.draw(marker, in: rect, context: NSGraphicsContext.current!.cgContext)
                    return true
                }
            }
            menu.addItem(withTitle: markers.title, action: nil, keyEquivalent: "").submenu = markers
        }
        return menu
    }

    private static let taskTitles = [
        "start": "Not Started", "oct": "1/8 Done", "quarter": "1/4 Done", "3oct": "3/8 Done", "half": "Half Done",
        "5oct": "5/8 Done", "3quar": "3/4 Done", "7oct": "7/8 Done", "done": "Done", "pause": "Paused",
    ]

    private static func title(of marker: Marker) -> String {
        switch marker.family {
        case .priority: "Priority \(marker.name)"
        case .task: taskTitles[marker.name]!
        case .flag, .star: "\(marker.name.replacingOccurrences(of: "-", with: " ").capitalized) \(marker.family.rawValue.capitalized)"
        }
    }
}
