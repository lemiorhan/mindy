import AppKit
import MindyCore
import SwiftTerm

enum TerminalPlacement: String {
    case right, bottom, window
}

/// A map window's terminal panel: one terminal, moved between the right of the canvas, below
/// it and a window of its own, and never made again, so its shell goes on running. The shell
/// starts the first time the panel is shown and ends with the map's window.
///
/// The placement is remembered for every map under the defaults key the
/// `MindyTerminalPlacementKey` argument names, which UI tests pass. UI tests also pass
/// `MindyTerminalScript`, a script the panel runs with `/bin/sh` in place of the user's shell.
@MainActor
final class TerminalPanel: NSObject {
    private(set) var placement: TerminalPlacement
    private(set) var isShown = false

    private weak var document: MindMapDocument?
    private weak var canvasView: CanvasView?
    private let split: NSSplitViewController
    /// The canvas, with the panel below it when it is at the bottom.
    private let middle: NSSplitView
    private let container = TerminalContainer()
    private var terminalView: TerminalPanelView?
    private let rightController = NSViewController()
    private var rightItem: NSSplitViewItem?
    private var windowController: TerminalWindowController?

    private static let rightWidth: CGFloat = 420
    private static let bottomHeight: CGFloat = 220
    private static let minimumSize = NSSize(width: 240, height: 120)

    private static var placementKey: String {
        UserDefaults.standard.string(forKey: "MindyTerminalPlacementKey") ?? "TerminalPlacement"
    }

    init(document: MindMapDocument, canvasView: CanvasView, split: NSSplitViewController, middle: NSSplitView) {
        self.document = document
        self.canvasView = canvasView
        self.split = split
        self.middle = middle
        placement = UserDefaults.standard.string(forKey: Self.placementKey).flatMap(TerminalPlacement.init) ?? .right
        super.init()
        rightController.view = NSView()
        middle.delegate = self
    }

    func toggle() {
        isShown ? hide() : show()
    }

    func show() {
        let terminalView = terminalView ?? makeTerminalView()
        if !terminalView.process.running {
            start(terminalView)
        }
        if !isShown {
            attach()
            isShown = true
        }
        terminalView.window?.makeKeyAndOrderFront(nil)
        terminalView.window?.makeFirstResponder(terminalView)
    }

    /// The keyboard goes back to the canvas if the terminal had it.
    func hide() {
        guard isShown else { return }
        if let terminalView, let window = canvasView?.window, window.firstResponder === terminalView {
            window.makeFirstResponder(canvasView)
        }
        detach()
        isShown = false
    }

    func place(_ placement: TerminalPlacement) {
        UserDefaults.standard.set(placement.rawValue, forKey: Self.placementKey)
        guard placement != self.placement else { return }
        guard isShown, let terminalView else {
            self.placement = placement
            return
        }
        let hadKeyboard = terminalView.window?.firstResponder === terminalView
        hide()
        self.placement = placement
        attach()
        isShown = true
        if hadKeyboard || placement == .window {
            terminalView.window?.makeKeyAndOrderFront(nil)
            terminalView.window?.makeFirstResponder(terminalView)
        }
    }

    /// Hangs up the shell, as Terminal does when its window closes. An interactive zsh
    /// ignores the SIGTERM that SwiftTerm's `terminate()` sends (2026-12-10).
    func end() {
        guard let pid = terminalView?.process.shellPid, pid > 0 else { return }
        kill(pid, SIGHUP)
    }

    private func makeTerminalView() -> TerminalPanelView {
        let terminalView = TerminalPanelView(frame: NSRect(x: 0, y: 0, width: Self.rightWidth, height: 400))
        terminalView.optionAsMetaKey = false
        terminalView.processDelegate = self
        pin(terminalView, in: container)
        container.terminalView = terminalView
        self.terminalView = terminalView
        return terminalView
    }

    private func start(_ terminalView: TerminalPanelView) {
        let folder = document?.fileURL?.deletingLastPathComponent() ?? FileManager.default.homeDirectoryForCurrentUser
        let environment = TerminalShell.environment(inheriting: ProcessInfo.processInfo.environment).map { "\($0.key)=\($0.value)" }
        if let script = UserDefaults.standard.string(forKey: "MindyTerminalScript") {
            terminalView.startProcess(executable: "/bin/sh", args: [script], environment: environment, currentDirectory: folder.path)
        } else {
            let shell = getpwuid(getuid()).map { String(cString: $0.pointee.pw_shell) } ?? "/bin/zsh"
            terminalView.startProcess(
                executable: shell, environment: environment, execName: TerminalShell.loginName(ofShellAt: shell),
                currentDirectory: folder.path
            )
        }
    }

    private func attach() {
        switch placement {
        case .right:
            pin(container, in: rightController.view, belowToolbar: true)
            let items = split.splitViewItems
            let middleIndex = items.firstIndex { $0.viewController.view === middle }!
            let middleEdge = middle.frame.maxX
            let item = NSSplitViewItem(viewController: rightController)
            item.holdingPriority = NSLayoutConstraint.Priority(260)
            item.minimumThickness = Self.minimumSize.width
            split.insertSplitViewItem(item, at: middleIndex + 1)
            rightItem = item
            split.splitView.layoutSubtreeIfNeeded()
            split.splitView.setPosition(middleEdge - Self.rightWidth, ofDividerAt: middleIndex)
        case .bottom:
            container.translatesAutoresizingMaskIntoConstraints = true
            middle.addArrangedSubview(container)
            middle.setHoldingPriority(NSLayoutConstraint.Priority(260), forSubviewAt: 1)
            middle.layoutSubtreeIfNeeded()
            middle.setPosition(middle.bounds.height - Self.bottomHeight, ofDividerAt: 0)
        case .window:
            let windowController = windowController ?? makeWindowController()
            pin(container, in: windowController.window!.contentView!)
            if let document, !document.windowControllers.contains(windowController) {
                document.addWindowController(windowController)
            }
            windowController.showWindow(nil)
        }
    }

    private func detach() {
        container.removeFromSuperview()
        if let rightItem {
            split.removeSplitViewItem(rightItem)
            self.rightItem = nil
        }
        windowController?.window?.orderOut(nil)
    }

    private func makeWindowController() -> TerminalWindowController {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 720, height: 440), styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered, defer: true
        )
        window.isReleasedWhenClosed = false
        window.contentMinSize = Self.minimumSize
        window.delegate = self
        window.center()
        let windowController = TerminalWindowController(window: window)
        self.windowController = windowController
        return windowController
    }

    private func pin(_ view: NSView, in host: NSView, belowToolbar: Bool = false) {
        view.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(view)
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: belowToolbar ? host.safeAreaLayoutGuide.topAnchor : host.topAnchor),
            view.bottomAnchor.constraint(equalTo: host.bottomAnchor),
            view.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: host.trailingAnchor),
        ])
    }
}

/// Closing the panel's own window hides the panel. AppKit takes the window's controller
/// out of the document then, so the next one is made afresh.
extension TerminalPanel: NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
        container.removeFromSuperview()
        isShown = false
        windowController = nil
    }
}

/// Dragging the divider below the canvas leaves the panel at least its smallest height.
extension TerminalPanel: NSSplitViewDelegate {
    func splitView(_ splitView: NSSplitView, constrainMaxCoordinate proposed: CGFloat, ofSubviewAt index: Int) -> CGFloat {
        min(proposed, splitView.bounds.height - splitView.dividerThickness - Self.minimumSize.height)
    }
}

extension TerminalPanel: LocalProcessTerminalViewDelegate {
    func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}

    func setTerminalTitle(source: LocalProcessTerminalView, title: String) {}

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}

    /// The next time the panel is shown, a new shell starts.
    func processTerminated(source: TerminalView, exitCode: Int32?) {
        source.feed(text: "\r\n[Process completed]\r\n")
    }
}

/// While the terminal has the keyboard, it takes every key without ⌘ before the menu does,
/// so a ⌃ shortcut given to a menu command reaches the shell, not the map. Keys with ⌘ go
/// to the menu first, and those the menu has no command for come back to the terminal.
///
/// AppKit offers a key to each view in the window, a view before the views inside it, and
/// then to the menu. SwiftTerm's own `performKeyEquivalent(with:)` cannot be overridden,
/// so the view around the terminal takes the key.
private final class TerminalContainer: NSView {
    weak var terminalView: TerminalPanelView?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard let terminalView, let window, window.isKeyWindow, window.firstResponder === terminalView,
              !event.modifierFlags.contains(.command) else {
            return super.performKeyEquivalent(with: event)
        }
        terminalView.keyDown(with: event)
        return true
    }
}

/// Accessibility reads the terminal's text as its value. SwiftTerm gives the terminal no
/// accessibility of its own.
final class TerminalPanelView: LocalProcessTerminalView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        configureNativeColors()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        configureNativeColors()
    }

    override func isAccessibilityElement() -> Bool { true }

    override func accessibilityRole() -> NSAccessibility.Role? { .textArea }

    override func accessibilityIdentifier() -> String { "terminal" }

    override func accessibilityValue() -> Any? {
        String(decoding: getBufferAsData(), as: UTF8.self)
    }
}

final class TerminalWindowController: NSWindowController {
    override func windowTitle(forDocumentDisplayName displayName: String) -> String {
        "\(displayName) — Terminal"
    }
}
