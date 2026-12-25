import Foundation

/// One page of the deck.
public struct DeckScreen {
    public var name: String
    public var panel: Panel
    public var layout: DeckLayout
    /// Problems with the screen's file, shown as a note when the screen is displayed
    /// ("T3.txt line 3: …").
    public var errors: [String]
    /// How many of the panel's first cells are T3 thread tiles (`@t3-threads`); 0 for none.
    public var threadSlots = 0
    /// Shown for the page in front (`@site`): its plain keys are the site's own shortcuts,
    /// which type into a text field instead when one has focus.
    public var forPage = false

    /// The Controls screen: sliders and device cards, besides its button panel.
    public var isControls: Bool { layout.sliderCount > 0 }
}

/// Which screens the deck shows for the app in front.
public enum DeckScreens {
    private static let defaultPads = AppPad.defaultTexts.map { AppPad.parse(name: $0.name, text: $0.text) }

    /// Controls, then the pad for `front` if there is one, then Dev. The deck opens on
    /// the app pad, else on Controls.
    ///
    /// The pad is the first whose `@site` matches the front browser's page, else the first
    /// whose `@app` matches the front app. Pads are tried in this order: user pads by file
    /// name, then the shipped pads in `AppPad.defaultTexts` order, then the Numpad. A user
    /// file named like a shipped pad replaces it in the shipped pads' place, so the copies
    /// that opening the Pads folder writes never get ahead of the user's own pads.
    public static func compose(front: FrontApp?, devPad: Panel, devPadErrors: [String] = [],
                               userPads: [AppPad] = []) -> (screens: [DeckScreen], opening: Int) {
        let user = userPads.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        var overrideNames = Set<String>()
        let shipped = defaultPads.map { pad in
            guard let file = user.first(where: { $0.name.caseInsensitiveCompare(pad.name) == .orderedSame }) else {
                return pad
            }
            overrideNames.insert(file.name)
            return file
        }
        let own = user.filter { !overrideNames.contains($0.name) }
        let candidates = own + shipped + [AppPad.numpad]
        let pagePad = front?.page.flatMap { page in
            let normalized = AppPad.normalized(page)
            return candidates.first { $0.matchesPage(normalizedPage: normalized, bundleID: front?.bundleID) }
        }
        let pad = pagePad ?? front.flatMap { app in candidates.first { $0.matches(app) } }

        var pages: [(name: String, panel: Panel, errors: [String], threadSlots: Int, forPage: Bool)] =
            [("Controls", ControlsPanel(), [], 0, false)]
        if let pad { pages.append((pad.name, pad.panel, pad.errors, pad.threadSlots, pagePad != nil)) }
        pages.append((DevPad.name, devPad, devPadErrors, 0, false))

        let count = pages.count
        let screens = pages.enumerated().map { i, page in
            DeckScreen(name: page.name, panel: page.panel,
                       layout: i == 0 ? .controlsScreen(tabCount: count) : .panelScreen(tabCount: count),
                       errors: page.errors, threadSlots: page.threadSlots, forPage: page.forPage)
        }
        return (screens, pad == nil ? 0 : 1)
    }
}
