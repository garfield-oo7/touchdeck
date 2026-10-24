import os

/// Unified logging. Watch live with:
///     log stream --info --predicate 'subsystem == "com.garfield.touchdeck"'
enum Log {
    static let subsystem = "com.garfield.touchdeck"
    static let app = Logger(subsystem: subsystem, category: "app")
    static let tap = Logger(subsystem: subsystem, category: "tap")
    static let touch = Logger(subsystem: subsystem, category: "touch")
    static let audio = Logger(subsystem: subsystem, category: "audio")
}
