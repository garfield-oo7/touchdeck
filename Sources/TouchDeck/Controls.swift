import CoreGraphics
import Foundation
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

/// An audio device as listed by CoreAudio.
struct AudioDevice: Equatable {
    let id: UInt32
    let name: String

    static func all(input: Bool, includeVirtual: Bool = false) -> [AudioDevice] {
        var ids = [UInt32](repeating: 0, count: 64)
        let n = Int(td_audio_list_devices(input, includeVirtual, &ids, Int32(ids.count)))
        return ids.prefix(min(n, ids.count)).map { AudioDevice(id: $0, name: name(of: $0)) }
    }

    static func current(input: Bool) -> AudioDevice? {
        let id = td_audio_default_device(input)
        return id == 0 ? nil : AudioDevice(id: id, name: name(of: id))
    }

    static func makeDefault(_ device: AudioDevice, input: Bool) -> Bool {
        td_audio_set_default_device(input, device.id)
    }

    private static func name(of id: UInt32) -> String {
        td_audio_copy_device_name(id)?.takeRetainedValue() as String? ?? "Device \(id)"
    }
}

/// Virtual main volume of the default output device, or the input gain of the default
/// input device (mic sensitivity). Tapping the icon switches to the next device.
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

    var detail: String? { AudioDevice.current(input: input).map { shortDeviceName($0.name) } }

    var canCycle: Bool { AudioDevice.all(input: input).count > 1 }

    func cycle() {
        let devices = AudioDevice.all(input: input)
        guard let next = nextItem(after: AudioDevice.current(input: input), in: devices) else { return }
        if !AudioDevice.makeDefault(next, input: input) {
            Log.audio.error("could not switch \(self.input ? "input" : "output", privacy: .public) to \(next.name, privacy: .public)")
        }
    }
}
