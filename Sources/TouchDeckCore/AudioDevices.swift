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
