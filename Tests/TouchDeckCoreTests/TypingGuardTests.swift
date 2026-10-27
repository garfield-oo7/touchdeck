import XCTest
@testable import TouchDeckCore

final class TypingGuardTests: XCTestCase {
    var g = TypingGuard(holdDelay: 0.2)

    @discardableResult
    func send(_ i: TypingGuard.Input, _ t: TimeInterval) -> TypingGuard.Output { g.handle(i, at: t) }
    let ctrlDown = TypingGuard.Input.flags(control: true, others: false)
    let allUp = TypingGuard.Input.flags(control: false, others: false)

    func testHoldControlAloneShows() {
        XCTAssertEqual(send(ctrlDown, 1.0).effect, .scheduleTimer(at: 1.2))
        XCTAssertEqual(g.state, .armed(since: 1.0))
        XCTAssertEqual(send(.timer(blocked: false), 1.2).effect, .show)
        XCTAssertEqual(g.state, .active)
        XCTAssertEqual(send(allUp, 2.0).effect, .hide)
        XCTAssertEqual(g.state, .idle)
    }

    func testQuickTapNeverShows() {
        send(ctrlDown, 1.0)
        XCTAssertEqual(send(allUp, 1.1).effect, .none)
        XCTAssertEqual(send(.timer(blocked: false), 1.2).effect, .none, "timer after release does nothing")
        XCTAssertEqual(g.state, .idle)
    }

    func testCtrlShortcutBeforeDelayCancelsAndPasses() {
        send(ctrlDown, 1.0)
        let out = send(.keyDown, 1.05)          // Ctrl-C
        XCTAssertFalse(out.swallow)
        XCTAssertEqual(out.effect, .none)
        XCTAssertEqual(g.state, .suppressed)
        XCTAssertEqual(send(.timer(blocked: false), 1.2).effect, .none)
        XCTAssertEqual(send(allUp, 1.3).effect, .none)
        XCTAssertEqual(g.state, .idle)
    }

    func testSlowCtrlShortcutAfterDelayDismisses() {
        send(ctrlDown, 1.0)
        send(.timer(blocked: false), 1.2)
        let out = send(.keyDown, 1.5)           // Ctrl held a while, then A
        XCTAssertFalse(out.swallow, "key goes through as Ctrl-A")
        XCTAssertEqual(out.effect, .hide)
        XCTAssertEqual(g.state, .suppressed)
        XCTAssertEqual(send(.keyDown, 1.6).effect, .none, "repeat keys while suppressed")
        XCTAssertEqual(send(allUp, 2.0).effect, .none, "already hidden")
    }

    func testDoesNotRearmUntilControlReleased() {
        send(ctrlDown, 1.0)
        send(.keyDown, 1.05)
        send(ctrlDown, 1.5)                     // e.g. the other Control key changes flags
        XCTAssertEqual(g.state, .suppressed)
        XCTAssertEqual(send(.timer(blocked: false), 2.0).effect, .none)
    }

    func testControlWithOtherModifiersIsIgnored() {
        XCTAssertEqual(send(.flags(control: true, others: true), 1.0).effect, .none)
        XCTAssertEqual(g.state, .suppressed)
        // Releasing Shift but keeping Control does not arm.
        XCTAssertEqual(send(ctrlDown, 1.1).effect, .none)
        XCTAssertEqual(send(.timer(blocked: false), 1.5).effect, .none)
    }

    func testOtherModifierPressedWhileArmedCancels() {
        send(ctrlDown, 1.0)
        send(.flags(control: true, others: true), 1.1)
        XCTAssertEqual(send(.timer(blocked: false), 1.2).effect, .none)
    }

    func testOtherModifierPressedWhileActiveHides() {
        send(ctrlDown, 1.0)
        send(.timer(blocked: false), 1.2)
        XCTAssertEqual(send(.flags(control: true, others: true), 1.5).effect, .hide)
        XCTAssertEqual(g.state, .suppressed)
    }

    func testShiftHeldThenControlDoesNotArm() {
        send(.flags(control: false, others: true), 1.0)
        XCTAssertEqual(g.state, .idle)
        XCTAssertEqual(send(.flags(control: true, others: true), 1.1).effect, .none)
        XCTAssertEqual(g.state, .suppressed)
    }

    func testCtrlClickBeforeDelayCancelsAndPasses() {
        send(ctrlDown, 1.0)
        let out = send(.mouseButtonOrScroll, 1.1)
        XCTAssertFalse(out.swallow)
        XCTAssertEqual(g.state, .suppressed)
    }

    func testMouseMoveWhileArmedDoesNotCancel() {
        send(ctrlDown, 1.0)
        XCTAssertFalse(send(.mouseMove, 1.1).swallow)
        XCTAssertEqual(send(.timer(blocked: false), 1.2).effect, .show)
    }

    func testMouseIsSwallowedOnlyWhileActive() {
        XCTAssertFalse(send(.mouseMove, 0.5).swallow)
        XCTAssertFalse(send(.mouseButtonOrScroll, 0.5).swallow)
        send(ctrlDown, 1.0)
        send(.timer(blocked: false), 1.2)
        XCTAssertTrue(send(.mouseMove, 1.3).swallow)
        XCTAssertTrue(send(.mouseButtonOrScroll, 1.3).swallow)
        XCTAssertEqual(g.state, .active, "clicks on the deck do not dismiss it")
        send(allUp, 1.5)
        XCTAssertFalse(send(.mouseMove, 1.6).swallow)
        XCTAssertFalse(send(.mouseButtonOrScroll, 1.6).swallow)
    }

    func testStaleTimerFromEarlierHoldIsIgnored() {
        send(ctrlDown, 1.0)                     // timer A for 1.2
        send(allUp, 1.05)
        send(ctrlDown, 1.1)                     // timer B for 1.3
        XCTAssertEqual(send(.timer(blocked: false), 1.2).effect, .none, "timer A is stale")
        XCTAssertEqual(g.state, .armed(since: 1.1))
        XCTAssertEqual(send(.timer(blocked: false), 1.3).effect, .show)
    }

    func testBlockedTimerSuppresses() {
        send(ctrlDown, 1.0)
        XCTAssertEqual(send(.timer(blocked: true), 1.2).effect, .none)
        XCTAssertEqual(g.state, .suppressed)
    }

    func testResyncAfterMissedControlUpHides() {
        send(ctrlDown, 1.0)
        send(.timer(blocked: false), 1.2)
        XCTAssertEqual(send(.resync(control: false, others: false), 5.0).effect, .hide)
        XCTAssertEqual(g.state, .idle)
    }

    func testFlagsEventsAreNeverSwallowed() {
        XCTAssertFalse(send(ctrlDown, 1.0).swallow)
        send(.timer(blocked: false), 1.2)
        XCTAssertFalse(send(allUp, 1.5).swallow)
    }

    // MARK: Tap to toggle

    func toggling() { g = TypingGuard(holdDelay: 0.2, tapToToggle: true) }

    func testTapOpensAndNextTapCloses() {
        toggling()
        send(ctrlDown, 1.0)
        XCTAssertEqual(send(allUp, 1.1).effect, .show)
        XCTAssertEqual(g.state, .latched)
        XCTAssertTrue(g.isShowing)
        XCTAssertEqual(send(.timer(blocked: false), 1.2).effect, .none, "stale hold timer")
        XCTAssertTrue(send(.mouseMove, 2.0).swallow)
        XCTAssertTrue(send(.mouseButtonOrScroll, 2.0).swallow)
        XCTAssertEqual(send(ctrlDown, 3.0).effect, .none, "still showing while Control is down")
        XCTAssertEqual(g.state, .closing)
        XCTAssertEqual(send(allUp, 3.1).effect, .hide)
        XCTAssertEqual(g.state, .idle)
    }

    func testTapIsOffByDefault() {
        send(ctrlDown, 1.0)
        XCTAssertEqual(send(allUp, 1.1).effect, .none)
        XCTAssertEqual(g.state, .idle)
    }

    func testHoldStillWorksWithToggleOn() {
        toggling()
        send(ctrlDown, 1.0)
        XCTAssertEqual(send(.timer(blocked: false), 1.2).effect, .show)
        XCTAssertEqual(send(allUp, 2.0).effect, .hide, "a hold is momentary, not a toggle")
    }

    func testCtrlShortcutIsNotATap() {
        toggling()
        send(ctrlDown, 1.0)
        send(.keyDown, 1.05)                    // Ctrl-C
        XCTAssertEqual(send(allUp, 1.1).effect, .none)
        XCTAssertEqual(g.state, .idle)
    }

    func testCtrlClickIsNotATap() {
        toggling()
        send(ctrlDown, 1.0)
        send(.mouseButtonOrScroll, 1.05)
        XCTAssertEqual(send(allUp, 1.1).effect, .none)
    }

    func testCtrlWithShiftIsNotATap() {
        toggling()
        send(.flags(control: true, others: true), 1.0)
        XCTAssertEqual(send(allUp, 1.1).effect, .none)
        send(ctrlDown, 2.0)
        send(.flags(control: true, others: true), 2.05)
        XCTAssertEqual(send(.flags(control: false, others: true), 2.1).effect, .none)
    }

    func testTapIsIgnoredWithSecureInput() {
        toggling()
        g.secureInput = true
        send(ctrlDown, 1.0)
        XCTAssertEqual(send(allUp, 1.1).effect, .none)
        XCTAssertEqual(g.state, .idle)
    }

    func testKeysPassThroughAndKeepToggledDeckOpen() {
        toggling()
        send(ctrlDown, 1.0)
        send(allUp, 1.1)
        let out = send(.keyDown, 2.0)
        XCTAssertFalse(out.swallow, "the key still reaches the app")
        XCTAssertEqual(out.effect, .none)
        XCTAssertEqual(g.state, .latched)
        XCTAssertEqual(send(.flags(control: false, others: true), 2.1).effect, .none, "Command/Shift too")
        XCTAssertEqual(send(allUp, 2.2).effect, .none)
        XCTAssertEqual(g.state, .latched)
        send(ctrlDown, 3.0)
        XCTAssertEqual(send(allUp, 3.1).effect, .hide, "a Control tap still closes it")
    }

    func testCtrlShortcutWhileToggledClosesAndPasses() {
        toggling()
        send(ctrlDown, 1.0)
        send(allUp, 1.1)
        send(ctrlDown, 2.0)
        let out = send(.keyDown, 2.05)          // Ctrl-C with the deck open
        XCTAssertFalse(out.swallow)
        XCTAssertEqual(out.effect, .hide)
        XCTAssertEqual(g.state, .suppressed)
        XCTAssertEqual(send(allUp, 2.1).effect, .none, "release doesn't reopen it")
        XCTAssertEqual(g.state, .idle)
    }

    func testEscapeClosesToggledDeckAndIsSwallowed() {
        toggling()
        send(ctrlDown, 1.0)
        send(allUp, 1.1)
        let out = send(.escape, 2.0)
        XCTAssertTrue(out.swallow)
        XCTAssertEqual(out.effect, .hide)
        XCTAssertEqual(g.state, .idle)
        XCTAssertFalse(send(.escape, 3.0).swallow, "with the deck closed, Escape is just Escape")
    }

    func testEscapeClosesHeldDeck() {
        send(ctrlDown, 1.0)
        send(.timer(blocked: false), 1.2)
        let out = send(.escape, 1.5)
        XCTAssertTrue(out.swallow)
        XCTAssertEqual(out.effect, .hide)
        XCTAssertEqual(send(allUp, 1.6).effect, .none, "release doesn't reopen it")
    }

    func testCtrlEscapeBeforeTheDeckShowsPassesThrough() {
        send(ctrlDown, 1.0)
        let out = send(.escape, 1.05)
        XCTAssertFalse(out.swallow)
        XCTAssertEqual(g.state, .suppressed)
    }

    func testResyncKeepsToggledDeckOpen() {
        toggling()
        send(ctrlDown, 1.0)
        send(allUp, 1.1)
        XCTAssertEqual(send(.resync(control: false, others: false), 5.0).effect, .none)
        XCTAssertEqual(g.state, .latched)
    }

    func testSlowReleaseAfterHoldDelayButBeforeTimerIsNotATap() {
        toggling()
        send(ctrlDown, 1.0)
        // Timer delivery is late; the release at 1.25 is past the hold delay.
        XCTAssertEqual(send(allUp, 1.25).effect, .none)
        XCTAssertEqual(g.state, .idle)
    }
}
