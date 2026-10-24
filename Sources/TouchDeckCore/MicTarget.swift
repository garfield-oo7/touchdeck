/// What Murmur (the dictation app) reports about the microphone it records from.
/// It arrives as the userInfo of the distributed notification
/// "io.github.garfield-oo7.Murmur.status"; every value is a string.
public struct MurmurStatus: Equatable {
    public enum State: String {
        case idle, listening, transcribing
    }

    /// nil for a state this version doesn't know.
    public var state: State?
    public var microphoneName: String
    /// CoreAudio device UID (kAudioDevicePropertyDeviceUID). Empty if Murmur has no mic.
    public var microphoneUID: String
    /// "auto", "builtin", "system", or a device UID.
    public var microphoneSetting: String
    public var version: String

    public init(state: State?, microphoneName: String, microphoneUID: String,
                microphoneSetting: String, version: String = "1") {
        self.state = state
        self.microphoneName = microphoneName
        self.microphoneUID = microphoneUID
        self.microphoneSetting = microphoneSetting
        self.version = version
    }

    /// Parses a notification's userInfo. Nil if the microphone fields are missing or
    /// aren't strings. Unknown extra keys are ignored, so later versions that only add
    /// fields still work.
    public init?(userInfo: [AnyHashable: Any]?) {
        guard let info = userInfo,
              let uid = info["microphoneUID"] as? String,
              let setting = info["microphoneSetting"] as? String else { return nil }
        self.init(state: (info["state"] as? String).flatMap(State.init(rawValue:)),
                  microphoneName: info["microphoneName"] as? String ?? "",
                  microphoneUID: uid,
                  microphoneSetting: setting,
                  version: info["version"] as? String ?? "")
    }

    /// Murmur records from the system default input, so switching that switches Murmur too.
    public var followsSystemInput: Bool { microphoneSetting == "system" }
    public var isListening: Bool { state == .listening }
}

/// An input device as CoreAudio lists it.
public struct AudioDeviceInfo: Equatable {
    public var id: UInt32
    public var uid: String
    public var name: String

    public init(id: UInt32, uid: String, name: String) {
        self.id = id; self.uid = uid; self.name = name
    }
}

/// Which device the mic slider controls, and why.
public struct MicTarget: Equatable {
    public enum Source: Equatable {
        /// The mic Murmur reported (matched by UID).
        case murmur
        /// The system default input: Murmur isn't running, hasn't answered, has no mic,
        /// or reported a device CoreAudio doesn't list.
        case systemDefault
    }

    public var device: AudioDeviceInfo?
    public var source: Source

    public init(device: AudioDeviceInfo?, source: Source) {
        self.device = device; self.source = source
    }

    /// Murmur's mic if it's known and present, else the system default input.
    public static func resolve(murmur: MurmurStatus?, inputs: [AudioDeviceInfo],
                               systemDefault: AudioDeviceInfo?) -> MicTarget {
        if let uid = murmur?.microphoneUID, !uid.isEmpty,
           let device = inputs.first(where: { $0.uid == uid }) {
            return MicTarget(device: device, source: .murmur)
        }
        return MicTarget(device: systemDefault, source: .systemDefault)
    }

    /// After the system input was switched to `newSystemInput`: a note to show when the
    /// slider stays on Murmur's own mic, or nil when nothing needs explaining (Murmur
    /// follows the system input, or the slider already is the system input).
    public func noteAfterSwitchingSystemInput(murmur: MurmurStatus?, to newSystemInput: AudioDeviceInfo?) -> String? {
        guard source == .murmur, let device, let murmur, !murmur.followsSystemInput else { return nil }
        let system = newSystemInput.map { shortDeviceName($0.name) } ?? "none"
        return "System mic: \(system) · Murmur stays on \(shortDeviceName(device.name))"
    }
}

/// Mic sensitivity (input volume) TouchDeck uses wherever it needs a default or reset
/// value. TouchDeck never writes it on its own; only a drag or an explicit reset does.
public let defaultMicSensitivity = 0.52

/// Which devices "Switch mic" / "Switch speakers" (and the device zones under the
/// sliders) step through. The menu still lists every device.
public enum DeviceSwitching {
    /// Four-char CoreAudio transport codes (kAudioDeviceTransportType…).
    public static func code(_ s: String) -> UInt32 {
        s.utf8.reduce(0) { $0 << 8 | UInt32($1) }
    }

    /// Skipped: virtual and aggregate devices (Zoom, Teams, loopback tools) and iPhone
    /// Continuity mics, which you rarely mean to switch to by accident.
    public static let skippedTransports = Set(["virt", "grup", "ccwd", "ccwl"].map(code))

    public static func isSwitchable(transport: UInt32) -> Bool {
        !skippedTransports.contains(transport)
    }
}
