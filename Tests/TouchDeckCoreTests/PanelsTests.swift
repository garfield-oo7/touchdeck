import XCTest
@testable import TouchDeckCore

final class ConfigPanelTests: XCTestCase {
    func testParsesCellsIntoAGrid() {
        let (p, errors) = ConfigPanel.parse(name: "Dev", text: """
            # comment
            T3 Mac | laptopcomputer | safari http://localhost:3773/

            Cursor | - | app Cursor
            Box    |   | url http://100.70.46.2:3773/
            Up     | arrow.up | shell open -na Ghostty --args -e ssh lostcase
            Fifth  | - | app Safari
            """)
        XCTAssertEqual(errors, [])
        XCTAssertEqual(p.cells.map(\.row), [0, 0, 0, 1, 1], "5 cells → 3 per row")
        XCTAssertEqual(p.rows, 2)
        XCTAssertEqual(p.cells.map(\.label), ["T3 Mac", "Cursor", "Box", "Up", "Fifth"])
        XCTAssertEqual(p.cells[0].action, .safari("http://localhost:3773/"))
        XCTAssertEqual(p.cells[0].icon, "laptopcomputer")
        XCTAssertNil(p.cells[1].icon, "- means no icon")
        XCTAssertNil(p.cells[2].icon, "empty means no icon")
        XCTAssertEqual(p.cells[3].action, .shell("open -na Ghostty --args -e ssh lostcase"))
        XCTAssertEqual(p.cells[4].row, 1)
    }

    func testBadLinesAreReportedAndSkipped() {
        let (p, errors) = ConfigPanel.parse(name: "Dev", text: """
            just a label
            Foo | - | launch rockets
            Bar | - | app
            | - | app Cursor
            Ok | - | app Cursor
            """)
        XCTAssertEqual(p.cells.map(\.label), ["Ok"])
        XCTAssertEqual(errors.count, 4)
        XCTAssertTrue(errors[1].hasPrefix("line 2:"))
    }

    /// A short last row leaves no hole: its cells share the full width of the pad.
    func testShortLastRowFillsThePad() {
        let layout = DeckLayout.panelScreen(tabCount: 2)
        func widths(_ count: Int) -> [[Double]] {
            let text = (1...count).map { "C\($0) | - | app X" }.joined(separator: "\n")
            let p = ConfigPanel.parse(name: "Dev", text: text).panel
            let rects = p.cells.map { layout.cellRect($0, in: p) }
            // Every point in a cell's rect belongs to that cell.
            for (i, r) in rects.enumerated() {
                XCTAssertEqual(layout.cellIndex(at: Point(x: r.x + r.width / 2, y: r.y + r.height / 2), in: p), i)
            }
            return (0..<p.rows).map { row in
                zip(p.cells, rects).filter { $0.0.row == row }.map { ($0.1.width * 1000).rounded() / 1000 }
            }
        }
        XCTAssertEqual(widths(1), [[1]])
        XCTAssertEqual(widths(3), [[0.5, 0.5], [1]])
        XCTAssertEqual(widths(4), [[0.5, 0.5], [0.5, 0.5]])
        XCTAssertEqual(widths(5), [[0.333, 0.333, 0.333], [0.5, 0.5]])
        XCTAssertEqual(widths(7), [[0.333, 0.333, 0.333], [0.333, 0.333, 0.333], [1]])
        XCTAssertEqual(widths(10), [[0.25, 0.25, 0.25, 0.25], [0.25, 0.25, 0.25, 0.25], [0.5, 0.5]])
        XCTAssertEqual(widths(11).last, [0.333, 0.333, 0.333])
    }

    func testCapsAtSixteenCells() {
        let text = (1...18).map { "C\($0) | - | app X" }.joined(separator: "\n")
        let (p, errors) = ConfigPanel.parse(name: "Dev", text: text)
        XCTAssertEqual(p.cells.count, 16)
        XCTAssertEqual(p.rows, 4)
        XCTAssertEqual(errors.count, 2)
    }

    func testEmptyFileGivesOneEmptyRow() {
        let (p, errors) = ConfigPanel.parse(name: "Dev", text: "# nothing\n")
        XCTAssertTrue(p.cells.isEmpty)
        XCTAssertEqual(p.rows, 1)
        XCTAssertEqual(errors, [])
    }

    func testDefaultDevPadParsesCleanly() {
        let (p, errors) = ConfigPanel.parse(name: DevPad.name, text: DevPad.defaultText)
        XCTAssertEqual(errors, [])
        XCTAssertEqual(p.cells.map(\.label), ["T3", "T3 Box", "Terminal"])
        XCTAssertEqual(p.rows, 2)
        XCTAssertEqual(p.cells[0].action, .app("T3 Code (Beta)"))
        XCTAssertEqual(p.cells[0].icon, ConfigPanel.appIcon)
        XCTAssertEqual(p.cells[1].action, .safari("http://100.70.46.2:3773/"))
        XCTAssertEqual(p.cells[2].action, .app("Terminal"))
    }

    func testStayKeepsTheDeckOpen() {
        let (p, errors) = ConfigPanel.parse(name: DevPad.name, text: """
            Up    | - | stay keys cmd+opt+up
            Twice | - | STAY send /compact ; keys return
            Go    | - | keys cmd+opt+up
            """)
        XCTAssertEqual(errors, [])
        XCTAssertEqual(p.cells.map(\.staysOpen), [true, true, false])
        XCTAssertEqual(p.cells[0].action, .key(KeyStroke(keyCode: 0x7E, modifiers: [.command, .option])))
        XCTAssertEqual(p.cells[1].action, .sequence([.send("/compact"), .key(KeyStroke(keyCode: 0x24))]))
        XCTAssertTrue(p.cells[0].action.closesDeck, "the action alone would close it")
    }

    func testDirectivesAreErrorsInTheDevPad() {
        let (p, errors) = ConfigPanel.parse(name: DevPad.name, text: "@app com.apple.Safari\nOk | - | app Cursor")
        XCTAssertEqual(p.cells.map(\.label), ["Ok"])
        XCTAssertEqual(errors.count, 1)
        XCTAssertTrue(errors[0].hasPrefix("line 1:"))
    }

    func testSemicolonJoinsActions() {
        XCTAssertEqual(ConfigPanel.parseAction("app Cursor; app Claude ;url http://x/"),
                       .sequence([.app("Cursor"), .app("Claude"), .url("http://x/")]))
        XCTAssertEqual(ConfigPanel.parseAction("SAFARI http://a/ ; Safari http://b/"),
                       .sequence([.safari("http://a/"), .safari("http://b/")]))
    }

    func testSemicolonsInsideAnActionStay() {
        XCTAssertEqual(ConfigPanel.parseAction("shell cd /tmp; ls; echo hi"), .shell("cd /tmp; ls; echo hi"))
        XCTAssertEqual(ConfigPanel.parseAction("url http://x/?a=1;b=2"), .url("http://x/?a=1;b=2"))
    }

    func testShellTakesTheRestOfTheLine() {
        // `type` is also a zsh builtin; it must not start a new step inside a command.
        XCTAssertEqual(ConfigPanel.parseAction("shell cd ~/x; type -a node"), .shell("cd ~/x; type -a node"))
        XCTAssertEqual(ConfigPanel.parseAction("shell make; app Finder; url http://x/"),
                       .shell("make; app Finder; url http://x/"))
        XCTAssertEqual(ConfigPanel.parseAction("app Ghostty ; shell cd /tmp; keys esc"),
                       .sequence([.app("Ghostty"), .shell("cd /tmp; keys esc")]))
        XCTAssertNil(ConfigPanel.parseAction("shell"))
    }

    func testShortcutAction() {
        XCTAssertEqual(ConfigPanel.parseAction("shortcut Toggle Focus"), .shortcut("Toggle Focus"))
        XCTAssertEqual(ConfigPanel.parseAction("app Music; shortcut Play Mix"),
                       .sequence([.app("Music"), .shortcut("Play Mix")]))
        XCTAssertFalse(CellAction.shortcut("X").closesDeck, "you see whether it worked")
    }

    func testSplitsOnlyBeforeAnActionWithAnArgument() {
        // A bare action name with nothing after it isn't a new step.
        XCTAssertEqual(ConfigPanel.parseAction("app Cursor; app"), .app("Cursor; app"))
        XCTAssertEqual(ConfigPanel.parseAction("app Cursor; app X"), .sequence([.app("Cursor"), .app("X")]))
    }

    func testSequenceClosesDeckIfAnyStepLaunches() {
        XCTAssertTrue(CellAction.sequence([.key(KeyStroke(keyCode: 0x24)), .app("X")]).closesDeck)
        XCTAssertFalse(CellAction.sequence([.key(KeyStroke(keyCode: 0x24))]).closesDeck)
    }

    func testIconApp() {
        XCTAssertEqual(ConfigPanel.iconApp("@app", action: .app("Cursor")), "Cursor")
        XCTAssertEqual(ConfigPanel.iconApp("@app", action: .sequence([.safari("u"), .app("Claude")])), "Claude")
        XCTAssertNil(ConfigPanel.iconApp("@app", action: .safari("u")), "no app to take the icon from")
        XCTAssertEqual(ConfigPanel.iconApp("@app:T3 Code (Nightly)", action: .safari("u")), "T3 Code (Nightly)")
        XCTAssertNil(ConfigPanel.iconApp("@app:", action: .safari("u")))
        XCTAssertNil(ConfigPanel.iconApp("server.rack", action: .app("X")))
    }

    func testColumnsAdaptToCellCount() {
        XCTAssertEqual([1, 2, 4, 5, 9, 10, 16].map(ConfigPanel.columns(for:)), [2, 2, 2, 3, 3, 4, 4])
    }

    func testOnlyKeyActionsKeepTheDeckOpen() {
        XCTAssertFalse(CellAction.key(KeyStroke(keyCode: 0x52)).closesDeck)
        XCTAssertTrue(CellAction.app("Cursor").closesDeck)
        XCTAssertTrue(CellAction.safari("x").closesDeck)
    }
}

final class DismissTests: XCTestCase {
    func testDismissClosesTappedDeck() {
        var g = TypingGuard(tapToToggle: true)
        _ = g.handle(.flags(trigger: true, others: false), at: 1)
        _ = g.handle(.flags(trigger: false, others: false), at: 1.1)
        XCTAssertEqual(g.handle(.dismiss, at: 2).effect, .hide)
        XCTAssertEqual(g.state, .idle)
    }

    func testDismissWhileHoldingWaitsForRelease() {
        var g = TypingGuard()
        _ = g.handle(.flags(trigger: true, others: false), at: 1)
        _ = g.handle(.timer(blocked: false), at: 1.2)
        XCTAssertEqual(g.handle(.dismiss, at: 2).effect, .hide)
        XCTAssertEqual(g.state, .suppressed)
        XCTAssertEqual(g.handle(.timer(blocked: false), at: 3).effect, .none, "doesn't reopen while Control is held")
        XCTAssertEqual(g.handle(.flags(trigger: false, others: false), at: 4).effect, .none)
        XCTAssertEqual(g.state, .idle)
    }

    func testDismissWhenHiddenDoesNothing() {
        var g = TypingGuard()
        XCTAssertEqual(g.handle(.dismiss, at: 1).effect, .none)
    }
}
