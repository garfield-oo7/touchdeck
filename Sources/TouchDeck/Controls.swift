import CoreGraphics
import CTouch
import TouchDeckCore

/// Brightness of the built-in display (falls back to the main display).
final class BrightnessControl: Control {
    let name = "Brightness"
    let icon = "sun.max.fill"

    private var display: CGDirectDisplayID {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        if CGGetOnlineDisplayList(UInt32(ids.count), &ids, &count) == .success,
           let builtin = ids.prefix(Int(count)).first(where: { CGDisplayIsBuiltin($0) != 0 }) {
            return builtin
        }
        return CGMainDisplayID()
    }

    func get() -> Double? {
        var b: Float = 0
        return DisplayServicesGetBrightness(display, &b) == 0 ? Double(b) : nil
    }

    func set(_ value: Double) {
        _ = DisplayServicesSetBrightness(display, Float(value))
    }
}

/// Virtual main volume of the default output device, or the input gain of the default
/// input device (mic sensitivity).
final class AudioVolumeControl: Control {
    let name: String
    let icon: String
    private let input: Bool

    init(input: Bool) {
        self.input = input
        name = input ? "Mic" : "Volume"
        icon = input ? "mic.fill" : "speaker.wave.2.fill"
    }

    func get() -> Double? {
        var v: Float = 0
        return td_audio_get_volume(input, &v) ? Double(v) : nil
    }

    func set(_ value: Double) {
        _ = td_audio_set_volume(input, Float(value))
    }
}
