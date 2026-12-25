import XCTest
@testable import TouchDeckCore

final class AppPadTests: XCTestCase {
    func testAppLinesAreRepeatable() {
        let pad = AppPad.parse(name: "Sheets", text: """
            # comment
            @app com.microsoft.Excel
            @APP Numbers
            Sum | sum | keys cmd+shift+t
            """)
        XCTAssertEqual(pad.errors, [])
        XCTAssertEqual(pad.apps, ["com.microsoft.Excel", "Numbers"])
        XCTAssertEqual(pad.panel.cells.map(\.label), ["Sum"])
        XCTAssertEqual(pad.panel.name, "Sheets")
    }

    func testPadWithoutAppNeverShows() {
        let pad = AppPad.parse(name: "TextEdit", text: "Bold | - | keys cmd+b")
        XCTAssertEqual(pad.errors, ["has no valid @app, @site or @site-in rule, so it never shows"])
        let screens = DeckScreens.compose(front: FrontApp(bundleID: "com.apple.TextEdit", name: "TextEdit"),
                                          devPad: dev, userPads: [pad]).screens
        XCTAssertEqual(screens.map(\.name), ["Controls", "Dev"], "the file name is not an app")
    }

    func testSiteLinesAreRepeatableAndEnoughToShow() {
        let pad = AppPad.parse(name: "Video", text: """
            @site youtube.com/watch
            @SITE vimeo.com/
            Play | - | keys k
            """)
        XCTAssertEqual(pad.errors, [])
        XCTAssertEqual(pad.apps, [])
        XCTAssertEqual(pad.sites, ["youtube.com/watch", "vimeo.com/"])
    }

    func testSiteMatchesTheAddressAsBrowsersShowIt() {
        let pad = AppPad.parse(name: "X", text: "@site youtube.com/watch\nOk | - | keys k")
        let page = { FrontApp(bundleID: "com.apple.Safari", name: "Safari", page: $0) }
        XCTAssertTrue(pad.matchesPage(page("https://www.youtube.com/watch?v=x")), "Safari shows the full address")
        XCTAssertTrue(pad.matchesPage(page("youtube.com/watch?v=x")), "Firefox drops the scheme")
        XCTAssertTrue(pad.matchesPage(page("http://youtube.com/watch?v=x")))
        XCTAssertTrue(pad.matchesPage(page("  HTTPS://WWW.YouTube.com/Watch?v=x ")))
        XCTAssertFalse(pad.matchesPage(page("https://music.youtube.com/watch?v=x")))
        XCTAssertFalse(pad.matchesPage(page("https://www.youtube.com/results?search_query=x")))
        XCTAssertFalse(pad.matchesPage(FrontApp(bundleID: "com.apple.Safari", name: "Safari")), "no page")
        XCTAssertFalse(pad.matches(page("https://www.youtube.com/watch?v=x")), "a site is not an app")
        XCTAssertTrue(AppPad.parse(name: "X", text: "@site https://WWW.YouTube.com/watch")
            .matchesPage(page("youtube.com/watch?v=x")), "the @site value is normalized too")
    }

    func testScopedSiteNeedsBothBrowserAndPage() {
        let scoped = AppPad.parse(name: "My video", text: "@site-in org.mozilla.firefox youtube.com/watch")
        XCTAssertEqual(scoped.errors, [])
        let url = "https://www.youtube.com/watch?v=x"
        func opening(_ id: String, _ page: String?) -> String {
            let deck = DeckScreens.compose(front: FrontApp(bundleID: id, page: page), devPad: dev, userPads: [scoped])
            return deck.screens[deck.opening].name
        }
        XCTAssertEqual(opening("ORG.MOZILLA.FIREFOX", url), "My video")
        XCTAssertEqual(opening("com.apple.Safari", url), "YouTube")
        XCTAssertEqual(opening("org.mozilla.firefox", "youtube.com/results"), "Browser")
        XCTAssertEqual(opening("org.mozilla.firefox", nil), "Browser")
    }

    func testIncompleteScopedSiteReportsItsLine() {
        let pad = AppPad.parse(name: "Video", text: "@site-in org.mozilla.firefox")
        XCTAssertTrue(pad.errors.contains { $0.hasPrefix("line 1:") })
        XCTAssertFalse(pad.matchesPage(FrontApp(bundleID: "org.mozilla.firefox", page: "youtube.com/watch")))
    }

    func testSiteWithNothingLeftMatchesNoPage() {
        let pad = AppPad.parse(name: "X", text: "@site https://www.\nOk | - | keys k")
        XCTAssertFalse(pad.matchesPage(FrontApp(name: "Safari", page: "https://www.youtube.com/watch?v=x")))
    }

    func testEveryDefaultPadParsesCleanlyAndCanShow() {
        for (name, text) in AppPad.defaultTexts {
            let pad = AppPad.parse(name: name, text: text)
            XCTAssertEqual(pad.errors, [], name)
            XCTAssertFalse(pad.apps.isEmpty && pad.sites.isEmpty, name)
        }
    }

    func testDefaultYouTubePad() {
        let pad = AppPad.parse(name: YouTubePad.name, text: YouTubePad.defaultText)
        XCTAssertEqual(pad.sites, ["youtube.com/watch"])
        XCTAssertEqual(pad.panel.cells.count, 12)
        XCTAssertEqual(pad.panel.cells.filter(\.staysOpen).map(\.label), ["Slower", "Faster", "Next video"])
        XCTAssertFalse(pad.panel.cells.contains { $0.action.closesDeck && !$0.staysOpen },
                       "every YouTube button keeps the deck open")
    }

    func testYouTubeButtonsThatLeaveYourSpotSitInTheBottomCorners() {
        let cells = AppPad.parse(name: YouTubePad.name, text: YouTubePad.defaultText).panel.cells
        let corners = cells.filter { $0.row == 2 && ($0.column == 0 || $0.column == 3) }.map(\.label)
        XCTAssertEqual(Set(corners), ["Restart", "Next video"])
        XCTAssertEqual(cells.filter { $0.row == 0 }.map(\.label), ["Back 10s", "Play/Pause", "Ahead 10s", "Mute"])
    }

    func testUnknownDirectiveIsReported() {
        let pad = AppPad.parse(name: "X", text: "@app X\n@colour red\nOk | - | app X")
        XCTAssertEqual(pad.errors.count, 1)
        XCTAssertTrue(pad.errors[0].hasPrefix("line 2:"))
        XCTAssertTrue(pad.errors[0].contains("@colour"))
        XCTAssertEqual(pad.panel.cells.map(\.label), ["Ok"])
    }

    func testMatchesBundleIDOrNameIgnoringCase() {
        let pad = AppPad.parse(name: "X", text: "@app com.t3tools.t3code\n@app Terminal")
        XCTAssertTrue(pad.matches(FrontApp(bundleID: "com.T3Tools.T3Code", name: "T3 Code (Beta)")))
        XCTAssertTrue(pad.matches(FrontApp(bundleID: "com.apple.Terminal", name: "terminal")))
        XCTAssertTrue(pad.matches(FrontApp(name: "TERMINAL")))
        XCTAssertFalse(pad.matches(FrontApp(bundleID: "com.apple.Safari", name: "Safari")))
        XCTAssertFalse(pad.matches(FrontApp()))
    }

    func testDefaultT3Pad() {
        let pad = AppPad.parse(name: T3Pad.name, text: T3Pad.defaultText)
        XCTAssertEqual(pad.apps, ["com.t3tools.t3code"])
        XCTAssertEqual(pad.threadSlots, 8)
        let buttons = Array(pad.panel.cells.dropFirst(8))
        XCTAssertEqual(buttons.map(\.label),
                       ["Stop", "Effort -", "Effort +", "Continue", "Retry", "Review", "Compact", "Push"])
        XCTAssertEqual(buttons.filter(\.staysOpen).map(\.label), ["Effort -", "Effort +"])
        XCTAssertEqual(buttons[6].action, .sequence([.send("/compact"), .key(KeyStroke(keyCode: 0x24))]))
        // 4×4: two rows of thread tiles, then the buttons.
        XCTAssertEqual(pad.panel.columns, 4)
        XCTAssertEqual(pad.panel.rows, 4)
        XCTAssertEqual(buttons.first.map { [$0.column, $0.row] }, [0, 2])
    }

    func testThreadTilesComeFirst() {
        let pad = AppPad.parse(name: "X", text: "Ok | - | app X\n@t3-threads 3\n@app X\nNo | - | app Y")
        XCTAssertEqual(pad.errors, [])
        XCTAssertEqual(pad.threadSlots, 3)
        XCTAssertEqual(pad.panel.cells.map(\.threadTile), [.empty, .empty, .empty, nil, nil])
        XCTAssertEqual(pad.panel.cells.map(\.label), ["", "", "", "Ok", "No"])
        XCTAssertEqual(pad.panel.cells.map(\.row), [0, 0, 0, 1, 1], "3 per row, from tiles plus cells")
        XCTAssertEqual(pad.panel.rows, 2)
    }

    func testNoThreadTilesWithoutTheDirective() {
        let pad = AppPad.parse(name: "X", text: "@app X\nOk | - | app X")
        XCTAssertEqual(pad.threadSlots, 0)
        XCTAssertEqual(pad.panel.cells.map(\.threadTile), [nil])
    }

    func testThreadTileCountOutOfRangeIsReported() {
        for value in ["0", "13", "eight", "-1"] {
            let pad = AppPad.parse(name: "X", text: "@app X\n@t3-threads \(value)\nOk | - | app X")
            XCTAssertEqual(pad.threadSlots, 0, value)
            XCTAssertEqual(pad.errors.count, 1, value)
            XCTAssertTrue(pad.errors.first?.hasPrefix("line 2:") == true, value)
            XCTAssertEqual(pad.panel.cells.map(\.label), ["Ok"], value)
        }
        XCTAssertEqual(AppPad.parse(name: "X", text: "@app X\n@t3-threads 12").threadSlots, 12)
    }

    func testThreadTilesCountTowardsTheSixteen() {
        let cells = (1...10).map { "C\($0) | - | app X" }.joined(separator: "\n")
        let pad = AppPad.parse(name: "X", text: "@app X\n" + cells + "\n@t3-threads 8")
        XCTAssertEqual(pad.threadSlots, 8)
        XCTAssertEqual(pad.panel.cells.count, 16)
        XCTAssertEqual(pad.panel.cells.last?.label, "C8")
        XCTAssertEqual(pad.errors.count, 2)
        XCTAssertTrue(pad.errors[0].hasPrefix("line 10:"), pad.errors[0])
        XCTAssertTrue(pad.errors[1].hasPrefix("line 11:"), pad.errors[1])
    }

    func testMailHasNoSendButton() {
        let cells = AppPad.parse(name: MailPad.name, text: MailPad.defaultText).panel.cells
        let send = KeyNames.parse("cmd+shift+d")
        XCTAssertFalse(cells.contains { $0.key == send }, "Shift-Cmd-D sends the message")
        XCTAssertFalse(cells.contains { $0.label.localizedCaseInsensitiveContains("send") })
    }

    func testMailButtonsYouTapThroughAMailboxKeepTheDeckOpen() {
        let cells = AppPad.parse(name: MailPad.name, text: MailPad.defaultText).panel.cells
        XCTAssertEqual(cells.filter(\.staysOpen).map(\.label), ["Read/unread", "Flag", "Junk", "Archive"])
    }

    func testKeynoteAndPowerPointPutTheSameButtonsInTheSameCells() {
        let keynote = AppPad.parse(name: KeynotePad.name, text: KeynotePad.defaultText).panel.cells
        let powerPoint = AppPad.parse(name: PowerPointPad.name, text: PowerPointPad.defaultText).panel.cells
        XCTAssertEqual(keynote.count, 12)
        XCTAssertEqual(keynote.map { [$0.label, $0.icon ?? "", "\($0.column),\($0.row)"] },
                       powerPoint.map { [$0.label, $0.icon ?? "", "\($0.column),\($0.row)"] })
        XCTAssertEqual(keynote.map(\.staysOpen), powerPoint.map(\.staysOpen))
        let differ = zip(keynote, powerPoint).filter { $0.action != $1.action }.map(\.0.label)
        XCTAssertEqual(differ, ["Copy style", "Paste style", "Fit slide", "Play"], "only the keys the apps disagree on")
    }

    func testRepeatedTapsKeepTheDeckOpen() {
        // Paging, zooming and stepping through matches are tapped several times in a row.
        let stays: [(String, String, [String])] = [
            (BrowserPad.name, BrowserPad.defaultText,
             ["Back", "Forward", "Zoom out", "Zoom in", "Prev match", "Next match"]),
            (PreviewPad.name, PreviewPad.defaultText,
             ["Prev page", "Next page", "Zoom out", "Zoom in", "Rotate left", "Rotate right"]),
        ]
        for (name, text, labels) in stays {
            let cells = AppPad.parse(name: name, text: text).panel.cells
            XCTAssertEqual(cells.count, 12, name)
            XCTAssertEqual(cells.filter(\.staysOpen).map(\.label), labels, name)
        }
    }

    let dev = ConfigPanel.parse(name: DevPad.name, text: DevPad.defaultText).panel
}

final class DeckScreensTests: XCTestCase {
    let dev = ConfigPanel.parse(name: DevPad.name, text: DevPad.defaultText).panel
    let t3 = FrontApp(bundleID: "com.t3tools.t3code", name: "T3 Code (Beta)")
    let excel = FrontApp(bundleID: "com.microsoft.Excel", name: "Microsoft Excel")

    private func check(_ front: FrontApp?, userPads: [AppPad] = [], names: [String], opening: Int,
                       file: StaticString = #filePath, line: UInt = #line) {
        let (screens, open) = DeckScreens.compose(front: front, devPad: dev, userPads: userPads)
        XCTAssertEqual(screens.map(\.name), names, file: file, line: line)
        XCTAssertEqual(open, opening, file: file, line: line)
        XCTAssertEqual(screens.map(\.layout.tabCount), Array(repeating: names.count, count: names.count),
                       file: file, line: line)
        XCTAssertEqual(screens.map(\.isControls), names.indices.map { $0 == 0 }, file: file, line: line)
    }

    func testT3OpensOnItsPad() {
        check(t3, names: ["Controls", "T3", "Dev"], opening: 1)
        let screens = DeckScreens.compose(front: t3, devPad: dev).screens
        XCTAssertEqual(screens.map(\.threadSlots), [0, 8, 0])
        XCTAssertEqual(screens[1].panel.cells[8].label, "Stop")
    }

    func testSpreadsheetsAndCalculatorOpenOnTheNumpad() {
        check(excel, names: ["Controls", "Numpad", "Dev"], opening: 1)
        check(FrontApp(bundleID: "com.apple.iWork.Numbers", name: "Numbers"), names: ["Controls", "Numpad", "Dev"], opening: 1)
        check(FrontApp(bundleID: "com.apple.calculator", name: "Calculator"), names: ["Controls", "Numpad", "Dev"], opening: 1)
    }

    func testBrowsersOnAVideoPageOpenOnYouTube() {
        let safari = FrontApp(bundleID: "com.apple.Safari", name: "Safari", page: "https://www.youtube.com/watch?v=dQw4w9WgXcQ")
        let firefox = FrontApp(bundleID: "org.mozilla.firefox", name: "Firefox", page: "youtube.com/watch?v=dQw4w9WgXcQ")
        check(safari, names: ["Controls", "YouTube", "Dev"], opening: 1)
        check(firefox, names: ["Controls", "YouTube", "Dev"], opening: 1)
        XCTAssertEqual(DeckScreens.compose(front: safari, devPad: dev).screens[1].panel.cells.first?.label, "Back 10s")
    }

    func testOnlyAPadChosenForThePageIsMarkedForIt() {
        let safariPad = AppPad.parse(name: "A Safari", text: "@app Safari\nBack | - | keys cmd+[")
        let video = FrontApp(bundleID: "com.apple.Safari", name: "Safari", page: "https://www.youtube.com/watch?v=x")
        let other = FrontApp(bundleID: "com.apple.Safari", name: "Safari", page: "https://example.com/")
        XCTAssertEqual(DeckScreens.compose(front: video, devPad: dev, userPads: [safariPad]).screens.map(\.forPage),
                       [false, true, false])
        XCTAssertEqual(DeckScreens.compose(front: other, devPad: dev, userPads: [safariPad]).screens.map(\.forPage),
                       [false, false, false])
        XCTAssertEqual(DeckScreens.compose(front: excel, devPad: dev).screens.map(\.forPage), [false, false, false])
    }

    func testPlainKeysAreTheOnesAPageCanTake() {
        let cells = ConfigPanel.parse(name: "X", text: """
            A | - | keys k
            B | - | keys shift+n
            C | - | keys cmd+l
            D | - | keys ctrl+tab
            E | - | send hi
            """).panel.cells
        XCTAssertEqual(cells.map(\.isPlainKey), [true, true, false, false, false])
    }

    func testOtherYouTubePagesOpenOnTheBrowserPad() {
        check(FrontApp(bundleID: "com.apple.Safari", name: "Safari", page: "https://www.youtube.com/results?search_query=x"),
              names: ["Controls", "Browser", "Dev"], opening: 1)
        check(FrontApp(bundleID: "com.apple.Safari", name: "Safari", page: "https://music.youtube.com/watch?v=x"),
              names: ["Controls", "Browser", "Dev"], opening: 1)
    }

    func testBrowsersOpenOnTheBrowserPad() {
        check(FrontApp(bundleID: "com.apple.Safari", name: "Safari", page: "https://example.com/"),
              names: ["Controls", "Browser", "Dev"], opening: 1)
        check(FrontApp(bundleID: "com.apple.Safari", name: "Safari"), names: ["Controls", "Browser", "Dev"], opening: 1)
        check(FrontApp(bundleID: "org.mozilla.firefox", name: "Firefox", page: "example.com/"),
              names: ["Controls", "Browser", "Dev"], opening: 1)
        check(FrontApp(bundleID: "com.google.Chrome", name: "Google Chrome"), names: ["Controls", "Browser", "Dev"], opening: 1)
        XCTAssertEqual(DeckScreens.compose(front: FrontApp(bundleID: "com.apple.Safari", name: "Safari"), devPad: dev)
            .screens.map(\.forPage), [false, false, false], "an app match, so modifier keys need no page focus")
    }

    func testOfficeAndAppleAppsOpenOnTheirPads() {
        check(FrontApp(bundleID: "com.apple.iWork.Keynote", name: "Keynote"), names: ["Controls", "Keynote", "Dev"], opening: 1)
        check(FrontApp(bundleID: "com.microsoft.Powerpoint", name: "Microsoft PowerPoint"),
              names: ["Controls", "PowerPoint", "Dev"], opening: 1)
        check(FrontApp(bundleID: "com.apple.mail", name: "Mail"), names: ["Controls", "Mail", "Dev"], opening: 1)
        check(FrontApp(bundleID: "com.apple.Preview", name: "Preview"), names: ["Controls", "Preview", "Dev"], opening: 1)
    }

    func testSiteMatchBeatsAnAppMatch() {
        let safariPad = AppPad.parse(name: "A Safari", text: "@app Safari\nBack | - | keys cmd+[")
        let video = FrontApp(bundleID: "com.apple.Safari", name: "Safari", page: "https://www.youtube.com/watch?v=x")
        check(video, userPads: [safariPad], names: ["Controls", "YouTube", "Dev"], opening: 1)
        check(FrontApp(bundleID: "com.apple.Safari", name: "Safari", page: "https://example.com/"),
              userPads: [safariPad], names: ["Controls", "A Safari", "Dev"], opening: 1)
    }

    func testOtherAppsOpenOnControls() {
        check(FrontApp(bundleID: "com.apple.TextEdit", name: "TextEdit"), names: ["Controls", "Dev"], opening: 0)
        check(nil, names: ["Controls", "Dev"], opening: 0)
    }

    func testDevPadErrorsStayWithTheDevScreen() {
        let screens = DeckScreens.compose(front: t3, devPad: dev, devPadErrors: ["DevPad.txt line 2: oops"]).screens
        XCTAssertEqual(screens.map(\.errors), [[], [], ["DevPad.txt line 2: oops"]])
    }

    func testUserPadBeatsTheBuiltInForTheSameApp() {
        let sheets = AppPad.parse(name: "Sheets", text: "@app com.microsoft.Excel\nSum | - | keys cmd+shift+t")
        check(excel, userPads: [sheets], names: ["Controls", "Sheets", "Dev"], opening: 1)
        let other = AppPad.parse(name: "Numpad", text: "@app Calculator\nC | - | keys esc")
        check(excel, userPads: [other], names: ["Controls", "Numpad", "Dev"], opening: 1)
        XCTAssertEqual(DeckScreens.compose(front: excel, devPad: dev, userPads: [other]).screens[1].panel.cells.count,
                       NumpadPanel().cells.count, "a same-named file for another app leaves the Numpad alone")
    }

    func testT3FileReplacesTheDefaultT3Pad() {
        let mine = AppPad.parse(name: "t3", text: "@app com.t3tools.t3code\nOnly | - | keys esc")
        let screens = DeckScreens.compose(front: t3, devPad: dev, userPads: [mine]).screens
        XCTAssertEqual(screens[1].panel.cells.map(\.label), ["Only"])
        let elsewhere = AppPad.parse(name: "T3", text: "@app com.apple.Terminal\nOnly | - | keys esc")
        check(t3, userPads: [elsewhere], names: ["Controls", "Dev"], opening: 0)
    }

    func testRemovingAMalformedOverrideRestoresTheShippedPad() {
        let original = DeckScreens.compose(front: t3, devPad: dev).screens[1]
        let mine = AppPad.parse(name: "t3", text: "@app com.t3tools.t3code\n@t3-threads 13\nMine | - | keys esc")
        let edited = DeckScreens.compose(front: t3, devPad: dev, userPads: [mine]).screens[1]
        XCTAssertEqual(edited.panel.cells.map(\.label), ["Mine"])
        XCTAssertEqual(edited.threadSlots, 0)
        XCTAssertEqual(edited.errors.count, 1)
        XCTAssertTrue(edited.errors.first?.hasPrefix("line 2:") == true)

        let restored = DeckScreens.compose(front: t3, devPad: dev).screens[1]
        XCTAssertEqual(restored.name, "T3")
        XCTAssertEqual(restored.errors, [])
        XCTAssertEqual(restored.threadSlots, 8)
        XCTAssertEqual(restored.panel.cells, original.panel.cells)
    }

    func testOnlyTheFirstCaseVariantReplacesTheShippedPad() {
        let pads = ["T3", "t3"].map { AppPad(name: $0, apps: ["Editor"], panel: dev) }
        for order in [pads, Array(pads.reversed())] {
            let sorted = order.map(\.name).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            check(FrontApp(name: "editor"), userPads: order, names: ["Controls", sorted[1], "Dev"], opening: 1)
        }
    }

    func testAllExactDuplicatesOfTheOverrideLeaveTheCustomList() {
        let first = AppPad(name: "T3", apps: ["Other"], panel: dev)
        let duplicate = AppPad(name: "T3", apps: ["Editor"], panel: dev)
        check(FrontApp(name: "Editor"), userPads: [first, duplicate], names: ["Controls", "Dev"], opening: 0)
        check(FrontApp(name: "Other"), userPads: [first, duplicate], names: ["Controls", "T3", "Dev"], opening: 1)
    }

    func testCustomPadOrderUsesLocalizedFileNames() {
        for names in [["Z", "Å", "Ä"], ["Pad10", "Pad2"]] {
            let pads = names.map { AppPad(name: $0, apps: ["Editor"], panel: dev) }
            let first = names.sorted { $0.localizedStandardCompare($1) == .orderedAscending }[0]
            check(FrontApp(name: "Editor"), userPads: pads, names: ["Controls", first, "Dev"], opening: 1)
        }
    }

    func testPageMatchingUsesCurrentSitesAndStripsOnlyOneWWW() {
        let front = FrontApp(bundleID: "TEST.Browser", page: " \nHTTPS://WWW.WWW.Example.test/Path?q=1 ")
        var pad = AppPad.parse(name: "Local", text: "@site-in test.browser example.test/path\nGo | - | keys g")
        pad.sites = ["https://www.", "example.test/path"]
        XCTAssertFalse(pad.matchesPage(front))
        check(front, userPads: [pad], names: ["Controls", "Dev"], opening: 0)

        pad.sites[1] = " HTTP://www.www.example.test/PATH "
        XCTAssertTrue(pad.matchesPage(front))
        let deck = DeckScreens.compose(front: front, devPad: dev, userPads: [pad])
        XCTAssertEqual(deck.screens.map(\.forPage), [false, true, false])
    }

    func testFirstUserPadByFileNameWins() {
        let b = AppPad.parse(name: "b", text: "@app Safari\nB | - | keys esc")
        let a = AppPad.parse(name: "A", text: "@app safari\nA | - | keys esc")
        check(FrontApp(name: "Safari"), userPads: [b, a], names: ["Controls", "A", "Dev"], opening: 1)
    }

    func testOpeningThePadsFolderNeverHidesYourOwnPad() {
        let safari = FrontApp(bundleID: "com.apple.Safari", name: "Safari", page: "https://example.com/")
        let mine = AppPad.parse(name: "My Browser", text: "@app Safari\nMine | - | keys esc")
        check(safari, userPads: [mine], names: ["Controls", "My Browser", "Dev"], opening: 1)
        let written = AppPad.parse(name: BrowserPad.name, text: BrowserPad.defaultText + "\n")
        check(safari, userPads: [mine, written], names: ["Controls", "My Browser", "Dev"], opening: 1)
        check(FrontApp(bundleID: "org.mozilla.firefox", name: "Firefox"), userPads: [mine, written],
              names: ["Controls", "Browser", "Dev"], opening: 1)
    }

    func testFileNamedLikeAShippedPadStillReplacesIt() {
        let edited = AppPad.parse(name: "browser", text: "@app com.apple.Safari\nOnly | - | keys esc")
        let screens = DeckScreens.compose(front: FrontApp(bundleID: "com.apple.Safari", name: "Safari"),
                                          devPad: dev, userPads: [edited]).screens
        XCTAssertEqual(screens[1].panel.cells.map(\.label), ["Only"])
        check(FrontApp(bundleID: "org.mozilla.firefox", name: "Firefox"), userPads: [edited],
              names: ["Controls", "Dev"], opening: 0)
    }
}
