import XCTest
@testable import TouchDeckCore

final class TriggerKeyTests: XCTestCase {
    // macOS virtual key codes.
    let leftOption: UInt16 = 0x3A, rightOption: UInt16 = 0x3D
    let leftCommand: UInt16 = 0x37, rightCommand: UInt16 = 0x36
    let control: UInt16 = 0x3B, shift: UInt16 = 0x38, fn: UInt16 = 0x3F
    let keyE: UInt16 = 0x0E

    var keys = ModifierKeys()

    func change(_ code: UInt16, _ mods: KeyModifiers, _ trigger: TriggerKey) -> (Bool, Bool) {
        keys.flagsChanged(keyCode: code, modifiers: mods)
        let r = keys.read(trigger)
        return (r.trigger, r.others)
    }

    func testSavedChoiceFallsBackToControl() {
        XCTAssertEqual(TriggerKey(stored: nil), .control)
        XCTAssertEqual(TriggerKey(stored: "capsLock"), .control)
        XCTAssertEqual(TriggerKey(stored: "rightOption"), .rightOption)
    }

    func testControlHintIsUnchanged() {
        XCTAssertEqual(TriggerKey.control.closeHint, "Tap ⌃ or Esc to close")
    }

    func testOnlyFnNeedsASetupNote() {
        XCTAssertNotNil(TriggerKey.fn.setupNote)
        XCTAssertNil(TriggerKey.control.setupNote)
    }

    func testControlTriggerMatchesTheOldMapping() {
        // Before trigger keys: control = Control flag; others = Shift, Option, Command or Fn.
        let all: [KeyModifiers] = [.control, .shift, .option, .command, .fn]
        for bits in 0..<32 {
            var mods: KeyModifiers = []
            for (i, m) in all.enumerated() where bits & (1 << i) != 0 { mods.insert(m) }
            var k = ModifierKeys()
            k.resync(modifiers: mods, heldKeyCodes: [])
            let r = k.read(.control)
            XCTAssertEqual(r.trigger, mods.contains(.control), "\(bits)")
            XCTAssertEqual(r.others, !mods.isDisjoint(with: [.shift, .option, .command, .fn]), "\(bits)")
        }
    }

    func testEitherOptionIsTheOptionTrigger() {
        XCTAssertTrue(change(leftOption, [.option], .option) == (true, false))
        XCTAssertTrue(change(leftOption, [], .option) == (false, false))
        XCTAssertTrue(change(rightOption, [.option], .option) == (true, false))
        XCTAssertTrue(change(control, [.option, .control], .option) == (true, true))
    }

    func testLeftOptionCountsAsOthersForRightOption() {
        XCTAssertTrue(change(leftOption, [.option], .rightOption) == (false, true))
        XCTAssertTrue(change(leftOption, [], .rightOption) == (false, false))
    }

    func testLeftThenRightOptionReleasedInEitherOrder() {
        XCTAssertTrue(change(leftOption, [.option], .rightOption) == (false, true))
        XCTAssertTrue(change(rightOption, [.option], .rightOption) == (true, true))
        XCTAssertTrue(change(leftOption, [.option], .rightOption) == (true, false), "left up, right still down")
        XCTAssertTrue(change(rightOption, [], .rightOption) == (false, false))

        XCTAssertTrue(change(leftOption, [.option], .rightOption) == (false, true))
        XCTAssertTrue(change(rightOption, [.option], .rightOption) == (true, true))
        XCTAssertTrue(change(rightOption, [.option], .rightOption) == (false, true), "right up, left still down")
        XCTAssertTrue(change(leftOption, [], .rightOption) == (false, false))
    }

    func testRightThenLeftOptionReleasedInEitherOrder() {
        XCTAssertTrue(change(rightOption, [.option], .rightOption) == (true, false))
        XCTAssertTrue(change(leftOption, [.option], .rightOption) == (true, true))
        XCTAssertTrue(change(rightOption, [.option], .rightOption) == (false, true))
        XCTAssertTrue(change(leftOption, [], .rightOption) == (false, false))

        XCTAssertTrue(change(rightOption, [.option], .rightOption) == (true, false))
        XCTAssertTrue(change(leftOption, [.option], .rightOption) == (true, true))
        XCTAssertTrue(change(leftOption, [.option], .rightOption) == (true, false))
        XCTAssertTrue(change(rightOption, [], .rightOption) == (false, false))
    }

    func testLeftCommandCountsAsOthersForRightCommand() {
        XCTAssertTrue(change(rightCommand, [.command], .rightCommand) == (true, false))
        XCTAssertTrue(change(leftCommand, [.command], .rightCommand) == (true, true))
        XCTAssertTrue(change(rightCommand, [.command], .rightCommand) == (false, true))
        XCTAssertTrue(change(leftCommand, [], .rightCommand) == (false, false))
    }

    func testAClearFlagForgetsAMissedRelease() {
        XCTAssertTrue(change(rightOption, [.option], .rightOption) == (true, false))
        // Right Option's release was missed; the next change shows Option up.
        XCTAssertTrue(change(shift, [.shift], .rightOption) == (false, true))
        XCTAssertTrue(change(shift, [], .rightOption) == (false, false))
        XCTAssertTrue(change(rightOption, [.option], .rightOption) == (true, false), "the next press still counts")
    }

    func testOptionWithNoSideSeenIsNotTheRightTrigger() {
        keys.resync(modifiers: [.option], heldKeyCodes: [])
        XCTAssertTrue(keys.read(.rightOption) == (false, true))
        XCTAssertTrue(keys.read(.option) == (true, false))
    }

    func testResyncPicksUpTheHeldSide() {
        keys.resync(modifiers: [.option], heldKeyCodes: [rightOption])
        XCTAssertTrue(keys.read(.rightOption) == (true, false))
        keys.resync(modifiers: [], heldKeyCodes: [rightOption])
        XCTAssertTrue(keys.read(.rightOption) == (false, false), "no Option flag, so nothing is held")
    }

    func testControlCountsAsOthersForFn() {
        XCTAssertTrue(change(fn, [.fn], .fn) == (true, false))
        XCTAssertTrue(change(control, [.fn, .control], .fn) == (true, true))
        XCTAssertTrue(change(control, [.fn], .fn) == (true, false))
    }
}

/// The tracker and the typing guard together, as the app runs them.
final class TriggerKeyGuardTests: XCTestCase {
    var keys = ModifierKeys()
    var g = TypingGuard(holdDelay: 0.2, tapToToggle: true)

    @discardableResult
    func change(_ code: UInt16, _ mods: KeyModifiers, _ trigger: TriggerKey, at t: TimeInterval) -> TypingGuard.Output {
        keys.flagsChanged(keyCode: code, modifiers: mods)
        let r = keys.read(trigger)
        return g.handle(.flags(trigger: r.trigger, others: r.others), at: t)
    }

    func testOptionTapOpensTheDeck() {
        change(0x3A, [.option], .option, at: 1.0)
        XCTAssertEqual(change(0x3A, [], .option, at: 1.1).effect, .show)
        XCTAssertTrue(g.isLatched)
    }

    func testOptionShortcutNeverOpensTheDeck() {
        change(0x3A, [.option], .option, at: 1.0)
        XCTAssertFalse(g.handle(.keyDown, at: 1.05).swallow, "Option-e reaches the app")
        XCTAssertEqual(g.handle(.timer(blocked: false), at: 1.2).effect, .none)
        XCTAssertEqual(change(0x3A, [], .option, at: 1.3).effect, .none)
        XCTAssertFalse(g.isShowing)
    }

    func testLeftOptionTapDoesNotOpenARightOptionDeck() {
        change(0x3A, [.option], .rightOption, at: 1.0)
        XCTAssertEqual(change(0x3A, [], .rightOption, at: 1.1).effect, .none)
        change(0x3D, [.option], .rightOption, at: 2.0)
        XCTAssertEqual(change(0x3D, [], .rightOption, at: 2.1).effect, .show)
    }
}
