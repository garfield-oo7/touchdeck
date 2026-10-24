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
        XCTAssertEqual(p.columns, 3, "5 cells → 3 per row")
        XCTAssertEqual(p.rows, 2)
        XCTAssertEqual(p.cells.map(\.label), ["T3 Mac", "Cursor", "Box", "Up", "Fifth"])
        XCTAssertEqual(p.cells[0].action, .safari("http://localhost:3773/"))
        XCTAssertEqual(p.cells[0].icon, "laptopcomputer")
        XCTAssertNil(p.cells[1].icon, "- means no icon")
        XCTAssertNil(p.cells[2].icon, "empty means no icon")
        XCTAssertEqual(p.cells[3].action, .shell("open -na Ghostty --args -e ssh lostcase"))
        XCTAssertEqual(p.cells[4].column, 1)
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
        XCTAssertEqual(p.cells.map(\.label), ["T3", "Cursor", "Claude", "Terminal"])
        XCTAssertEqual(p.columns, 2)
        XCTAssertEqual(p.rows, 2)
        XCTAssertEqual(p.cells[0].action, .sequence([.safari("http://localhost:3773/"),
                                                     .safari("http://100.70.46.2:3773/")]))
        XCTAssertEqual(p.cells[0].icon, "@app:T3 Code (Nightly)")
        XCTAssertEqual(p.cells[1].action, .app("Cursor"))
        XCTAssertEqual(p.cells[3].action, .app("Terminal"))
        XCTAssertEqual(p.cells[3].icon, ConfigPanel.appIcon)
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

final class TabStripTests: XCTestCase {
    let layout = DeckLayout(tabCount: 2)
    let numpad = NumpadPanel()

    func testTabStripRegions() {
        XCTAssertEqual(layout.region(at: Point(x: 0.50, y: 0.95)), .tab(0))
        XCTAssertEqual(layout.region(at: Point(x: 0.90, y: 1.00)), .tab(1))
        XCTAssertEqual(layout.region(at: Point(x: 0.50, y: 0.86)), .panel)
        XCTAssertEqual(layout.region(at: Point(x: 0.20, y: 0.95)), .slider(1), "sliders keep full height")
    }

    func testGridShrinksBelowTabs() {
        XCTAssertEqual(layout.gridArea.maxY, 0.87, accuracy: 1e-9)
        XCTAssertNil(layout.cellIndex(at: Point(x: 0.5, y: 0.95), in: numpad), "tab strip isn't a cell")
        XCTAssertEqual(layout.cellIndex(at: Point(x: 0.5, y: 0.85), in: numpad).map { numpad.cells[$0].label }, "7")
        for (i, cell) in numpad.cells.enumerated() {
            let r = layout.cellRect(cell, in: numpad)
            XCTAssertEqual(layout.cellIndex(at: Point(x: r.x + r.width / 2, y: r.y + r.height / 2), in: numpad), i)
        }
    }

    func testSinglePanelHasNoStrip() {
        XCTAssertEqual(DeckLayout().gridArea, DeckLayout().panelArea)
        XCTAssertEqual(DeckLayout().region(at: Point(x: 0.5, y: 0.95)), .panel)
    }

    func testTapOnTabFiresOnLiftInside() {
        var t = TouchTracker(layout: layout, panel: numpad)
        XCTAssertEqual(t.process([TouchSample(id: 1, x: 0.9, y: 0.95, state: 4)]), [])
        XCTAssertEqual(t.pressedTabs, [1])
        XCTAssertEqual(t.process([]), [.tab(index: 1)])
    }

    func testTabTapCancelledBySlidingOff() {
        var t = TouchTracker(layout: layout, panel: numpad)
        t.process([TouchSample(id: 1, x: 0.9, y: 0.95, state: 4)])
        t.process([TouchSample(id: 1, x: 0.9, y: 0.5, state: 4)])
        XCTAssertEqual(t.process([]), [], "a tab finger never types a cell")
    }

    func testSwitchingPanelDropsGridFingersButKeepsSliders() {
        var t = TouchTracker(layout: layout, panel: numpad)
        t.process([TouchSample(id: 1, x: 0.5, y: 0.85, state: 4), TouchSample(id: 2, x: 0.2, y: 0.5, state: 4)])
        t.panel = ConfigPanel.parse(name: "Dev", text: DevPad.defaultText).panel
        XCTAssertEqual(t.fingers.keys.sorted(), [2])
        // The old grid finger reappears as a new touch on the new grid; lifting it now types that cell.
        let e = t.process([TouchSample(id: 2, x: 0.2, y: 0.5, state: 4)])
        XCTAssertEqual(e.count, 1)
        XCTAssertEqual(t.process([]), [])
    }
}

final class DismissTests: XCTestCase {
    func testDismissClosesTappedDeck() {
        var g = TypingGuard(tapToToggle: true)
        _ = g.handle(.flags(control: true, others: false), at: 1)
        _ = g.handle(.flags(control: false, others: false), at: 1.1)
        XCTAssertEqual(g.handle(.dismiss, at: 2).effect, .hide)
        XCTAssertEqual(g.state, .idle)
    }

    func testDismissWhileHoldingWaitsForRelease() {
        var g = TypingGuard()
        _ = g.handle(.flags(control: true, others: false), at: 1)
        _ = g.handle(.timer(blocked: false), at: 1.2)
        XCTAssertEqual(g.handle(.dismiss, at: 2).effect, .hide)
        XCTAssertEqual(g.state, .suppressed)
        XCTAssertEqual(g.handle(.timer(blocked: false), at: 3).effect, .none, "doesn't reopen while Control is held")
        XCTAssertEqual(g.handle(.flags(control: false, others: false), at: 4).effect, .none)
        XCTAssertEqual(g.state, .idle)
    }

    func testDismissWhenHiddenDoesNothing() {
        var g = TypingGuard()
        XCTAssertEqual(g.handle(.dismiss, at: 1).effect, .none)
    }
}
