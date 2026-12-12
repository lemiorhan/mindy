import XCTest

/// Claude Code in the terminal panel, with a script in its place. The script reads the
/// files Mindy gives it as Claude Code reads them, runs the hook commands with the input
/// Claude Code gives them, and calls `change_map` and `read_guide` on the server. The
/// panel runs it in `/bin/sh`: the user's own shell reads the user's startup files, and on 2026-12-10 those
/// touched a Dropbox folder, and macOS stopped the shell to ask whether Mindy may.
final class ClaudeTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "claude-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { [folder] in try? FileManager.default.removeItem(at: folder!) }
    }

    private var arguments: URL { folder.appending(path: "arguments") }
    private var hungUp: URL { folder.appending(path: "hung-up") }
    private var transcript: URL { folder.appending(path: "transcript.jsonl") }
    private var sessions: URL { folder.appending(path: "sessions.json") }
    private var mapRules: URL { folder.appending(path: "MapRules.md") }
    /// What the script was given with `--append-system-prompt-file`, and what `read_guide`
    /// answered.
    private var prompt: URL { folder.appending(path: "prompt.md") }
    private var guide: URL { folder.appending(path: "guide.json") }
    private var copiedConfig: URL { folder.appending(path: "mcp.json") }
    private var copiedSettings: URL { folder.appending(path: "settings.json") }
    /// What a session id would create if the shell ran it as a command.
    private var injected: URL { folder.appending(path: "injected") }

    /// Two free nodes, Plan (1) and Goal (2).
    private func map() throws -> URL {
        let map: [String: Any] = ["version": 1, "links": [], "nodes": [
            ["id": 1, "title": "Plan", "position": ["x": 0, "y": 0]],
            ["id": 2, "title": "Goal", "position": ["x": 300, "y": 0]],
        ]]
        try JSONSerialization.data(withJSONObject: map).write(to: folder.appending(path: "map.json"))
        let zip = Process()
        zip.executableURL = URL(filePath: "/usr/bin/zip")
        zip.arguments = ["-q", "-X", "plan.mindy", "map.json"]
        zip.currentDirectoryURL = folder
        try zip.run()
        zip.waitUntilExit()
        return folder.appending(path: "plan.mindy")
    }

    /// The command Settings would give: the script, which writes the arguments of each
    /// launch after a line "--", keeps a copy of the MCP config and the settings, starts a
    /// session, does `request` and waits as Claude does.
    /// `change <title>` adds a node under Plan; `guide <type>` reads the guide; `await <name>`
    /// waits until the test writes a file of that name in its folder.
    private func claude(doing request: String) throws -> String {
        let url = folder.appending(path: "claude.sh")
        try """
        printf '%s\\n' -- "$@" >> "\(arguments.path)"
        while [ $# -gt 0 ]; do
          case $1 in
            --mcp-config) config=$2; cp "$2" "\(copiedConfig.path)" ;;
            --settings) settings=$2; cp "$2" "\(copiedSettings.path)" ;;
            --append-system-prompt-file) cp "$2" "\(prompt.path)" ;;
            --session-id|--resume) session=$2 ;;
          esac
          shift
        done
        hook() {
          printf '{"session_id":"%s","transcript_path":"%s","cwd":"%s","hook_event_name":"%s"%s}' \\
            "$session" "\(transcript.path)" "$PWD" "$1" "$2" \\
            | sh -c "$(plutil -extract "hooks.$1.0.hooks.0.command" raw -o - "$settings")"
        }
        url=$(plutil -extract mcpServers.mindy.url raw -o - "$config")
        auth=$(plutil -extract mcpServers.mindy.headers.Authorization raw -o - "$config")
        change() {
          curl -s -o /dev/null -H "Authorization: $auth" -H 'Content-Type: application/json' \\
            -H 'Accept: application/json, text/event-stream' --data-binary \\
            '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"change_map","arguments":{"changes":[{"change":"addNode","under":1,"title":"'"$1"'"}]}}}' \\
            "$url"
        }
        guide() {
          curl -s -o "\(guide.path)" -H "Authorization: $auth" -H 'Content-Type: application/json' \\
            -H 'Accept: application/json, text/event-stream' --data-binary \\
            '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"read_guide","arguments":{"mapType":"'"$1"'"}}}' \\
            "$url"
        }
        await() {
          while [ ! -f "\(folder.path)/$1" ]; do sleep 0.2; done
        }
        trap 'echo hung up > "\(hungUp.path)"; exit' HUP
        hook SessionStart ',"source":"startup"'
        \(request)
        sleep 3600 & wait
        """.write(to: url, atomically: true, encoding: .utf8)
        return "/bin/sh \(url.path)"
    }

    /// Each launch's arguments.
    private func launches() throws -> [[String]] {
        guard FileManager.default.fileExists(atPath: arguments.path) else { return [] }
        var launches: [[String]] = []
        for line in try String(contentsOf: arguments, encoding: .utf8).split(separator: "\n", omittingEmptySubsequences: false) {
            if line == "--" {
                launches.append([])
            } else if !line.isEmpty {
                launches[launches.count - 1].append(String(line))
            }
        }
        return launches
    }

    /// A test that moves the panel names a placement key of its own.
    @MainActor
    private func launch(
        _ app: XCUIApplication, opening file: URL, claude command: String, placement: String = "MindyUITestsTerminalPlacement"
    ) -> XCUIElement {
        let library = folder.appending(path: "no-library.json")
        app.launch(library: library, opening: [file], terminalPlacement: placement, terminalShell: "/bin/sh", claudeCommand: command, sessions: sessions, mapRules: mapRules)
        let canvas = app.descendants(matching: .any).matching(identifier: "canvas").firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 10))
        return canvas
    }

    @MainActor
    private func nodeCount(in canvas: XCUIElement) -> Int {
        canvas.descendants(matching: .layoutItem).count
    }

    @MainActor
    private func node(_ title: String, in canvas: XCUIElement) -> XCUIElement {
        canvas.descendants(matching: .layoutItem).matching(NSPredicate(format: "label == %@", title)).firstMatch
    }

    private func signal(_ name: String) throws {
        try Data().write(to: folder.appending(path: name))
    }

    @MainActor
    private func waitUntil(_ element: XCUIElement, is format: String, _ arguments: Any..., timeout: TimeInterval = 10) {
        wait(for: [expectation(for: NSPredicate(format: format, argumentArray: arguments), evaluatedWith: element)], timeout: timeout)
    }

    @MainActor
    private func openTerminal(_ app: XCUIApplication, until text: String) {
        app.menuBars.menuBarItems["View"].click()
        app.menuBars.menuItems["Show Terminal"].click()
        let terminal = app.textViews["terminal"]
        XCTAssertTrue(terminal.waitForExistence(timeout: 10))
        waitUntil(terminal, is: "value CONTAINS %@", text, timeout: 30)
    }

    /// Two changes in one request are one step, "Undo Claude", and redo puts both back.
    /// Claude was given a new session, the guide's core with the user's rules after it, and
    /// the guide's sections through `read_guide`. The map's file is written with the
    /// session, and once its transcript is there the next launch resumes it.
    @MainActor
    func testWhatClaudeChangesInOneRequestIsOneUndoStepAndTheMapContinuesTheConversation() throws {
        let map = try map()
        try "Use British spelling.\n".write(to: mapRules, atomically: true, encoding: .utf8)
        let command = try claude(doing: """
            hook UserPromptSubmit ',"prompt":"Add the costs"'
            guide plan
            change Rent
            change Food
            hook Stop ',"stop_hook_active":false'
            echo REQUEST DONE
            """)
        let app = XCUIApplication()
        let canvas = launch(app, opening: map, claude: command)
        openTerminal(app, until: "REQUEST DONE")
        XCTAssertEqual(nodeCount(in: canvas), 4)
        app.menuBars.menuBarItems["Edit"].click()
        let undo = app.menuBars.menuItems["Undo Claude"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        undo.click()
        XCTAssertEqual(nodeCount(in: canvas), 2)
        app.typeKey("z", modifierFlags: [.command, .shift])
        XCTAssertEqual(nodeCount(in: canvas), 4)

        let first = try XCTUnwrap(try launches().first)
        let config = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(contentsOf: copiedConfig)) as? [String: Any])
        let server = try XCTUnwrap((config["mcpServers"] as? [String: Any])?["mindy"] as? [String: Any])
        let authorization = try XCTUnwrap((server["headers"] as? [String: String])?["Authorization"])
        XCTAssertTrue(authorization.hasPrefix("Bearer "), authorization)
        let key = String(authorization.dropFirst("Bearer ".count))
        XCTAssertGreaterThan(key.count, 8)
        XCTAssertFalse(try String(contentsOf: copiedSettings, encoding: .utf8).contains(key), "the key is in a hook's command")
        XCTAssertFalse(first.contains { $0.contains(key) }, "the key is in Claude's arguments")
        XCTAssertEqual(first.count, 8)
        XCTAssertEqual(first.prefix(1), ["--mcp-config"])
        XCTAssertEqual(first[2...6], ["--settings", first[3], "--append-system-prompt-file", first[5], "--session-id"])
        let id = first[7]
        XCTAssertNotNil(UUID(uuidString: id))

        let rules = try String(contentsOf: prompt, encoding: .utf8)
        XCTAssertTrue(rules.hasPrefix("# Mindy map guide\n"), rules)
        XCTAssertTrue(rules.contains("\n9. Send changes in as few tool calls as you can.\n"), rules)
        XCTAssertTrue(rules.hasSuffix("\n\n## The user's rules (MapRules.md)\n\nUse British spelling."), rules)
        XCTAssertFalse(rules.contains("## Process"), rules)
        let answer = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(contentsOf: guide)) as? [String: Any])
        let result = try XCTUnwrap(answer["result"] as? [String: Any])
        let content = try XCTUnwrap(result["content"] as? [[String: Any]])
        let section = try XCTUnwrap(content.first?["text"] as? String)
        XCTAssertEqual(result["isError"] as? Bool, false)
        XCTAssertTrue(section.contains("### Plan\n\n- Focus question: \"How do we deliver X?\""), section)
        XCTAssertFalse(section.contains("### Decision"), section)
        let file = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(contentsOf: sessions)) as? [String: Any])
        let written = try XCTUnwrap(file["sessions"] as? [String: [String: String]])
        XCTAssertEqual(written.count, 1)
        XCTAssertTrue(written.keys.first!.hasSuffix("/plan.mindy"), "\(written)")
        XCTAssertEqual(written.values.first, ["id": id, "transcript": transcript.path])

        app.terminate()
        try Data().write(to: transcript)
        _ = launch(app, opening: map, claude: command)
        openTerminal(app, until: "REQUEST DONE")
        let second = try XCTUnwrap(try launches().dropFirst().first)
        XCTAssertEqual(second.suffix(2), ["--resume", id])
    }

    /// A session id that is not a UUID is not kept, from a hook or from the sessions file,
    /// and never reaches the shell's command line: there it would run as a command.
    @MainActor
    func testASessionIdThatIsNotAUUIDNeverReachesTheCommandLine() throws {
        let hostile = "x; touch \(injected.path)"
        let command = try claude(doing: """
            session='\(hostile)'
            hook SessionStart ',"source":"resume"'
            exit 0
            """)
        let map = try map()
        try Data().write(to: transcript)
        let app = XCUIApplication()
        _ = launch(app, opening: map, claude: command)
        openTerminal(app, until: "$")
        let start = app.buttons["startClaude"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        start.click()
        waitForLaunches(2)
        let first = try XCTUnwrap(try launches().first)
        XCTAssertEqual(first.suffix(2).first, "--session-id")
        XCTAssertEqual(try launches()[1].suffix(2), ["--resume", first.last!])

        app.terminate()
        var file = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(contentsOf: sessions)) as? [String: Any])
        var written = try XCTUnwrap(file["sessions"] as? [String: [String: String]])
        XCTAssertEqual(written.count, 1)
        written[written.keys.first!]?["id"] = hostile
        file["sessions"] = written
        try JSONSerialization.data(withJSONObject: file).write(to: sessions)
        _ = launch(app, opening: map, claude: command)
        openTerminal(app, until: "$")
        waitForLaunches(3)
        let third = try launches()[2]
        XCTAssertEqual(third.suffix(2).first, "--session-id")
        XCTAssertNotNil(UUID(uuidString: third.last!))
        XCTAssertNotEqual(third.last, first.last)
        XCTAssertFalse(FileManager.default.fileExists(atPath: injected.path))
    }

    private func waitForLaunches(_ count: Int) {
        let deadline = Date().addingTimeInterval(10)
        while (try? launches().count) ?? 0 < count, Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        XCTAssertEqual(try? launches().count, count)
    }

    /// Each request is a step of its own. In a request, a change of the user's and a save
    /// each end Claude's step, so what Claude changes after them is a step of its own too.
    @MainActor
    func testARequestAChangeOfTheUsersAndASaveEachEndClaudesUndoStep() throws {
        let command = try claude(doing: """
            hook UserPromptSubmit ',"prompt":"Add rent"'
            change Rent
            hook Stop ''
            hook UserPromptSubmit ',"prompt":"Add more"'
            change Food
            echo WAITING ONE
            await one
            change Fuel
            echo WAITING TWO
            await two
            change Gas
            hook Stop ''
            echo REQUEST DONE
            """)
        let app = XCUIApplication()
        let canvas = launch(app, opening: try map(), claude: command)
        openTerminal(app, until: "WAITING ONE")
        XCTAssertEqual(nodeCount(in: canvas), 4)
        node("Goal", in: canvas).click()
        app.typeKey(.tab, modifierFlags: [])
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertEqual(nodeCount(in: canvas), 5)
        try signal("one")
        let terminal = app.textViews["terminal"]
        waitUntil(terminal, is: "value CONTAINS %@", "WAITING TWO")
        XCTAssertEqual(nodeCount(in: canvas), 6)
        app.typeKey("s", modifierFlags: .command)
        try signal("two")
        waitUntil(terminal, is: "value CONTAINS %@", "REQUEST DONE")
        XCTAssertEqual(nodeCount(in: canvas), 7)
        node("Goal", in: canvas).click()
        for expected in [6, 5, 4, 3, 2] {
            app.typeKey("z", modifierFlags: .command)
            XCTAssertEqual(nodeCount(in: canvas), expected)
        }
    }

    /// After Stop the map closes without asking.
    @MainActor
    func testAMapWhoseRequestEndedClosesWithoutAsking() throws {
        let command = try claude(doing: """
            hook UserPromptSubmit ',"prompt":"Look"'
            hook Stop ''
            echo REQUEST DONE
            """)
        let app = XCUIApplication()
        let canvas = launch(app, opening: try map(), claude: command)
        openTerminal(app, until: "REQUEST DONE")
        app.windows.containing(.layoutArea, identifier: "canvas").firstMatch.buttons[XCUIIdentifierCloseWindow].click()
        waitUntil(canvas, is: "exists == false")
    }

    /// Claude quits in the middle of a request. The bar says so and offers only to start it
    /// again, the request is over, and Start Claude starts a new session: the first one
    /// left no transcript. What is half typed at the prompt does not run in front of it.
    /// The second Claude quits without a request: one that starts a request and quits
    /// within the timer's second is not seen to quit.
    @MainActor
    func testWhenClaudeQuitsTheBarStartsItAgainAndTheMapClosesWithoutAsking() throws {
        let firstRun = folder.appending(path: "first-run")
        let command = try claude(doing: """
            if [ ! -f "\(firstRun.path)" ]; then
              touch "\(firstRun.path)"
              hook UserPromptSubmit ',"prompt":"Look"'
            fi
            exit 0
            """)
        let app = XCUIApplication()
        let canvas = launch(app, opening: try map(), claude: command)
        openTerminal(app, until: "$")
        let start = app.buttons["startClaude"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["claudeBarMessage"].value as? String, "Claude Code has quit.")
        XCTAssertFalse(app.buttons["installClaude"].exists)
        XCTAssertFalse(app.buttons["claudeSettings"].exists)
        app.textViews["terminal"].click()
        app.typeText("echo half")
        start.click()
        waitForLaunches(2)
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        let launches = try launches()
        XCTAssertEqual(launches.count, 2)
        XCTAssertEqual(launches.map { $0.dropLast().last }, ["--session-id", "--session-id"])
        XCTAssertNotEqual(launches.first?.last, launches.last?.last)

        app.windows.containing(.layoutArea, identifier: "canvas").firstMatch.buttons[XCUIIdentifierCloseWindow].click()
        waitUntil(canvas, is: "exists == false")
    }

    /// Claude Code that never starts: at the panel's first width, 420 points to the right
    /// of the canvas, the bar's message and its three buttons are each as wide as their
    /// text and inside the panel, Start Claude at its right edge. The widths are measured
    /// here, with the system font the app uses. Below the bar the terminal reaches the
    /// bottom of the window.
    @MainActor
    func testTheBarOfAClaudeThatDidNotStartShowsItsMessageAndButtonsWhole() throws {
        let app = XCUIApplication()
        _ = launch(app, opening: try map(), claude: "false")
        openTerminal(app, until: "$")
        let message = app.staticTexts["claudeBarMessage"]
        XCTAssertTrue(message.waitForExistence(timeout: 10))
        XCTAssertEqual(message.value as? String, "Claude Code did not start.")
        let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
        let textWidth = NSAttributedString(string: "Claude Code did not start.", attributes: [.font: font]).size().width
        XCTAssertGreaterThanOrEqual(message.frame.width, textWidth.rounded(.down))

        let panel = app.textViews["terminal"].frame
        XCTAssertEqual(panel.width, 420, accuracy: 0.5, "the panel is not at its first width")
        let buttons = [("installClaude", "Install Claude Code\u{2026}"), ("claudeSettings", "Settings\u{2026}"),
                       ("startClaude", "Start Claude")]
        for (identifier, title) in buttons {
            let frame = app.buttons[identifier].frame
            let button = NSButton(title: title, target: nil, action: nil)
            button.bezelStyle = .push
            XCTAssertGreaterThanOrEqual(frame.width, button.fittingSize.width - 1, title)
            XCTAssertGreaterThanOrEqual(frame.minX, panel.minX, title)
            XCTAssertLessThanOrEqual(frame.maxX, panel.maxX, title)
        }
        XCTAssertGreaterThanOrEqual(message.frame.minX, panel.minX)
        XCTAssertLessThanOrEqual(message.frame.maxX, panel.maxX)
        XCTAssertGreaterThan(app.buttons["startClaude"].frame.maxX, panel.maxX - 20, "Start Claude is not at the right edge")
        XCTAssertEqual(panel.maxY, app.scrollViews["canvasArea"].frame.maxY, accuracy: 1, "the terminal does not reach the bottom")
    }

    /// With the terminal in its own window, a title still being typed in the map's window
    /// does not keep Claude waiting: the terminal's window takes the keyboard and the
    /// editor ends with the title as typed.
    @MainActor
    func testWithTheTerminalInItsOwnWindowAnEditorLeftOpenDoesNotKeepClaudeWaiting() throws {
        let command = try claude(doing: """
            echo STARTED
            await go
            hook UserPromptSubmit ',"prompt":"Add rent"'
            change Rent
            hook Stop ''
            echo REQUEST DONE
            """)
        let app = XCUIApplication()
        let canvas = launch(app, opening: try map(), claude: command, placement: "MindyUITestsClaudePlacementWindow")
        app.menuBars.menuBarItems["View"].click()
        app.menuBars.menuItems["Terminal Position"].hover()
        app.menuBars.menuItems["placeTerminal:#window"].click()
        node("Plan", in: canvas).click()
        app.typeText("Ca")
        openTerminal(app, until: "STARTED")
        try signal("go")
        waitUntil(app.textViews["terminal"], is: "value CONTAINS %@", "REQUEST DONE", timeout: 30)
        XCTAssertTrue(node("Rent", in: canvas).exists)
        XCTAssertTrue(node("Ca", in: canvas).exists)
    }

    /// The same with a web address being typed in the inspector: it is applied when the
    /// terminal's window takes the keyboard.
    @MainActor
    func testWithTheTerminalInItsOwnWindowAWebAddressBeingTypedDoesNotKeepClaudeWaiting() throws {
        let command = try claude(doing: """
            echo STARTED
            await go
            hook UserPromptSubmit ',"prompt":"Add rent"'
            change Rent
            hook Stop ''
            echo REQUEST DONE
            """)
        let app = XCUIApplication()
        let canvas = launch(app, opening: try map(), claude: command, placement: "MindyUITestsClaudePlacementWindow")
        app.menuBars.menuBarItems["View"].click()
        app.menuBars.menuItems["Terminal Position"].hover()
        app.menuBars.menuItems["placeTerminal:#window"].click()
        node("Goal", in: canvas).click()
        let address = app.textFields["webAddress"]
        address.click()
        address.typeText("https://example.com")
        openTerminal(app, until: "STARTED")
        try signal("go")
        waitUntil(app.textViews["terminal"], is: "value CONTAINS %@", "REQUEST DONE", timeout: 30)
        XCTAssertTrue(node("Rent", in: canvas).exists)
        let terminalWindow = app.windows.matching(NSPredicate(format: "title ENDSWITH %@", " — Terminal")).firstMatch
        terminalWindow.buttons[XCUIIdentifierCloseWindow].click()
        waitUntil(terminalWindow, is: "exists == false")
        node("Plan", in: canvas).click()
        node("Goal", in: canvas).click()
        XCTAssertEqual(address.value as? String, "https://example.com")
    }

    /// The terminal's window takes the keyboard only from an editor: the search keeps it,
    /// and typing goes on in the search when the map's window is in front again.
    @MainActor
    func testWithTheTerminalInItsOwnWindowTheSearchKeepsTheKeyboard() throws {
        let command = try claude(doing: "echo STARTED")
        let app = XCUIApplication()
        _ = launch(app, opening: try map(), claude: command, placement: "MindyUITestsClaudePlacementWindow")
        app.menuBars.menuBarItems["View"].click()
        app.menuBars.menuItems["Terminal Position"].hover()
        app.menuBars.menuItems["placeTerminal:#window"].click()
        app.typeKey("f", modifierFlags: .command)
        let search = app.searchFields["search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        app.typeText("Pl")
        openTerminal(app, until: "STARTED")
        let terminalWindow = app.windows.matching(NSPredicate(format: "title ENDSWITH %@", " — Terminal")).firstMatch
        terminalWindow.buttons[XCUIIdentifierCloseWindow].click()
        waitUntil(terminalWindow, is: "exists == false")
        app.typeText("an")
        XCTAssertEqual(search.value as? String, "Plan")
    }

    /// While the user types a title, Claude's change waits, and comes when the typing ends.
    @MainActor
    func testClaudesChangeWaitsWhileTheUserTypesATitle() throws {
        let command = try claude(doing: """
            echo STARTED
            await go
            hook UserPromptSubmit ',"prompt":"Add rent"'
            echo CHANGING
            change Rent
            hook Stop ''
            echo REQUEST DONE
            """)
        let app = XCUIApplication()
        let canvas = launch(app, opening: try map(), claude: command)
        openTerminal(app, until: "STARTED")
        node("Plan", in: canvas).click()
        app.typeText("Ca")
        XCTAssertTrue(node("Ca", in: canvas).waitForExistence(timeout: 5))
        try signal("go")
        let terminal = app.textViews["terminal"]
        waitUntil(terminal, is: "value CONTAINS %@", "CHANGING")
        RunLoop.current.run(until: Date().addingTimeInterval(2))
        XCTAssertFalse(node("Rent", in: canvas).exists)
        XCTAssertFalse((terminal.value as? String ?? "").contains("REQUEST DONE"))
        app.typeKey(.escape, modifierFlags: [])
        waitUntil(terminal, is: "value CONTAINS %@", "REQUEST DONE")
        XCTAssertTrue(node("Rent", in: canvas).exists)
        XCTAssertTrue(node("Ca", in: canvas).exists)
    }

    /// The key of a closed map's window opens nothing: a program still holding it after
    /// Claude is gone gets 401, as one that never had it.
    @MainActor
    func testAClosedMapsKeyNoLongerReachesTheServer() throws {
        let before = folder.appending(path: "before-close")
        let after = folder.appending(path: "after-close")
        let closed = folder.appending(path: "closed")
        let command = try claude(doing: """
            ask() {
              curl -s -o /dev/null -w '%{http_code}' -H "Authorization: $auth" -H 'Content-Type: application/json' \\
                -H 'Accept: application/json, text/event-stream' --data-binary \\
                '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"read_map","arguments":{}}}' "$url"
            }
            ask > "\(before.path)"
            (
              trap '' HUP
              n=0
              while [ ! -f "\(closed.path)" ] && [ $n -lt 150 ]; do sleep 0.2; n=$((n + 1)); done
              ask > "\(after.path).part"
              mv "\(after.path).part" "\(after.path)"
            ) &
            echo ASKED
            """)
        let app = XCUIApplication()
        let canvas = launch(app, opening: try map(), claude: command)
        openTerminal(app, until: "ASKED")
        XCTAssertEqual(try String(contentsOf: before, encoding: .utf8), "200")
        app.windows.containing(.layoutArea, identifier: "canvas").firstMatch.buttons[XCUIIdentifierCloseWindow].click()
        waitUntil(canvas, is: "exists == false")
        try signal("closed")
        let deadline = Date().addingTimeInterval(10)
        while !FileManager.default.fileExists(atPath: after.path), Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        XCTAssertEqual(try String(contentsOf: after, encoding: .utf8), "401")
    }

    /// Closing the map while a request runs asks first. Cancel keeps the map and Claude;
    /// Close hangs Claude up.
    @MainActor
    func testClosingTheMapWhileClaudeWorksAsksFirstAndClosingHangsClaudeUp() throws {
        let command = try claude(doing: """
            hook UserPromptSubmit ',"prompt":"Add the costs"'
            echo PROMPT SENT
            """)
        let app = XCUIApplication()
        let canvas = launch(app, opening: try map(), claude: command)
        openTerminal(app, until: "PROMPT SENT")
        let window = app.windows.containing(.layoutArea, identifier: "canvas").firstMatch
        window.buttons[XCUIIdentifierCloseWindow].click()
        let sheet = window.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        XCTAssertTrue(sheet.staticTexts.matching(NSPredicate(format: "value BEGINSWITH %@", "Claude is still working")).firstMatch.exists)
        sheet.buttons["Cancel"].click()
        waitUntil(sheet, is: "exists == false")
        XCTAssertTrue(canvas.exists)
        XCTAssertFalse(FileManager.default.fileExists(atPath: hungUp.path))

        window.buttons[XCUIIdentifierCloseWindow].click()
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        sheet.buttons["Close"].click()
        waitUntil(canvas, is: "exists == false")
        let deadline = Date().addingTimeInterval(10)
        while !FileManager.default.fileExists(atPath: hungUp.path), Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: hungUp.path), "Claude was not hung up")
    }
}
