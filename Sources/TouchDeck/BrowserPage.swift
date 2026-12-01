import AppKit
import ApplicationServices

/// Reads the address a browser window shows, for `@site` pads. Needs Accessibility.
enum BrowserPage {
    /// Bundle ids of the apps that can open https links.
    private static let browsers: Set<String> = Set(
        NSWorkspace.shared.urlsForApplications(toOpen: URL(string: "https://example.com")!)
            .compactMap { Bundle(url: $0)?.bundleIdentifier })

    /// The last address read in each browser, by process, with its window's title. A
    /// window with no address field to read (a video in fullscreen may hide it) and the
    /// same title is taken to show the same page.
    private static var lastRead: [pid_t: (title: String, address: String)] = [:]

    /// The address field's text in `app`'s focused window: the full URL in Safari, without
    /// `https://` in Firefox. When the field can't be read, the address last read in a
    /// window with the same title. Nil for apps that aren't browsers.
    static func address(of app: NSRunningApplication) -> String? {
        guard let id = app.bundleIdentifier, browsers.contains(id) else { return nil }
        let pid = app.processIdentifier
        guard let window = try? read(AXUIElementCreateApplication(pid)) else { return nil }
        if let field = window.field {
            // An empty field (a new tab) is a page too: no address, and none to fall back on.
            let address = field.trimmingCharacters(in: .whitespaces)
            lastRead[pid] = address.isEmpty ? nil : (window.title, address)
            return address.isEmpty ? nil : address
        }
        guard let last = lastRead[pid], !window.title.isEmpty, last.title == window.title else { return nil }
        return last.address
    }

    /// Roles that take typed text: the address bar, a search box, a comment box.
    private static let textRoles: Set<String> = [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole, "AXSearchField"]

    /// True when the focused element of `app` takes typed text, so a page shortcut like `k`
    /// would type a letter there.
    static func isTyping(in app: NSRunningApplication) -> Bool {
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        guard let focused = (try? attribute(appElement, kAXFocusedUIElementAttribute)) ?? nil,
              CFGetTypeID(focused) == AXUIElementGetTypeID(),
              let role = (try? attribute(focused as! AXUIElement, kAXRoleAttribute)) as? String else { return false }
        return textRoles.contains(role)
    }

    /// Thrown when the app doesn't answer in time, so a hung browser costs one timeout.
    private struct NotAnswering: Error {}

    /// The focused window's title and its address field's text (nil when it has none).
    /// Gives up after 0.1 s in all: the deck opens on the event tap's thread.
    private static func read(_ appElement: AXUIElement) throws -> (title: String, field: String?)? {
        guard let window = try attribute(appElement, kAXFocusedWindowAttribute).map({ $0 as! AXUIElement })
            ?? (try attribute(appElement, kAXWindowsAttribute) as? [AXUIElement])?.first else { return nil }
        let title = try attribute(window, kAXTitleAttribute) as? String ?? ""
        return (title, try find(in: window, until: Date() + 0.1))
    }

    private static func find(in window: AXUIElement, until deadline: Date) throws -> String? {
        // Breadth first from the window, so the toolbar (2 levels down) comes before the
        // page content. Menus are skipped: Firefox has 100+ menu items before its toolbars.
        var queue: [(element: AXUIElement, depth: Int, inToolbar: Bool)] = [(window, 0, false)]
        var visited = 0
        while !queue.isEmpty, visited < 200 {
            guard Date() < deadline else { throw NotAnswering() }
            let (element, depth, inToolbar) = queue.removeFirst()
            visited += 1
            guard let role = try attribute(element, kAXRoleAttribute) as? String else { continue }
            if inToolbar, role == kAXTextFieldRole || role == kAXComboBoxRole {
                return try attribute(element, kAXValueAttribute) as? String ?? ""
            }
            guard depth < 6, role != kAXMenuRole, role != kAXMenuBarRole,
                  let children = try attribute(element, kAXChildrenAttribute) as? [AXUIElement] else { continue }
            queue += children.map { ($0, depth + 1, inToolbar || role == kAXToolbarRole) }
        }
        return nil
    }

    /// One attribute of `element`, or nil if it has none. Waits at most 0.05 s for the app
    /// (the timeout is per element).
    private static func attribute(_ element: AXUIElement, _ name: String) throws -> CFTypeRef? {
        AXUIElementSetMessagingTimeout(element, 0.05)
        var value: CFTypeRef?
        switch AXUIElementCopyAttributeValue(element, name as CFString, &value) {
        case .success: return value
        case .cannotComplete: throw NotAnswering()
        default: return nil
        }
    }
}
