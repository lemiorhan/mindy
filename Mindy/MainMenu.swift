import AppKit

@MainActor
enum MainMenu {
    static func make() -> NSMenu {
        let mainMenu = NSMenu()
        for submenu in [appMenu(), fileMenu(), editMenu(), viewMenu(), mapMenu()] {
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
        return menu
    }

    private static func viewMenu() -> NSMenu {
        let menu = NSMenu(title: "View")
        menu.addItem(withTitle: "Show Inspector", action: #selector(NSSplitViewController.toggleInspector(_:)), keyEquivalent: "i")
            .keyEquivalentModifierMask = [.command, .option]
        return menu
    }

    private static func mapMenu() -> NSMenu {
        let menu = NSMenu(title: "Map")
        menu.addItem(withTitle: "Central Node", action: #selector(CanvasView.toggleCenter(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "Fold", action: #selector(CanvasView.toggleFolded(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "Unpin", action: #selector(CanvasView.unpinSelection(_:)), keyEquivalent: "")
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
}
