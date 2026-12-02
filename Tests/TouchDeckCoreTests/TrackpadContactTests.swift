import XCTest
@testable import TouchDeckCore

final class TrackpadContactTests: XCTestCase {
    var c = TrackpadContact()
    let grace = TrackpadContact.liftGrace

    func testUntouchedTrackpadLeavesTheMouseAlone() {
        XCTAssertFalse(c.isInUse(at: 10))
        XCTAssertFalse(c.takesPointerEvent(momentumScroll: false, at: 10))
    }

    func testFingerOnTrackpadTakesThePointer() {
        c.frame(device: 0, fingers: 1, at: 1.0)
        XCTAssertTrue(c.takesPointerEvent(momentumScroll: false, at: 1.0))
    }

    func testRestingFingerKeepsThePointerWhenFramesPause() {
        c.frame(device: 0, fingers: 2, at: 1.0)
        XCTAssertTrue(c.isInUse(at: 30), "no new frame, the finger is still down")
    }

    func testTapToClickAfterLiftIsStillTaken() {
        c.frame(device: 0, fingers: 1, at: 1.0)
        c.frame(device: 0, fingers: 0, at: 1.05)
        XCTAssertTrue(c.takesPointerEvent(momentumScroll: false, at: 1.05 + grace / 2))
    }

    func testGraceCountsFromTheLiftNotTheLastMovement() {
        c.frame(device: 0, fingers: 1, at: 1.0)
        c.frame(device: 0, fingers: 0, at: 20.0)
        XCTAssertTrue(c.isInUse(at: 20.0 + grace / 2))
    }

    func testMouseWorksOnceTheGraceAfterLiftIsOver() {
        c.frame(device: 0, fingers: 1, at: 1.0)
        c.frame(device: 0, fingers: 0, at: 1.05)
        XCTAssertFalse(c.takesPointerEvent(momentumScroll: false, at: 1.05 + grace + 0.01))
    }

    func testMomentumFromAFlickIsTakenAfterTheGrace() {
        c.frame(device: 0, fingers: 2, at: 1.0)
        c.frame(device: 0, fingers: 0, at: 1.05)
        XCTAssertTrue(c.takesPointerEvent(momentumScroll: true, at: 2.5))
    }

    func testFingerOnOneDeviceIsNotLiftedByAnotherDevicesFrame() {
        c.frame(device: 0, fingers: 1, at: 1.0)
        c.frame(device: 1, fingers: 0, at: 5.0)
        XCTAssertTrue(c.isInUse(at: 5.0))
        c.frame(device: 0, fingers: 0, at: 6.0)
        XCTAssertFalse(c.isInUse(at: 6.0 + grace))
    }
}
