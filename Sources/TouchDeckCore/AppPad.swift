import Foundation

/// The app in front when the deck opens. Any field may be missing.
public struct FrontApp: Equatable {
    public var bundleID: String?
    public var name: String?
    /// The address in a browser window's address field; nil for other apps.
    public var page: String?

    public init(bundleID: String? = nil, name: String? = nil, page: String? = nil) {
        self.bundleID = bundleID; self.name = name; self.page = page
    }
}

/// A pad that shows up only while its app, or a page of its site, is in front. Pad files
/// use the Dev pad's line format plus `@app VALUE` lines (one per app; a bundle id or the
/// app's name), `@site ADDRESS` lines (one per address prefix, matched against the front
/// browser's address field), and optionally `@t3-threads N`, which puts N tiles for T3
/// Code threads before the cells:
///
///     @app com.t3tools.t3code
///     @t3-threads 8
///     Stop | stop.fill | keys cmd+opt+.
public struct AppPad {
    /// The tab name (the file name without `.txt`).
    public var name: String
    /// Bundle ids or app names from the `@app` lines.
    public var apps: [String]
    /// Address prefixes from the `@site` lines, as written.
    public var sites: [String]
    private var browserSites: [(browserID: String, address: String)] = []
    /// Its first `threadSlots` cells are thread tiles, empty until filled.
    public var panel: Panel
    /// From `@t3-threads`; 0 without it.
    public var threadSlots: Int
    /// Lines that were skipped ("line 3: …"), and a missing `@app` and `@site`.
    public var errors: [String]

    /// Most thread tiles a pad can have, leaving room for a row of buttons.
    public static let maxThreadSlots = 12

    public init(name: String, apps: [String], sites: [String] = [], panel: Panel, threadSlots: Int = 0,
                errors: [String] = []) {
        self.name = name; self.apps = apps; self.sites = sites; self.panel = panel; self.threadSlots = threadSlots
        self.errors = errors
    }

    /// True when an `@app` value equals the app's bundle id or name, ignoring case.
    public func matches(_ app: FrontApp) -> Bool {
        apps.contains { value in
            app.bundleID?.caseInsensitiveCompare(value) == .orderedSame ||
            app.name?.caseInsensitiveCompare(value) == .orderedSame
        }
    }

    /// Matches a normalized address prefix. An `@site-in` rule also requires the browser's bundle ID.
    public func matchesPage(_ app: FrontApp) -> Bool {
        guard let page = app.page else { return false }
        return matchesPage(normalizedPage: Self.normalized(page), bundleID: app.bundleID)
    }

    func matchesPage(normalizedPage page: String, bundleID: String?) -> Bool {
        func matchesAddress(_ site: String) -> Bool {
            let prefix = Self.normalized(site)
            return !prefix.isEmpty && page.hasPrefix(prefix)
        }
        return sites.contains(where: matchesAddress) || browserSites.contains { rule in
            bundleID?.caseInsensitiveCompare(rule.browserID) == .orderedSame && matchesAddress(rule.address)
        }
    }

    /// An address without surrounding spaces, `http://` or `https://`, and a leading `www.`,
    /// in lower case: Safari's `https://www.youtube.com/watch?v=x` and Firefox's
    /// `youtube.com/watch?v=x` both become `youtube.com/watch?v=x`.
    public static func normalized(_ address: String) -> String {
        var s = address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        for prefix in ["https://", "http://"] where s.hasPrefix(prefix) { s.removeFirst(prefix.count) }
        if s.hasPrefix("www.") { s.removeFirst(4) }
        return s
    }

    /// Parses a pad file. A pad with no `@app` or `@site` line never shows; that is reported
    /// as an error.
    public static func parse(name: String, text: String) -> AppPad {
        var slots = 0
        var slotErrors: [String] = []
        let result = ConfigPanel.parse(name: name, text: text, directives: ["app", "site", "site-in", "t3-threads"]) { directives in
            for d in directives where d.name == "t3-threads" {
                if let n = Int(d.value), (1...maxThreadSlots).contains(n) { slots = n } else {
                    slotErrors.append("line \(d.line): @t3-threads takes a number from 1 to \(maxThreadSlots)")
                }
            }
            return slots
        }
        var errors = result.errors + slotErrors
        let apps = result.directives.filter { $0.name == "app" }.map(\.value)
        let sites = result.directives.filter { $0.name == "site" }.map(\.value)
        var browserSites: [(browserID: String, address: String)] = []
        for directive in result.directives where directive.name == "site-in" {
            let parts = directive.value.split(whereSeparator: { $0.isWhitespace })
            guard parts.count == 2, !normalized(String(parts[1])).isEmpty else {
                errors.append("line \(directive.line): expected @site-in BROWSER-BUNDLE-ID ADDRESS")
                continue
            }
            browserSites.append((String(parts[0]), String(parts[1])))
        }
        if apps.isEmpty && sites.isEmpty && browserSites.isEmpty {
            errors.insert("has no valid @app, @site or @site-in rule, so it never shows", at: 0)
        }
        let panel = T3Threads.panel(base: result.panel, slots: Array(repeating: nil, count: slots), environmentID: "")
        var pad = AppPad(name: name, apps: apps, sites: sites, panel: panel, threadSlots: slots, errors: errors)
        pad.browserSites = browserSites
        return pad
    }

    /// The Numpad, for spreadsheets and Calculator.
    public static let numpad = AppPad(name: NumpadPanel().name,
                                      apps: ["com.microsoft.Excel", "com.apple.iWork.Numbers", "com.apple.calculator"],
                                      panel: NumpadPanel())

    /// Pads that ship as text: used while the Pads folder has no file of the same name,
    /// and written there when you open the folder from the menu.
    public static let defaultTexts: [(name: String, text: String)] = [
        (T3Pad.name, T3Pad.defaultText), (YouTubePad.name, YouTubePad.defaultText),
        (BrowserPad.name, BrowserPad.defaultText), (KeynotePad.name, KeynotePad.defaultText),
        (MailPad.name, MailPad.defaultText), (PowerPointPad.name, PowerPointPad.defaultText),
        (PreviewPad.name, PreviewPad.defaultText),
    ]
}

/// The T3 Code pad's starting contents.
public enum T3Pad {
    public static let name = "T3"

    public static let defaultText = """
        # TouchDeck pad for T3 Code. Same lines as the Dev pad (label | icon | action),
        # plus one "@app" line per app this pad is for: a bundle id or an app name. The
        # deck opens on this pad while that app is in front.
        # Start an action with "stay" to keep the deck open after the tap.
        # "@t3-threads N" fills the first N cells with your T3 Code threads (1 to 12), best
        # first: needs you, running, failed, unread, then the rest. Tap one to open it.

        @app com.t3tools.t3code
        @t3-threads 8
        Stop     | stop.fill        | keys cmd+opt+.
        Effort - | minus.circle     | stay keys cmd+opt+down
        Effort + | plus.circle      | stay keys cmd+opt+up
        Continue | play.fill        | send Continue where you left off.
        Retry    | arrow.clockwise  | send Try again.
        Review   | checkmark.shield | send Use GPT-6.1 Sol in fast mode to review the current changes. Report findings before changing anything.
        Compact  | arrow.down.right.and.arrow.up.left | send /compact ; keys return
        Push     | arrow.up.circle  | send Commit the current changes and push them to the remote.
        """
}

/// The YouTube pad's starting contents.
public enum YouTubePad {
    public static let name = "YouTube"

    public static let defaultText = """
        # TouchDeck pad for YouTube. Same lines as the Dev pad (label | icon | action),
        # plus one "@site" line per address: the deck opens on this pad while the browser
        # in front shows a page whose address starts with it. "https://" and "www." don't
        # matter. Tested in Safari and Firefox.
        # Plain keys keep the deck open; keys with shift need "stay" to do the same.
        # The buttons that leave your spot (Restart, Next video) sit in the bottom corners,
        # away from the seek buttons.

        @site youtube.com/watch
        Back 10s   | gobackward.10      | keys j
        Play/Pause | playpause.fill     | keys k
        Ahead 10s  | goforward.10       | keys l
        Mute       | speaker.slash.fill | keys m
        Slower     | tortoise.fill      | stay keys shift+,
        Faster     | hare.fill          | stay keys shift+.
        Captions   | captions.bubble    | keys c
        Theater    | rectangle.expand.vertical | keys t
        Restart    | backward.end.fill  | keys 0
        Fullscreen | arrow.up.left.and.arrow.down.right | keys f
        Miniplayer | pip.enter          | keys i
        Next video | forward.end.fill   | stay keys shift+n
        """
}

/// The browser pad's starting contents.
public enum BrowserPad {
    public static let name = "Browser"

    public static let defaultText = """
        # TouchDeck pad for web browsers. It moves between pages and tabs, zooms and finds.
        # On a YouTube video the YouTube pad shows instead.
        # Chrome, Edge and Brave document the same keys.

        @app com.apple.Safari
        @app org.mozilla.firefox
        @app com.google.Chrome
        @app com.microsoft.edgemac
        @app com.brave.Browser
        Back       | chevron.left          | stay keys cmd+[
        Forward    | chevron.right         | stay keys cmd+]
        Find       | magnifyingglass       | keys cmd+f
        Address    | globe                 | keys cmd+l
        Zoom out   | minus.magnifyingglass | stay keys cmd+-
        Zoom in    | plus.magnifyingglass  | stay keys cmd+shift+=
        Prev match | chevron.up            | stay keys cmd+shift+g
        Next match | chevron.down          | stay keys cmd+g
        Reload     | arrow.clockwise       | keys cmd+r
        New tab    | plus.square           | keys cmd+t
        Undo close | arrow.uturn.backward  | keys cmd+shift+t
        Close tab  | xmark.square          | keys cmd+w
        """
}

/// The Keynote pad's starting contents. Same cells as the PowerPoint pad, with Keynote's keys.
public enum KeynotePad {
    public static let name = "Keynote"

    public static let defaultText = """
        # TouchDeck pad for Keynote. It arranges shapes, copies styles, moves between slides and plays.
        # The buttons sit where they do on the PowerPoint pad.

        @app com.apple.iWork.Keynote
        Layer back  | arrow.down                       | stay keys cmd+opt+shift+b
        Layer up    | arrow.up                         | stay keys cmd+opt+shift+f
        Group       | square.dashed.inset.filled       | keys cmd+opt+g
        Ungroup     | square.on.square.dashed          | keys cmd+opt+shift+g
        To back     | arrow.down.to.line               | keys cmd+shift+b
        Copy style  | paintbrush                       | keys cmd+opt+c
        Paste style | paintbrush.fill                  | keys cmd+opt+v
        To front    | arrow.up.to.line                 | keys cmd+shift+f
        Previous    | chevron.left                     | keys pageup
        Next        | chevron.right                    | keys pagedown
        Fit slide   | aspectratio                      | keys cmd+opt+0
        Play        | play.fill                        | keys cmd+opt+p
        """
}

/// The Mail pad's starting contents.
public enum MailPad {
    public static let name = "Mail"

    public static let defaultText = """
        # TouchDeck pad for Mail, to reply to, file and flag messages.
        # There is no Send button on purpose. One wrong tap would send an unfinished draft.

        @app com.apple.mail
        Reply       | arrowshape.turn.up.left   | keys cmd+r
        Reply all   | arrowshape.turn.up.left.2 | keys cmd+shift+r
        Forward     | arrowshape.turn.up.right  | keys cmd+shift+f
        New         | square.and.pencil         | keys cmd+n
        Read/unread | envelope.badge            | stay keys cmd+shift+u
        Flag        | flag                      | stay keys cmd+shift+l
        Filter      | line.3.horizontal.decrease.circle | keys cmd+l
        Get mail    | tray.and.arrow.down       | keys cmd+shift+n
        Attach      | paperclip                 | keys cmd+shift+a
        Sidebar     | sidebar.left              | keys ctrl+cmd+s
        Junk        | xmark.bin                 | stay keys cmd+shift+j
        Archive     | archivebox                | stay keys ctrl+cmd+a
        """
}

/// The PowerPoint pad's starting contents.
public enum PowerPointPad {
    public static let name = "PowerPoint"

    public static let defaultText = """
        # TouchDeck pad for PowerPoint. It arranges shapes, copies styles, moves between slides and plays.
        # Play starts from the slide you're on. The Keynote pad has the same buttons.

        @app com.microsoft.Powerpoint
        Layer back  | arrow.down                       | stay keys cmd+opt+shift+b
        Layer up    | arrow.up                         | stay keys cmd+opt+shift+f
        Group       | square.dashed.inset.filled       | keys cmd+opt+g
        Ungroup     | square.on.square.dashed          | keys cmd+opt+shift+g
        To back     | arrow.down.to.line               | keys cmd+shift+b
        Copy style  | paintbrush                       | keys cmd+shift+c
        Paste style | paintbrush.fill                  | keys cmd+shift+v
        To front    | arrow.up.to.line                 | keys cmd+shift+f
        Previous    | chevron.left                     | keys pageup
        Next        | chevron.right                    | keys pagedown
        Fit slide   | aspectratio                      | keys cmd+opt+o
        Play        | play.fill                        | keys cmd+return
        """
}

/// The Preview pad's starting contents.
public enum PreviewPad {
    public static let name = "Preview"

    public static let defaultText = """
        # TouchDeck pad for Preview, for pages, zoom, rotation and markup.

        @app com.apple.Preview
        Prev page    | chevron.up            | stay keys opt+up
        Next page    | chevron.down          | stay keys opt+down
        Zoom out     | minus.magnifyingglass | stay keys cmd+-
        Zoom in      | plus.magnifyingglass  | stay keys cmd+shift+=
        Fit          | aspectratio           | keys cmd+9
        Actual size  | 1.magnifyingglass     | keys cmd+0
        Rotate left  | rotate.left           | stay keys cmd+l
        Rotate right | rotate.right          | stay keys cmd+r
        Thumbnails   | sidebar.left          | keys cmd+opt+2
        Markup       | pencil.tip.crop.circle | keys cmd+shift+a
        Highlight    | highlighter           | keys ctrl+cmd+h
        Full screen  | arrow.up.left.and.arrow.down.right | keys ctrl+cmd+f
        """
}
