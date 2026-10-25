import XCTest
@testable import TouchDeckCore

final class ScreenLayoutTests: XCTestCase {
    let controls = DeckLayout.controlsScreen(tabCount: 3)
    let panel = DeckLayout.panelScreen(tabCount: 3)
    let numpad = NumpadPanel()

    func testStripAcrossTheTopOfEveryScreen() {
        for layout in [controls, panel] {
            XCTAssertEqual(layout.region(at: Point(x: 0.1, y: 0.95)), .tab(0))
            XCTAssertEqual(layout.region(at: Point(x: 0.5, y: 0.95)), .tab(1))
            XCTAssertEqual(layout.region(at: Point(x: 1.0, y: 1.0)), .tab(2))
        }
    }

    func testControlsScreenRegions() {
        XCTAssertEqual(controls.region(at: Point(x: 0.1, y: 0.5)), .slider(0))
        XCTAssertEqual(controls.region(at: Point(x: 0.6, y: 0.5)), .slider(2))
        XCTAssertEqual(controls.region(at: Point(x: 0.3, y: 0.05)), .sliderButton(1))
        XCTAssertNil(controls.region(at: Point(x: 0.72, y: 0.5)), "gap between sliders and buttons")
        XCTAssertEqual(controls.region(at: Point(x: 0.85, y: 0.6)), .panel)
        XCTAssertEqual(controls.region(at: Point(x: 0.85, y: 0.2)), .panel)
        XCTAssertNil(controls.region(at: Point(x: 0.85, y: 0.05)), "buttons don't reach the bottom")
        XCTAssertNil(controls.region(at: Point(x: 0.85, y: 0.8)), "or the strip")
        XCTAssertEqual(controls.sliderValue(y: controls.sliderY(value: 0.52)), 0.52, accuracy: 1e-9)
        XCTAssertLessThanOrEqual(controls.sliderY(value: 1), controls.sliderArea.maxY)
    }

    func testControlsButtons() {
        let p = ControlsPanel()
        func label(_ x: Double, _ y: Double) -> String? { controls.cellIndex(at: Point(x: x, y: y), in: p).map { p.cells[$0].label } }
        XCTAssertEqual(label(0.80, 0.70), "Switch mic")
        XCTAssertEqual(label(0.99, 0.45), "Switch mic", "top half of the buttons")
        XCTAssertEqual(label(0.80, 0.40), "Switch speakers")
        XCTAssertEqual(label(0.99, 0.13), "Switch speakers")
        XCTAssertEqual(p.cells.map(\.action), [.command(.nextInput), .command(.nextOutput)])
        XCTAssertFalse(CellAction.command(.nextInput).closesDeck, "buttons keep the deck open")
    }

    func testPanelScreenHasNoSliders() {
        XCTAssertEqual(panel.region(at: Point(x: 0.05, y: 0.5)), .panel)
        XCTAssertEqual(panel.region(at: Point(x: 0.05, y: 0.02)), .panel, "no icon zones either")
        XCTAssertEqual(panel.cellIndex(at: Point(x: 0.1, y: 0.8), in: numpad).map { numpad.cells[$0].label }, "7")
        XCTAssertEqual(panel.cellIndex(at: Point(x: 0.95, y: 0.02), in: numpad).map { numpad.cells[$0].label }, "⏎")
        for (i, cell) in numpad.cells.enumerated() {
            let r = panel.cellRect(cell, in: numpad)
            XCTAssertEqual(panel.cellIndex(at: Point(x: r.x + r.width / 2, y: r.y + r.height / 2), in: numpad), i)
        }
    }

    func testTabTapFiresOnLiftInside() {
        var t = TouchTracker(layout: panel, panel: numpad)
        XCTAssertEqual(t.process([TouchSample(id: 1, x: 0.1, y: 0.95, state: 4)]), [])
        XCTAssertEqual(t.pressedTabs, [0])
        XCTAssertEqual(t.process([]), [.tab(index: 0)])
        t.process([TouchSample(id: 2, x: 0.1, y: 0.95, state: 4)])
        t.process([TouchSample(id: 2, x: 0.1, y: 0.5, state: 4)])
        XCTAssertEqual(t.process([]), [], "sliding off a tab cancels it")
    }
}

final class SwipeTests: XCTestCase {
    var t = TouchTracker(layout: .panelScreen(tabCount: 3), panel: NumpadPanel())

    func two(_ x: Double, _ y1: Double = 0.4, _ y2: Double = 0.6) -> [TouchSample] {
        [TouchSample(id: 1, x: x, y: y1, state: 4), TouchSample(id: 2, x: x + 0.05, y: y2, state: 4)]
    }

    func testTwoFingersLeftIsPrevious() {
        XCTAssertEqual(t.process(two(0.7)), [])
        XCTAssertEqual(t.process(two(0.62)), [], "not far enough yet")
        XCTAssertEqual(t.process(two(0.55)), [.swipe(next: false)])
    }

    func testTwoFingersRightIsNext() {
        t.process(two(0.3))
        XCTAssertEqual(t.process(two(0.45)), [.swipe(next: true)])
    }

    func testOneSwipePerGesture() {
        t.process(two(0.7))
        XCTAssertEqual(t.process(two(0.5)), [.swipe(next: false)])
        XCTAssertEqual(t.process(two(0.2)), [], "keeps going: still one swipe")
        t.process([])
        t.process(two(0.7))
        XCTAssertEqual(t.process(two(0.5)), [.swipe(next: false)], "a new gesture can swipe again")
    }

    func testSwipeCancelsTheCellsUnderTheFingers() {
        t.process(two(0.7))
        t.process(two(0.5))
        XCTAssertTrue(t.highlightedCells.isEmpty)
        XCTAssertEqual(t.process([]), [], "no key on lift")
    }

    func testVerticalTwoFingerMoveIsNotASwipe() {
        var c = TouchTracker(layout: .controlsScreen(tabCount: 3), panel: ControlsPanel())
        c.process([TouchSample(id: 1, x: 0.1, y: 0.3, state: 4), TouchSample(id: 2, x: 0.3, y: 0.3, state: 4)])
        let e = c.process([TouchSample(id: 1, x: 0.12, y: 0.7, state: 4), TouchSample(id: 2, x: 0.32, y: 0.7, state: 4)])
        XCTAssertFalse(e.contains(.swipe(next: true)) || e.contains(.swipe(next: false)))
        XCTAssertEqual(e, [], "two fingers never move sliders")
    }

    func testOneFingerDragIsNotASwipe() {
        t.process([TouchSample(id: 1, x: 0.8, y: 0.5, state: 4)])
        XCTAssertEqual(t.process([TouchSample(id: 1, x: 0.2, y: 0.5, state: 4)]), [])
    }

    func testSecondFingerLandingReanchors() {
        t.process([TouchSample(id: 1, x: 0.8, y: 0.5, state: 4)])
        t.process([TouchSample(id: 1, x: 0.5, y: 0.5, state: 4)])   // one finger moved far first
        XCTAssertEqual(t.process(two(0.5)), [], "measured from when the pair formed")
    }

    func testSwitchScreenCancelsFingersStillDown() {
        t.process([TouchSample(id: 1, x: 0.1, y: 0.8, state: 4)])
        t.switchScreen(layout: .controlsScreen(tabCount: 3), panel: ControlsPanel(), buttons: [1, 2])
        XCTAssertEqual(t.process([TouchSample(id: 1, x: 0.1, y: 0.5, state: 4)]), [], "doesn't grab a slider")
        XCTAssertEqual(t.process([]), [])
        t.process([TouchSample(id: 3, x: 0.1, y: 0.5, state: 4)], at: 0)
        XCTAssertEqual(t.tick(at: 0.2).count, 1, "new fingers work")
    }
}

final class SwitchPreviewTests: XCTestCase {
    func testSwitchPreview() {
        XCTAssertEqual(switchPreview(current: "MacBook Pro Microphone", next: "EarPods Microphone"), "MacBook → EarPods")
        XCTAssertEqual(switchPreview(current: nil, next: "EarPods"), "→ EarPods")
        XCTAssertEqual(switchPreview(current: "EarPods", next: "EarPods"), "→ EarPods")
        XCTAssertNil(switchPreview(current: "EarPods", next: nil))
    }
}
