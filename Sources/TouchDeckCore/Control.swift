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
}
