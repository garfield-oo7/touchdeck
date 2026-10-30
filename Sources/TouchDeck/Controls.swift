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
    let uid: String
    /// CoreAudio transport code ('usb ', 'bltn', 'ccwd' for an iPhone mic, ...).
    let transport: UInt32

    var info: AudioDeviceInfo { AudioDeviceInfo(id: id, uid: uid, name: name) }

    /// Devices with streams in that direction. By default only the ones switching steps
    /// through (no virtual, aggregate or iPhone mics); `includeSkipped` lists them all.
    static func all(input: Bool, includeSkipped: Bool = false) -> [AudioDevice] {
        var ids = [UInt32](repeating: 0, count: 64)
        let n = Int(td_audio_list_devices(input, true, &ids, Int32(ids.count)))
        let devices = ids.prefix(min(n, ids.count)).map(make)
        return includeSkipped ? devices : devices.filter { DeviceSwitching.isSwitchable(transport: $0.transport) }
    }

    static func current(input: Bool) -> AudioDevice? {
        let id = td_audio_default_device(input)
        return id == 0 ? nil : make(id)
    }

    static func makeDefault(_ device: AudioDevice, input: Bool) -> Bool {
        td_audio_set_default_device(input, device.id)
    }

    static func volume(of id: UInt32, input: Bool) -> Double? {
        var v: Float = 0
        return td_audio_get_device_volume(id, input, &v) ? Double(v) : nil
    }

    @discardableResult
    static func setVolume(_ value: Double, of id: UInt32, input: Bool) -> Bool {
        td_audio_set_device_volume(id, input, Float(value))
    }

    /// Nil if the device has no mute.
    static func isMuted(_ id: UInt32, input: Bool) -> Bool? {
        var m = false
        return td_audio_get_device_mute(id, input, &m) ? m : nil
    }

    static func setMuted(_ muted: Bool, of id: UInt32, input: Bool) -> Bool {
        td_audio_set_device_mute(id, input, muted)
    }

    private static func make(_ id: UInt32) -> AudioDevice {
        AudioDevice(id: id, name: name(of: id), uid: td_audio_copy_device_uid(id)?.takeRetainedValue() as String? ?? "",
                    transport: td_audio_device_transport(id))
    }

    private static func name(of id: UInt32) -> String {
        td_audio_copy_device_name(id)?.takeRetainedValue() as String? ?? "Device \(id)"
    }
}

/// Virtual main volume of the default output device. Tapping the icon switches to the
/// next output device.
final class OutputVolumeControl: Control {
    let name = "Volume"
    var icon: String { isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill" }

    var isMuted: Bool { AudioDevice.current(input: false).flatMap { AudioDevice.isMuted($0.id, input: false) } ?? false }

    /// Mutes or unmutes the default output; returns a note if it can't.
    func toggleMute() -> String? {
        flipMute(of: AudioDevice.current(input: false)?.info, input: false)
    }

    func get() -> Double? {
        AudioDevice.current(input: false).flatMap { AudioDevice.volume(of: $0.id, input: false) }
    }

    func set(_ value: Double) {
        if let d = AudioDevice.current(input: false) { AudioDevice.setVolume(value, of: d.id, input: false) }
    }

    var detail: String? { AudioDevice.current(input: false).map { shortDeviceName($0.name) } }

    var canCycle: Bool { AudioDevice.all(input: false).count > 1 }

    func cycle() -> String? {
        switchToNext(input: false)
        return nil
    }
}

/// Input volume (sensitivity) of the mic Murmur records from, or of the system default
/// input when Murmur isn't running. Tapping the icon switches the system input.
final class MicControl: Control {
    let name = "Mic"
    var icon: String { isMuted ? "mic.slash.fill" : "mic.fill" }
    private let murmur: MurmurLink
    /// Resolved once per change (deck shown, Murmur update, device switch) rather than on
    /// every slider write.
    private(set) var target = MicTarget(device: nil, source: .systemDefault)

    init(murmur: MurmurLink) {
        self.murmur = murmur
        refresh()
    }

    func refresh() {
        target = MicTarget.resolve(murmur: murmur.status,
                                   inputs: AudioDevice.all(input: true, includeSkipped: true).map(\.info),
                                   systemDefault: AudioDevice.current(input: true)?.info)
    }

    func get() -> Double? {
        target.device.flatMap { AudioDevice.volume(of: $0.id, input: true) }
    }

    func set(_ value: Double) {
        guard let d = target.device else { return }
        if !AudioDevice.setVolume(value, of: d.id, input: true) {
            Log.audio.error("could not set input volume of \(d.name, privacy: .public)")
        }
    }

    var detail: String? { target.device.map { shortDeviceName($0.name) } }

    var isLive: Bool { target.source == .murmur && murmur.status?.isListening == true }

    var isMuted: Bool { target.device.flatMap { AudioDevice.isMuted($0.id, input: true) } ?? false }

    /// Mutes or unmutes the slider's mic; returns a note if it can't.
    func toggleMute() -> String? {
        flipMute(of: target.device, input: true)
    }

    var canCycle: Bool { AudioDevice.all(input: true).count > 1 }

    func cycle() -> String? {
        let next = switchToNext(input: true)
        let note = target.noteAfterSwitchingSystemInput(murmur: murmur.status, to: next?.info)
        refresh()
        return note
    }
}

/// Flips the device's mute; returns a note for the deck if there's no device or it has no mute.
private func flipMute(of device: AudioDeviceInfo?, input: Bool) -> String? {
    guard let device else { return input ? "No mic" : "No speakers" }
    let muted = AudioDevice.isMuted(device.id, input: input) ?? false
    guard AudioDevice.setMuted(!muted, of: device.id, input: input) else {
        Log.audio.error("could not \(muted ? "unmute" : "mute", privacy: .public) \(device.name, privacy: .public)")
        return "\(shortDeviceName(device.name)) can't be muted"
    }
    return nil
}

/// Makes the next real device the system default; returns it.
@discardableResult
private func switchToNext(input: Bool) -> AudioDevice? {
    let devices = AudioDevice.all(input: input)
    guard let next = nextItem(after: AudioDevice.current(input: input), in: devices) else { return nil }
    if !AudioDevice.makeDefault(next, input: input) {
        Log.audio.error("could not switch \(input ? "input" : "output", privacy: .public) to \(next.name, privacy: .public)")
    }
    return next
}
