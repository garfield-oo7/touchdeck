/// "current → next" under the Switch mic / Switch speakers buttons.
public func switchPreview(current: String?, next: String?) -> String? {
    guard let next else { return nil }
    guard let current, current != next else { return "→ \(shortDeviceName(next))" }
    return "\(shortDeviceName(current)) → \(shortDeviceName(next))"
}
