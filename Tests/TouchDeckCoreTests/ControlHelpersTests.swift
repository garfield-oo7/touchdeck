import XCTest
@testable import TouchDeckCore

final class ControlHelpersTests: XCTestCase {
    func testNextItemWraps() {
        XCTAssertEqual(nextItem(after: 1, in: [1, 2, 3]), 2)
        XCTAssertEqual(nextItem(after: 3, in: [1, 2, 3]), 1)
        XCTAssertEqual(nextItem(after: 9, in: [1, 2, 3]), 1, "unknown current → first")
        XCTAssertEqual(nextItem(after: nil, in: [1, 2]), 1)
        XCTAssertNil(nextItem(after: 1, in: [Int]()))
        XCTAssertEqual(nextItem(after: 1, in: [1]), 1)
    }

    func testShortDeviceNames() {
        XCTAssertEqual(shortDeviceName("Garfield's AirPods Pro"), "AirPods Pro")
        XCTAssertEqual(shortDeviceName("AirPods"), "AirPods")
        XCTAssertEqual(shortDeviceName("MacBook Pro Microphone"), "MacBook")
        XCTAssertEqual(shortDeviceName("MacBook Air Speakers"), "MacBook")
        XCTAssertEqual(shortDeviceName("EarPods Microphone"), "EarPods")
        XCTAssertEqual(shortDeviceName("Ipone (13) Microphone"), "Ipone (13)")
        XCTAssertEqual(shortDeviceName("Microphone"), "Microphone")
    }

    func testControlDefaultsHaveNoButton() {
        final class Plain: Control {
            let name = "x", icon = "x"
            func get() -> Double? { nil }
            func set(_ value: Double) {}
        }
        let c: Control = Plain()
        XCTAssertFalse(c.canMute)
        XCTAssertNil(c.toggleMute())
        XCTAssertNil(c.detail)
    }
}
