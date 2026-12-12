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
/// The shell starts Claude Code first (`ClaudeLaunch`). Whenever the shell has the terminal
/// to itself, a bar above it offers to start Claude again.
///
/// The placement is remembered for every map under the defaults key the
/// `MindyTerminalPlacementKey` argument names, which UI tests pass. UI tests also pass
/// `MindyTerminalScript`, a script the panel runs with `/bin/sh` in place of the user's
/// shell, and then Claude is not started; or `MindyTerminalShell`, a shell in place of the
/// user's, so the user's startup files stay out of the test.
@MainActor
final class TerminalPanel: NSObject {
    private(set) var placement: TerminalPlacement
    private(set) var isShown = false

    private weak var document: MindMapDocument?
    private weak var canvasView: CanvasView?
    /// The canvas, with the panel to its right or below it.
    private let middle: NSSplitView
    private let container = TerminalContainer()
    /// To the right of the canvas the panel reaches under the toolbar, as the canvas does;
    /// this view keeps the terminal below the toolbar.
    private let rightView = NSView()
    private var terminalView: TerminalPanelView?
    private let bar = ClaudeBar()
    private var launch: ClaudeLaunch?
    private var launchFolder: URL?
    private var isStarting = false
    /// The map's window closed while the shell waited for the server's port.
    private var hasEnded = false
    private var claudeHasStarted = false
    /// Sessions Claude could not resume, as when the command now keeps its conversations in
    /// another folder. The next start begins a new one. A shell slow to read its startup
    /// files can show the bar before Claude starts; SessionStart takes the session out again.
    private var unresumable: Set<String> = []
    private var idleChecks = 0
    private var shellCheck: Timer?
    private var terminalBelowBar: NSLayoutConstraint?
    private var terminalAtTop: NSLayoutConstraint?
    private var windowController: TerminalWindowController?

    private static let rightWidth: CGFloat = 420
    private static let bottomHeight: CGFloat = 220
    private static let minimumSize = NSSize(width: 240, height: 120)

    private static var placementKey: String {
        UserDefaults.standard.string(forKey: "MindyTerminalPlacementKey") ?? "TerminalPlacement"
    }

    /// Claude Code first asks whether to trust the folder it starts in. An unsaved map's
    /// shell starts here rather than in the home folder: Mindy puts nothing else here.
    /// UI tests give their own with `MindyUntitledMapsFolder`.
    private static let untitledMapsFolder = UserDefaults.standard.string(forKey: "MindyUntitledMapsFolder")
        .map { URL(filePath: $0) }
        ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appending(path: "Mindy/Untitled Maps")

    init(document: MindMapDocument, canvasView: CanvasView, middle: NSSplitView) {
        self.document = document
        self.canvasView = canvasView
        self.middle = middle
        placement = UserDefaults.standard.string(forKey: Self.placementKey).flatMap(TerminalPlacement.init) ?? .right
        super.init()
        middle.delegate = self
        bar.start.target = self
        bar.start.action = #selector(startClaude(_:))
    }

    func toggle() {
        isShown ? hide() : show()
    }

    func show() {
        let terminalView = terminalView ?? makeTerminalView()
        if !terminalView.process.running, !isStarting {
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
    /// ignores the SIGTERM that SwiftTerm's `terminate()` sends. The job in front of the
    /// shell, Claude, is hung up by macOS when the shell ends (`docs/plan.md`, "Üçüncü
    /// turun review'ü").
    func end() {
        hasEnded = true
        shellCheck?.invalidate()
        if let launchFolder {
            try? FileManager.default.removeItem(at: launchFolder)
        }
        guard let process = terminalView?.process, process.running else { return }
        kill(process.shellPid, SIGHUP)
    }

    /// Claude Code's SessionStart hook came: what the bar says from now on, if Claude quits.
    func claudeStarted() {
        claudeHasStarted = true
        if case .resume(let id) = launch?.session {
            unresumable.remove(id)
        }
    }

    private func makeTerminalView() -> TerminalPanelView {
        let terminalView = TerminalPanelView(frame: NSRect(x: 0, y: 0, width: Self.rightWidth, height: 400))
        terminalView.optionAsMetaKey = false
        terminalView.processDelegate = self
        for view in [bar, terminalView] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(view)
        }
        let atTop = terminalView.topAnchor.constraint(equalTo: container.topAnchor)
        terminalAtTop = atTop
        terminalBelowBar = terminalView.topAnchor.constraint(equalTo: bar.bottomAnchor)
        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: container.topAnchor),
            bar.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            atTop,
            terminalView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            terminalView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            terminalView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
        ])
        showBar(false)
        container.terminalView = terminalView
        self.terminalView = terminalView
        return terminalView
    }

    private func start(_ terminalView: TerminalPanelView) {
        let folder: URL
        if let file = document?.fileURL {
            folder = file.deletingLastPathComponent()
        } else {
            folder = Self.untitledMapsFolder
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        var environment = TerminalShell.environment(inheriting: ProcessInfo.processInfo.environment)
        if let script = UserDefaults.standard.string(forKey: "MindyTerminalScript") {
            terminalView.startProcess(
                executable: "/bin/sh", args: [script], environment: Self.lines(environment), currentDirectory: folder.path)
            return
        }
        guard let document else { return }
        let shell = UserDefaults.standard.string(forKey: "MindyTerminalShell")
            ?? getpwuid(getuid()).map { String(cString: $0.pointee.pw_shell) } ?? "/bin/zsh"
        let execName = TerminalShell.loginName(ofShellAt: shell)
        isStarting = true
        Task {
            defer { isStarting = false }
            let port = try? await Claude.port()
            guard !hasEnded else { return }
            guard let port, let files = try? write(
                ClaudeLaunch(command: Claude.command, port: port, key: document.claudeKey, session: session())
            ) else {
                terminalView.startProcess(
                    executable: shell, environment: Self.lines(environment), execName: execName, currentDirectory: folder.path)
                return
            }
            environment.merge(files) { _, path in path }
            claudeHasStarted = false
            terminalView.startProcess(
                executable: shell, args: launch!.shellArguments(shell: shell), environment: Self.lines(environment),
                execName: execName, currentDirectory: folder.path
            )
            watchShell()
        }
    }

    private static func lines(_ environment: [String: String]) -> [String] {
        environment.map { "\($0.key)=\($0.value)" }
    }

    /// The conversation Claude Code last reported for this map, while Claude can resume it.
    private func session() -> ClaudeLaunch.Session {
        let known = (document?.claudeSession ?? document?.fileURL.flatMap(Claude.session(of:)))
            .flatMap { unresumable.contains($0.id) ? nil : $0 }
        return ClaudeLaunch.session(continuing: known) { FileManager.default.fileExists(atPath: $0) }
    }

    /// The files go in a folder of the panel's own, under the user's temporary folder,
    /// which only the user can read: they carry the map's key. Gives each file's path under
    /// its environment variable.
    private func write(_ launch: ClaudeLaunch) throws -> [String: String] {
        if let launchFolder {
            try? FileManager.default.removeItem(at: launchFolder)
        }
        let folder = FileManager.default.temporaryDirectory.appending(path: "Mindy-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let paths = try Self.write(launch, in: folder)
        self.launch = launch
        launchFolder = folder
        return paths
    }

    private static func write(_ launch: ClaudeLaunch, in folder: URL) throws -> [String: String] {
        var paths: [String: String] = [:]
        for file in launch.files(prompt: Claude.prompt) {
            let url = folder.appending(path: file.name)
            try file.contents.write(to: url)
            paths[file.variable] = url.path
        }
        return paths
    }

    /// Types the command line into the shell, as the user would, with the command Settings
    /// gives now. The button is there only while the shell has the terminal to itself.
    @objc private func startClaude(_ sender: Any?) {
        guard var launch, let terminalView, let launchFolder, isShellIdle else { return }
        launch.command = Claude.command
        launch.session = session()
        _ = try? Self.write(launch, in: launchFolder)
        self.launch = launch
        claudeHasStarted = false
        terminalView.send(data: ArraySlice(Array((Self.clearLine + launch.commandLine + "\r").utf8)))
        terminalView.window?.makeFirstResponder(terminalView)
    }

    /// ⌃E ⌃U: what is half typed at the prompt would otherwise run in front of the command.
    private static let clearLine = "\u{05}\u{15}"

    /// The shell has the terminal to itself when it is the terminal's foreground process
    /// group: a job it runs, Claude among them, has a group of its own (2026-12-10).
    private var isShellIdle: Bool {
        guard let process = terminalView?.process, process.running else { return false }
        return tcgetpgrp(process.childfd) == process.shellPid
    }

    /// A login shell reading its startup files has the terminal to itself too, so the bar
    /// waits for a second look.
    private func watchShell() {
        shellCheck?.invalidate()
        idleChecks = 0
        shellCheck = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkShell() }
        }
    }

    private func checkShell() {
        idleChecks = isShellIdle ? idleChecks + 1 : 0
        let showsBar = idleChecks >= 2
        if showsBar, bar.isHidden {
            document?.claudeQuit()
            if !claudeHasStarted, case .resume(let id) = launch?.session {
                unresumable.insert(id)
            }
            bar.show(hasStarted: claudeHasStarted)
        }
        showBar(showsBar)
    }

    /// The constraint that goes is turned off first, so the two never hold at once.
    private func showBar(_ shown: Bool) {
        bar.isHidden = !shown
        let (on, off) = shown ? (terminalBelowBar, terminalAtTop) : (terminalAtTop, terminalBelowBar)
        off?.isActive = false
        on?.isActive = true
    }

    private func attach() {
        switch placement {
        case .right:
            pin(container, in: rightView, belowToolbar: true)
            besideCanvas(rightView, toTheRight: true, size: Self.rightWidth)
        case .bottom:
            besideCanvas(container, toTheRight: false, size: Self.bottomHeight)
        case .window:
            let windowController = windowController ?? makeWindowController()
            pin(container, in: windowController.window!.contentView!)
            if let document, !document.windowControllers.contains(windowController) {
                document.addWindowController(windowController)
            }
            windowController.showWindow(nil)
        }
    }

    /// The view has its size before it joins the split view: at zero size, the constraints
    /// inside it cannot hold, and AppKit drops some of them.
    private func besideCanvas(_ view: NSView, toTheRight: Bool, size: CGFloat) {
        view.translatesAutoresizingMaskIntoConstraints = true
        view.frame.size = toTheRight
            ? NSSize(width: size, height: middle.bounds.height) : NSSize(width: middle.bounds.width, height: size)
        middle.isVertical = toTheRight
        middle.addArrangedSubview(view)
        middle.layoutSubtreeIfNeeded()
        let length = toTheRight ? middle.bounds.width : middle.bounds.height
        middle.setPosition(length - middle.dividerThickness - size, ofDividerAt: 0)
    }

    private func detach() {
        container.removeFromSuperview()
        rightView.removeFromSuperview()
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
    func windowDidBecomeKey(_ notification: Notification) {
        document?.endEditing()
    }

    func windowWillClose(_ notification: Notification) {
        container.removeFromSuperview()
        isShown = false
        windowController = nil
    }
}

/// Dragging the divider leaves the panel at least its smallest size, and resizing the
/// window resizes only the canvas.
extension TerminalPanel: NSSplitViewDelegate {
    func splitView(_ splitView: NSSplitView, constrainMaxCoordinate proposed: CGFloat, ofSubviewAt index: Int) -> CGFloat {
        let (length, smallest) = splitView.isVertical
            ? (splitView.bounds.width, Self.minimumSize.width) : (splitView.bounds.height, Self.minimumSize.height)
        return min(proposed, length - splitView.dividerThickness - smallest)
    }

    func splitView(_ splitView: NSSplitView, shouldAdjustSizeOfSubview view: NSView) -> Bool {
        view === splitView.arrangedSubviews.first
    }
}

extension TerminalPanel: LocalProcessTerminalViewDelegate {
    func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}

    func setTerminalTitle(source: LocalProcessTerminalView, title: String) {}

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}

    /// The next time the panel is shown, a new shell starts.
    func processTerminated(source: TerminalView, exitCode: Int32?) {
        shellCheck?.invalidate()
        showBar(false)
        document?.claudeQuit()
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

/// Above the terminal while Claude is not running in it. The message and Start Claude are
/// one row, the way to install Claude or change its command a second: in one row the
/// panel's first width left the message no room.
private final class ClaudeBar: NSView {
    let start = NSButton(title: "Start Claude", target: nil, action: nil)
    private let message = NSTextField(labelWithString: "")
    private let setup = NSButton(title: "Install Claude Code\u{2026}", target: nil, action: nil)
    private let settings = NSButton(title: "Settings\u{2026}", target: nil, action: nil)
    private lazy var help = NSStackView(views: [setup, settings])

    init() {
        super.init(frame: .zero)
        setAccessibilityIdentifier("claudeBar")
        start.setAccessibilityIdentifier("startClaude")
        start.bezelStyle = .push
        message.setAccessibilityIdentifier("claudeBarMessage")
        message.lineBreakMode = .byTruncatingTail
        message.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        setup.setAccessibilityIdentifier("installClaude")
        settings.setAccessibilityIdentifier("claudeSettings")
        setup.target = self
        setup.action = #selector(openSetup(_:))
        settings.target = self
        settings.action = #selector(openSettings(_:))
        let row = NSStackView()
        row.setViews([message], in: .leading)
        row.setViews([start], in: .trailing)
        let stack = NSStackView(views: [row, help])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        stack.edgeInsets = NSEdgeInsets(top: 6, left: 10, bottom: 6, right: 10)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            row.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -stack.edgeInsets.left - stack.edgeInsets.right),
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("ClaudeBar is not loaded from a nib")
    }

    /// Claude Code that never started is most likely not installed, or not the command
    /// Settings gives.
    func show(hasStarted: Bool) {
        message.stringValue = hasStarted ? "Claude Code has quit." : "Claude Code did not start."
        help.isHidden = hasStarted
    }

    @objc private func openSetup(_ sender: Any?) {
        NSWorkspace.shared.open(Claude.setupPage)
    }

    @objc private func openSettings(_ sender: Any?) {
        SettingsWindowController.showSettings(sender)
    }
}

final class TerminalWindowController: NSWindowController {
    override func windowTitle(forDocumentDisplayName displayName: String) -> String {
        "\(displayName) — Terminal"
    }
}
