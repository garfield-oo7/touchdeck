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
        XCTAssertEqual(controls.region(at: Point(x: 0.5, y: 0.5)), .slider(2))
        XCTAssertEqual(controls.region(at: Point(x: 0.3, y: 0.05)), .sliderButton(1))
        XCTAssertNil(controls.region(at: Point(x: 0.8, y: 0.6)), "device cards are display-only")
        XCTAssertEqual(controls.region(at: Point(x: 0.8, y: 0.2)), .panel)
        XCTAssertEqual(controls.sliderValue(y: controls.sliderY(value: 0.52)), 0.52, accuracy: 1e-9)
        XCTAssertLessThanOrEqual(controls.sliderY(value: 1), controls.sliderArea.maxY)
    }

    func testControlsButtons() {
        let p = ControlsPanel()
        func label(_ x: Double, _ y: Double) -> String? { controls.cellIndex(at: Point(x: x, y: y), in: p).map { p.cells[$0].label } }
        XCTAssertEqual(label(0.65, 0.30), "Switch mic")
        XCTAssertEqual(label(0.95, 0.30), "Switch speakers")
        XCTAssertEqual(label(0.80, 0.05), "Reset mic to 52%")
        XCTAssertEqual(p.cells.map(\.action), [.command(.nextInput), .command(.nextOutput), .command(.resetMic)])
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

    func testTwoFingersLeftIsNext() {
        XCTAssertEqual(t.process(two(0.7)), [])
        XCTAssertEqual(t.process(two(0.62)), [], "not far enough yet")
        XCTAssertEqual(t.process(two(0.55)), [.swipe(next: true)])
    }

    func testTwoFingersRightIsPrevious() {
        t.process(two(0.3))
        XCTAssertEqual(t.process(two(0.45)), [.swipe(next: false)])
    }

    func testOneSwipePerGesture() {
        t.process(two(0.7))
        XCTAssertEqual(t.process(two(0.5)), [.swipe(next: true)])
        XCTAssertEqual(t.process(two(0.2)), [], "keeps going: still one swipe")
        t.process([])
        t.process(two(0.7))
        XCTAssertEqual(t.process(two(0.5)), [.swipe(next: true)], "a new gesture can swipe again")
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
        XCTAssertEqual(e.count, 2, "both sliders still move")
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
        XCTAssertEqual(t.process([TouchSample(id: 3, x: 0.1, y: 0.5, state: 4)]).count, 1, "new fingers work")
    }
}

final class DeviceCardTests: XCTestCase {
    let earpods = AudioDeviceInfo(id: 95, uid: "ep", name: "EarPods Microphone")
    let macbook = AudioDeviceInfo(id: 81, uid: "BuiltInMicrophoneDevice", name: "MacBook Pro Microphone")

    func testMurmurOnItsOwnMic() {
        let murmur = MurmurStatus(state: .listening, microphoneName: "", microphoneUID: "ep", microphoneSetting: "auto")
        let cards = deviceCards(mic: MicTarget(device: earpods, source: .murmur), murmur: murmur, systemInput: macbook)
        XCTAssertEqual(cards, [
            DeviceCard(title: "Mic slider controls", value: "EarPods Microphone", badge: "listening",
                       note: "Murmur's mic · Murmur setting: Automatic"),
            DeviceCard(title: "System input", value: "MacBook Pro Microphone",
                       note: "Switching it won't move Murmur off EarPods"),
        ])
    }

    func testMurmurFollowingSystemInput() {
        let murmur = MurmurStatus(state: .idle, microphoneName: "", microphoneUID: "BuiltInMicrophoneDevice",
                                  microphoneSetting: "system")
        let cards = deviceCards(mic: MicTarget(device: macbook, source: .murmur), murmur: murmur, systemInput: macbook)
        XCTAssertNil(cards[0].badge)
        XCTAssertEqual(cards[0].note, "Murmur's mic · Murmur setting: System default")
        XCTAssertEqual(cards[1].note, "Murmur follows this one")
    }

    func testWithoutMurmur() {
        let cards = deviceCards(mic: MicTarget(device: macbook, source: .systemDefault), murmur: nil, systemInput: macbook)
        XCTAssertEqual(cards[0].note, "System input · Murmur isn't running")
        XCTAssertNil(cards[1].note)
    }

    func testSettingNames() {
        XCTAssertEqual(["auto", "builtin", "system", "Some-UID"].map(murmurSettingName),
                       ["Automatic", "Built-in", "System default", "a chosen mic"])
    }

    func testSwitchPreview() {
        XCTAssertEqual(switchPreview(current: "MacBook Pro Microphone", next: "Ipone (13) Microphone"), "MacBook → Ipone (13)")
        XCTAssertEqual(switchPreview(current: nil, next: "EarPods"), "→ EarPods")
        XCTAssertEqual(switchPreview(current: "EarPods", next: "EarPods"), "→ EarPods")
        XCTAssertNil(switchPreview(current: "EarPods", next: nil))
    }
}
