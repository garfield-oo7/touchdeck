import XCTest
@testable import TouchDeckCore

final class AudioDevicesTests: XCTestCase {
    func testDefaultSensitivity() {
        XCTAssertEqual(defaultMicSensitivity, 0.52)
    }

    // MARK: Which devices switching steps through

    func testSkipsIPhoneVirtualAndAggregateDevices() {
        let c = DeviceSwitching.code
        XCTAssertEqual(c("ccwd"), 0x6363_7764)
        XCTAssertFalse(DeviceSwitching.isSwitchable(transport: c("ccwd")), "iPhone mic over cable/Continuity")
        XCTAssertFalse(DeviceSwitching.isSwitchable(transport: c("ccwl")), "iPhone mic, wireless")
        XCTAssertFalse(DeviceSwitching.isSwitchable(transport: c("virt")))
        XCTAssertFalse(DeviceSwitching.isSwitchable(transport: c("grup")))
        XCTAssertTrue(DeviceSwitching.isSwitchable(transport: c("usb ")), "EarPods")
        XCTAssertTrue(DeviceSwitching.isSwitchable(transport: c("bltn")), "MacBook mic and speakers")
        XCTAssertTrue(DeviceSwitching.isSwitchable(transport: c("blue")), "AirPods")
        XCTAssertTrue(DeviceSwitching.isSwitchable(transport: 0), "unknown transport isn't skipped")
    }
}
