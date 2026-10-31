/// One slider on the deck. Values are normalized to 0...1.
///
/// Implementations live in the app target (brightness, output volume, mic gain);
/// swapping the third slider for, say, trackpad tracking speed only needs a new
/// type conforming to this protocol.
public protocol Control: AnyObject {
    var name: String { get }
    /// SF Symbol name.
    var icon: String { get }
    /// Current value, or nil if it can't be read (no device, unsupported display, ...).
    func get() -> Double?
    func set(_ value: Double)

    /// Short status shown under the icon, such as the active audio device.
    var detail: String? { get }
    /// Whether the icon zone under the slider is a mute button.
    var canMute: Bool { get }
    /// Called when the icon zone is tapped: mutes or unmutes. Returns a short note to show
    /// on the deck, or nil.
    @discardableResult
    func toggleMute() -> String?
    /// Switches to the next device (the Switch buttons). Returns a short note to show on
    /// the deck, or nil.
    @discardableResult
    func cycle() -> String?
    /// Something is using this control right now (e.g. Murmur is recording from the
    /// mic); the deck tints the icon.
    var isLive: Bool { get }
}

public extension Control {
    var detail: String? { nil }
    var canMute: Bool { false }
    func toggleMute() -> String? { nil }
    func cycle() -> String? { nil }
    var isLive: Bool { false }
}

/// The item after `current` in `list`, wrapping around. If `current` isn't in the list,
/// the first item. Nil only for an empty list.
public func nextItem<T: Equatable>(after current: T?, in list: [T]) -> T? {
    guard !list.isEmpty else { return nil }
    guard let current, let i = list.firstIndex(of: current) else { return list[0] }
    return list[(i + 1) % list.count]
}

/// Shortens audio device names to fit under a slider:
/// "Garfield's AirPods Pro" → "AirPods Pro", "MacBook Pro Microphone" → "MacBook".
public func shortDeviceName(_ name: String) -> String {
    if let r = name.range(of: "AirPods") { return String(name[r.lowerBound...]) }
    if name.hasPrefix("MacBook") { return "MacBook" }
    var s = name
    for suffix in [" Microphone", " Speakers", " Speaker"] where s.hasSuffix(suffix) && s.count > suffix.count {
        s.removeLast(suffix.count)
    }
    return s
}
