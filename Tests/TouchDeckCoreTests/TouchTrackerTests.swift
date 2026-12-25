import XCTest
@testable import TouchDeckCore

final class TouchTrackerTests: XCTestCase {
    var t = TouchTracker(layout: DeckLayout(), panel: NumpadPanel())

    func typedLabels(_ events: [TouchEvent]) -> [String] {
        events.compactMap {
            if case let .typed(cell) = $0 { return t.panel.cells[cell].label }
            return nil
        }
    }

    func testTapOnCellTypesOnLift() {
        XCTAssertEqual(t.process([TouchSample(id: 1, x: 0.5, y: 0.95, state: 3)]), [])
        XCTAssertEqual(t.highlightedCells.map { t.panel.cells[$0].label }, ["7"])
        XCTAssertEqual(t.process([TouchSample(id: 1, x: 0.5, y: 0.95, state: 4)]), [])
        let events = t.process([TouchSample(id: 1, x: 0.5, y: 0.95, state: 5)])
        XCTAssertEqual(typedLabels(events), ["7"])
        XCTAssertTrue(t.fingers.isEmpty)
        XCTAssertTrue(t.highlightedCells.isEmpty)
    }

    func testLiftUsesLastTouchingPositionNotBreakPosition() {
        t.process([TouchSample(id: 1, x: 0.5, y: 0.95, state: 4)])
        // The break-touch frame reports a position that has drifted into "4".
        let events = t.process([TouchSample(id: 1, x: 0.5, y: 0.6, state: 5)])
        XCTAssertEqual(typedLabels(events), ["7"])
    }

    func testFingerVanishingFromFrameCountsAsLift() {
        t.process([TouchSample(id: 1, x: 0.66, y: 0.3, state: 4)])
        XCTAssertEqual(typedLabels(t.process([])), ["2"])
    }

    func testSlidingBetweenCellsTypesWhereYouLift() {
        t.process([TouchSample(id: 1, x: 0.5, y: 0.95, state: 4)])   // 7
        t.process([TouchSample(id: 1, x: 0.66, y: 0.95, state: 4)])  // 8
        XCTAssertEqual(t.highlightedCells.map { t.panel.cells[$0].label }, ["8"])
        XCTAssertEqual(typedLabels(t.process([])), ["8"])
    }

    func testPanelFingerDraggedOutOfPanelTypesNothing() {
        t.process([TouchSample(id: 1, x: 0.5, y: 0.95, state: 4)])
        t.process([TouchSample(id: 1, x: 0.2, y: 0.95, state: 4)])
        XCTAssertTrue(t.highlightedCells.isEmpty)
        XCTAssertEqual(t.process([]), [])
    }

    func testSliderFollowsAbsoluteYAndStaysCaptured() {
        t.sliderDelay = 0
        XCTAssertEqual(t.process([TouchSample(id: 1, x: 0.2, y: 0.54, state: 3)]),
                       [.slider(index: 1, value: 0.5)])
        // Drifting sideways, even into the panel, keeps driving slider 1.
        let e = t.process([TouchSample(id: 1, x: 0.7, y: 0.92, state: 4)])
        XCTAssertEqual(e.count, 1)
        guard case let .slider(index, value) = e[0] else { return XCTFail() }
        XCTAssertEqual(index, 1)
        XCTAssertEqual(value, 1, accuracy: 1e-9)
        XCTAssertTrue(t.highlightedCells.isEmpty)
        XCTAssertEqual(t.process([]), [], "lifting a slider finger types nothing")
    }

    func testFingerStartingInGapDoesNothing() {
        XCTAssertEqual(t.process([TouchSample(id: 1, x: 0.44, y: 0.5, state: 4)]), [])
        XCTAssertEqual(t.process([TouchSample(id: 1, x: 0.5, y: 0.95, state: 4)]), [])
        XCTAssertEqual(t.process([]), [])
    }

    func testHoverIsIgnored() {
        XCTAssertEqual(t.process([TouchSample(id: 1, x: 0.5, y: 0.95, state: 1)]), [])
        XCTAssertEqual(t.process([TouchSample(id: 1, x: 0.5, y: 0.95, state: 2)]), [])
        XCTAssertTrue(t.fingers.isEmpty)
        XCTAssertEqual(t.process([]), [])
    }

    func testTwoFingersAtOnce() {
        let e = t.process([
            TouchSample(id: 1, x: 0.05, y: 0.08, state: 4),   // slider 0 at 0
            TouchSample(id: 2, x: 0.95, y: 0.1, state: 4),    // ⏎
        ])
        XCTAssertEqual(e, [], "two fingers never move a slider")
        let e2 = t.process([TouchSample(id: 1, x: 0.05, y: 0.08, state: 4)])
        XCTAssertEqual(typedLabels(e2), ["⏎"], "a panel finger still types")
        XCTAssertEqual(t.fingers.count, 1)
        XCTAssertEqual(t.process([TouchSample(id: 1, x: 0.05, y: 0.5, state: 4)], at: 1), [],
                       "the slider finger stays released")
    }

    func testResetDropsFingersWithoutTyping() {
        t.process([TouchSample(id: 1, x: 0.5, y: 0.95, state: 4)])
        t.reset()
        XCTAssertEqual(t.process([]), [])
    }

    func testIconZoneTapFiresButtonForButtonSliders() {
        t = TouchTracker(layout: DeckLayout(), panel: NumpadPanel(), buttons: [2])
        XCTAssertEqual(t.process([TouchSample(id: 1, x: 0.35, y: 0.05, state: 4)]), [], "no slider change")
        XCTAssertEqual(t.pressedButtons, [2])
        XCTAssertEqual(t.process([]), [.sliderButton(index: 2)])
        XCTAssertTrue(t.pressedButtons.isEmpty)
    }

    func testIconZoneTapCancelledByDraggingOut() {
        t = TouchTracker(layout: DeckLayout(), panel: NumpadPanel(), buttons: [2])
        t.process([TouchSample(id: 1, x: 0.35, y: 0.05, state: 4)])
        XCTAssertEqual(t.process([TouchSample(id: 1, x: 0.35, y: 0.5, state: 4)]), [], "button finger never drives the slider")
        XCTAssertTrue(t.pressedButtons.isEmpty)
        XCTAssertEqual(t.process([]), [])
    }

    func testIconZoneOnSliderWithoutButtonSetsZero() {
        t = TouchTracker(layout: DeckLayout(), panel: NumpadPanel(), buttons: [2])
        XCTAssertEqual(t.process([TouchSample(id: 1, x: 0.05, y: 0.05, state: 4)]), [])
        XCTAssertEqual(t.process([]), [.slider(index: 0, value: 0)], "a quick tap sets it on lift")
    }

    func testSliderDraggedIntoIconZoneClampsAndDoesNotTap() {
        t = TouchTracker(layout: DeckLayout(), panel: NumpadPanel(), buttons: [2])
        t.process([TouchSample(id: 1, x: 0.35, y: 0.5, state: 4)])
        XCTAssertEqual(t.process([TouchSample(id: 1, x: 0.35, y: 0.02, state: 4)]), [.slider(index: 2, value: 0)])
        XCTAssertEqual(t.process([]), [])
    }

    // MARK: Slider hold (two-finger swipes start with one finger)

    func testSliderWaitsForTheDelay() {
        XCTAssertEqual(t.process([TouchSample(id: 1, x: 0.2, y: 0.54, state: 4)], at: 0), [])
        XCTAssertEqual(t.tick(at: 0.05), [])
        XCTAssertEqual(t.tick(at: 0.1), [.slider(index: 1, value: 0.5)], "a resting finger takes hold")
        XCTAssertEqual(t.tick(at: 0.2), [], "no repeats while it rests")
    }

    func testVerticalMoveTakesHoldAtOnce() {
        t.process([TouchSample(id: 1, x: 0.2, y: 0.54, state: 4)], at: 0)
        XCTAssertEqual(t.process([TouchSample(id: 1, x: 0.2, y: 0.62, state: 4)], at: 0.02).count, 1)
    }

    func testSidewaysMoveAloneDoesNotTakeHold() {
        t.process([TouchSample(id: 1, x: 0.05, y: 0.54, state: 4)], at: 0)
        XCTAssertEqual(t.process([TouchSample(id: 1, x: 0.25, y: 0.55, state: 4)], at: 0.03), [])
    }

    func testSecondFingerBeforeTheDelayLeavesTheSliderAlone() {
        t.process([TouchSample(id: 1, x: 0.2, y: 0.54, state: 4)], at: 0)
        let e = t.process([TouchSample(id: 1, x: 0.2, y: 0.54, state: 4),
                           TouchSample(id: 2, x: 0.35, y: 0.5, state: 4)], at: 0.04)
        XCTAssertEqual(e, [])
        XCTAssertEqual(t.process([], at: 0.3), [], "lifting after a gesture sets nothing")
    }

    func testSecondFingerSoonAfterPutsTheSliderBack() {
        t.sliderValues = [1: 0.3]
        t.process([TouchSample(id: 1, x: 0.2, y: 0.54, state: 4)], at: 0)
        XCTAssertEqual(t.tick(at: 0.15), [.slider(index: 1, value: 0.5)])
        let e = t.process([TouchSample(id: 1, x: 0.2, y: 0.54, state: 4),
                           TouchSample(id: 2, x: 0.35, y: 0.5, state: 4)], at: 0.3)
        XCTAssertEqual(e, [.slider(index: 1, value: 0.3)])
        XCTAssertEqual(t.sliderValues[1], 0.3)
    }

    func testSecondFingerLongAfterStopsButKeepsTheValue() {
        t.sliderValues = [1: 0.3]
        t.process([TouchSample(id: 1, x: 0.2, y: 0.54, state: 4)], at: 0)
        t.tick(at: 0.15)
        let e = t.process([TouchSample(id: 1, x: 0.2, y: 0.8, state: 4),
                           TouchSample(id: 2, x: 0.35, y: 0.5, state: 4)], at: 2)
        XCTAssertEqual(e, [])
    }

    // MARK: Key repeat (⌫ at x 0.95, y 0.95)

    func testEmptyTicksPreserveTouchesAndHighlightsBetweenRepeats() {
        let layout = DeckLayout.panelScreen(tabCount: 3)
        let panel = NumpadPanel()
        t = TouchTracker(layout: layout, panel: panel)
        let key = TouchSample(id: 1, x: 0.95, y: 0.8, state: 4)
        let tab = TouchSample(id: 2, x: 0.5, y: 0.95, state: 4)
        XCTAssertEqual(t.process([key, tab], at: 0), [])

        for time in [0.399, 0.449] {
            XCTAssertEqual(t.tick(at: time), [])
            XCTAssertEqual(t.fingers[1]?.position, key.position)
            XCTAssertEqual(t.fingers[2]?.position, tab.position)
            XCTAssertEqual(t.highlightedCells.map { panel.cells[$0].label }, ["⌫"])
            XCTAssertEqual(t.pressedTabs, [1])
            XCTAssertEqual(typedLabels(t.tick(at: time + 0.001)), ["⌫"])
        }
    }

    func testHoldingBackspaceRepeats() {
        t.repeatDelay = 0.4
        t.repeatInterval = 0.05
        XCTAssertEqual(t.process([TouchSample(id: 1, x: 0.95, y: 0.95, state: 4)], at: 10.0), [])
        XCTAssertEqual(t.tick(at: 10.3), [], "before the repeat delay")
        XCTAssertEqual(typedLabels(t.tick(at: 10.4)), ["⌫"])
        XCTAssertEqual(t.tick(at: 10.42), [])
        XCTAssertEqual(typedLabels(t.tick(at: 10.45)), ["⌫"])
        XCTAssertEqual(typedLabels(t.process([TouchSample(id: 1, x: 0.95, y: 0.95, state: 4)], at: 10.5)), ["⌫"])
        XCTAssertEqual(t.process([], at: 10.52), [], "lifting after repeating types nothing more")
    }

    func testQuickTapOnBackspaceTypesOnce() {
        t.process([TouchSample(id: 1, x: 0.95, y: 0.95, state: 4)], at: 10.0)
        XCTAssertEqual(t.tick(at: 10.1), [])
        XCTAssertEqual(typedLabels(t.process([], at: 10.15)), ["⌫"])
    }

    func testDigitsDoNotRepeat() {
        t.process([TouchSample(id: 1, x: 0.5, y: 0.95, state: 4)], at: 10.0)
        XCTAssertEqual(t.tick(at: 12.0), [])
        XCTAssertEqual(typedLabels(t.process([], at: 12.1)), ["7"])
    }

    func testSlidingOntoBackspaceStartsTheDelayThen() {
        t.process([TouchSample(id: 1, x: 0.80, y: 0.95, state: 4)], at: 10.0)   // 9
        t.process([TouchSample(id: 1, x: 0.95, y: 0.95, state: 4)], at: 11.0)   // ⌫
        XCTAssertEqual(t.tick(at: 11.3), [])
        XCTAssertEqual(typedLabels(t.tick(at: 11.4)), ["⌫"])
    }

    func testSlidingOffBackspaceStopsRepeating() {
        t.process([TouchSample(id: 1, x: 0.95, y: 0.95, state: 4)], at: 10.0)
        _ = t.tick(at: 10.5)
        t.process([TouchSample(id: 1, x: 0.80, y: 0.95, state: 4)], at: 10.6)   // onto 9
        XCTAssertEqual(t.tick(at: 12.0), [])
        XCTAssertEqual(typedLabels(t.process([], at: 12.1)), ["9"])
    }

    func testStallCatchesUpByAtMostThree() {
        t.process([TouchSample(id: 1, x: 0.95, y: 0.95, state: 4)], at: 10.0)
        XCTAssertEqual(t.tick(at: 11.4).count, 3)
        XCTAssertEqual(t.tick(at: 11.42), [], "no backlog after the cap")
    }

    // MARK: T3 tiles refreshing under a finger

    private func tiles(_ titles: [String?]) -> ConfigPanel {
        let pad = AppPad.parse(name: T3Pad.name, text: T3Pad.defaultText)
        let slots = titles.map { $0.map { T3Thread(id: $0, title: $0, state: .running, recency: .distantPast) } }
        return T3Threads.panel(base: pad.panel, slots: slots + Array(repeating: nil, count: 8 - slots.count),
                               environmentID: "e")
    }

    func testRefreshingTilesKeepsARestingFinger() {
        let layout = DeckLayout.panelScreen(tabCount: 3)
        let before = tiles(["a"])
        var tracker = TouchTracker(layout: layout, panel: before)
        let r = layout.cellRect(before.cells[0], in: before)
        _ = tracker.process([TouchSample(id: 1, x: r.x + r.width / 2, y: r.y + r.height / 2, state: 4)])
        tracker.refreshPanel(tiles(["a", "b"]))
        XCTAssertEqual(tracker.highlightedCells, [0])
        XCTAssertEqual(tracker.process([]), [.typed(cell: 0)])
        XCTAssertEqual(tracker.panel.cells[1].label, "b", "the new contents are in place")
    }

    func testAPanelOfAnotherShapeStillDropsTheFinger() {
        let layout = DeckLayout.panelScreen(tabCount: 3)
        let before = tiles(["a"])
        var tracker = TouchTracker(layout: layout, panel: before)
        let r = layout.cellRect(before.cells[0], in: before)
        _ = tracker.process([TouchSample(id: 1, x: r.x + r.width / 2, y: r.y + r.height / 2, state: 4)])
        tracker.refreshPanel(NumpadPanel())
        XCTAssertTrue(tracker.highlightedCells.isEmpty)
        XCTAssertEqual(tracker.process([]), [])
    }
}
