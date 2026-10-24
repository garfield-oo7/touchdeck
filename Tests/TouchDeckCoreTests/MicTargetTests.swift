import XCTest
@testable import TouchDeckCore

final class MicTargetTests: XCTestCase {
    let macbook = AudioDeviceInfo(id: 81, uid: "BuiltInMicrophoneDevice", name: "MacBook Pro Microphone")
    let earpods = AudioDeviceInfo(id: 95, uid: "AppleUSBAudioEngine:Apple, Inc.:EarPods:HHH5M7CDW7:2", name: "EarPods Microphone")
    let iphone = AudioDeviceInfo(id: 120, uid: "iPhoneMic-UID", name: "Ipone (13) Microphone")
    var inputs: [AudioDeviceInfo] { [iphone, earpods, macbook] }

    func status(uid: String, setting: String = "auto", state: String = "idle") -> MurmurStatus? {
        MurmurStatus(userInfo: ["state": state, "microphoneName": "x", "microphoneUID": uid,
                                "microphoneSetting": setting, "version": "1"])
    }

    // MARK: Parsing

    func testParsesMurmurUserInfo() {
        let s = MurmurStatus(userInfo: [
            "state": "listening", "microphoneName": "EarPods Microphone",
            "microphoneUID": earpods.uid, "microphoneSetting": "auto", "version": "1",
        ])
        XCTAssertEqual(s, MurmurStatus(state: .listening, microphoneName: "EarPods Microphone",
                                       microphoneUID: earpods.uid, microphoneSetting: "auto", version: "1"))
        XCTAssertTrue(s!.isListening)
        XCTAssertFalse(s!.followsSystemInput)
    }

    func testParsingToleratesUnknownStateAndExtraKeys() {
        let s = MurmurStatus(userInfo: ["state": "dreaming", "microphoneUID": "u", "microphoneSetting": "system",
                                        "version": "2", "somethingNew": "1"])
        XCTAssertNotNil(s)
        XCTAssertNil(s!.state)
        XCTAssertEqual(s!.microphoneName, "")
        XCTAssertTrue(s!.followsSystemInput)
    }

    func testParsingRejectsMissingOrWrongTypedFields() {
        XCTAssertNil(MurmurStatus(userInfo: nil))
        XCTAssertNil(MurmurStatus(userInfo: [:]))
        XCTAssertNil(MurmurStatus(userInfo: ["microphoneUID": "u"]))
        XCTAssertNil(MurmurStatus(userInfo: ["microphoneUID": 5, "microphoneSetting": "auto"]))
    }

    // MARK: Matching and fallback

    func testFollowsMurmursMicByUID() {
        let t = MicTarget.resolve(murmur: status(uid: earpods.uid), inputs: inputs, systemDefault: macbook)
        XCTAssertEqual(t, MicTarget(device: earpods, source: .murmur))
    }

    func testUIDMatchIsExactNotByName() {
        let lookalike = AudioDeviceInfo(id: 7, uid: earpods.uid + "-other", name: "EarPods Microphone")
        let t = MicTarget.resolve(murmur: status(uid: earpods.uid), inputs: [lookalike, macbook], systemDefault: macbook)
        XCTAssertEqual(t, MicTarget(device: macbook, source: .systemDefault))
    }

    func testNoMurmurFallsBackToSystemDefault() {
        XCTAssertEqual(MicTarget.resolve(murmur: nil, inputs: inputs, systemDefault: macbook),
                       MicTarget(device: macbook, source: .systemDefault))
    }

    func testMurmurWithoutMicFallsBack() {
        XCTAssertEqual(MicTarget.resolve(murmur: status(uid: ""), inputs: inputs, systemDefault: macbook),
                       MicTarget(device: macbook, source: .systemDefault))
    }

    func testMurmursMicUnpluggedFallsBack() {
        let t = MicTarget.resolve(murmur: status(uid: earpods.uid), inputs: [iphone, macbook], systemDefault: macbook)
        XCTAssertEqual(t, MicTarget(device: macbook, source: .systemDefault))
    }

    func testNoDevicesAtAll() {
        XCTAssertEqual(MicTarget.resolve(murmur: status(uid: earpods.uid), inputs: [], systemDefault: nil),
                       MicTarget(device: nil, source: .systemDefault))
    }

    func testMurmurOnSystemSettingStillMatchesItsReportedUID() {
        // With "system", Murmur reports the system input; following it is the same device.
        let t = MicTarget.resolve(murmur: status(uid: macbook.uid, setting: "system"), inputs: inputs, systemDefault: macbook)
        XCTAssertEqual(t, MicTarget(device: macbook, source: .murmur))
    }

    // MARK: Note after tapping the device zone

    func testNoteWhenMurmurKeepsItsOwnMic() {
        let murmur = status(uid: earpods.uid, setting: "auto")
        let t = MicTarget.resolve(murmur: murmur, inputs: inputs, systemDefault: macbook)
        XCTAssertEqual(t.noteAfterSwitchingSystemInput(murmur: murmur, to: iphone),
                       "System mic: Ipone (13) · Murmur stays on EarPods")
    }

    func testNoNoteWhenMurmurFollowsSystemInput() {
        let murmur = status(uid: macbook.uid, setting: "system")
        let t = MicTarget.resolve(murmur: murmur, inputs: inputs, systemDefault: macbook)
        XCTAssertNil(t.noteAfterSwitchingSystemInput(murmur: murmur, to: earpods))
    }

    func testNoNoteWithoutMurmur() {
        let t = MicTarget.resolve(murmur: nil, inputs: inputs, systemDefault: macbook)
        XCTAssertNil(t.noteAfterSwitchingSystemInput(murmur: nil, to: earpods))
    }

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
