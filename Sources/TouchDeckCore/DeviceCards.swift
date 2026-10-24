/// One info card on the Controls screen.
public struct DeviceCard: Equatable {
    public var title: String
    public var value: String
    /// Small red pill after the value (e.g. "listening").
    public var badge: String?
    public var note: String?

    public init(title: String, value: String, badge: String? = nil, note: String? = nil) {
        self.title = title; self.value = value; self.badge = badge; self.note = note
    }
}

/// What the Controls screen says about the mic slider and the system input.
public func deviceCards(mic: MicTarget, murmur: MurmurStatus?, systemInput: AudioDeviceInfo?) -> [DeviceCard] {
    let micCard: DeviceCard
    if mic.source == .murmur, let murmur {
        micCard = DeviceCard(title: "Mic slider controls", value: mic.device?.name ?? "No mic",
                             badge: murmur.isListening ? "listening" : nil,
                             note: "Murmur's mic · Murmur setting: \(murmurSettingName(murmur.microphoneSetting))")
    } else {
        micCard = DeviceCard(title: "Mic slider controls", value: mic.device?.name ?? "No mic",
                             note: murmur == nil ? "System input · Murmur isn't running" : "System input")
    }

    var systemNote: String?
    if mic.source == .murmur, let murmur, let device = mic.device {
        systemNote = murmur.followsSystemInput ? "Murmur follows this one"
            : "Switching it won't move Murmur off \(shortDeviceName(device.name))"
    }
    let systemCard = DeviceCard(title: "System input", value: systemInput?.name ?? "None", note: systemNote)
    return [micCard, systemCard]
}

/// Murmur's `microphoneSetting` in words.
public func murmurSettingName(_ setting: String) -> String {
    switch setting {
    case "auto": return "Automatic"
    case "builtin": return "Built-in"
    case "system": return "System default"
    default: return "a chosen mic"
    }
}

/// "current → next" for the Switch mic / Switch speakers buttons.
public func switchPreview(current: String?, next: String?) -> String? {
    guard let next else { return nil }
    guard let current, current != next else { return "→ \(shortDeviceName(next))" }
    return "\(shortDeviceName(current)) → \(shortDeviceName(next))"
}
