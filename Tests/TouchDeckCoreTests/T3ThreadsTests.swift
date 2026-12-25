import XCTest
@testable import TouchDeckCore

final class T3ThreadsDecodeTests: XCTestCase {
    let now = ISO8601DateFormatter().date(from: "2026-11-20T12:00:00Z")!

    /// One row per case. Rows the deck must leave out have ids starting with "x-".
    let fixture = """
        { "projects": [], "threads": [
          { "id": "needs", "title": "Approve the plan", "status": "idle", "settledOverride": "active",
            "pendingRuntimeRequest": { "kind": "user_input", "requestId": "r1" },
            "updatedAt": "2026-11-20T10:00:00.000Z" },
          { "id": "auth", "title": "Auth refresh only", "status": "running",
            "pendingRuntimeRequest": { "kind": "auth_refresh" }, "updatedAt": "2026-11-20T10:00:00.000Z" },
          { "id": "run", "title": "Running by activity", "status": "idle", "activityRunStatus": "running",
            "lineage": { "parentThreadId": null }, "updatedAt": "2026-11-20T09:00:00.000Z" },
          { "id": "wait", "title": "Waiting", "status": "waiting", "activityRunStatus": null,
            "updatedAt": "2026-11-20T08:00:00.000Z" },
          { "id": "fail", "title": "Failed", "status": "failed", "updatedAt": "2026-11-20T07:00:00.000Z" },
          { "id": "recovered", "title": "Failed, then a run completed", "status": "failed",
            "activityRunStatus": "completed", "latestRunCompletedAt": "2026-11-20T06:00:00.000Z",
            "lastVisitedAt": "2026-11-20T06:30:00.000Z" },
          { "id": "unread", "title": "Done since last visit", "status": "completed",
            "latestRunCompletedAt": "2026-11-20T10:00:00.000Z", "lastVisitedAt": "2026-11-20T09:00:00.000Z" },
          { "id": "never-visited", "title": "Done, never opened", "status": "completed",
            "latestRunCompletedAt": "2026-11-19T10:00:00.000Z", "lastVisitedAt": null },
          { "id": "seen", "title": "Done and seen", "status": "completed",
            "latestRunCompletedAt": "2026-11-20T10:00:00.000Z", "lastVisitedAt": "2026-11-20T11:00:00.000Z" },
          { "id": "odd", "title": "Unknown status", "status": "teleporting" },
          { "id": "untitled", "title": null, "status": "idle" },
          { "id": "snooze-over", "title": "Snoozed until earlier today", "status": "idle",
            "snoozedUntil": "2026-11-20T11:00:00.000Z" },
          { "id": "x-deleted", "title": "Deleted", "status": "running", "deletedAt": "2026-11-20T10:00:00.000Z" },
          { "id": "x-archived", "title": "Archived", "status": "idle", "archivedAt": "2026-11-20T10:00:00.000Z" },
          { "id": "x-settled", "title": "Settled", "status": "failed", "settledOverride": "settled" },
          { "id": "x-snoozed", "title": "Snoozed", "status": "idle", "snoozedUntil": "2026-11-21T09:00:00.000Z" },
          { "id": "x-child", "title": "Subagent", "status": "running", "lineage": { "parentThreadId": "run" } },
          { "id": 42, "title": "Number id", "status": "running" },
          { "id": "x-bad-title", "title": ["not", "a", "string"], "status": "running" },
          { "id": "x-bad-date", "title": "Bad date type", "status": "running", "updatedAt": 1700000000 },
          "not an object"
        ] }
        """

    private func decoded() -> [T3Thread] {
        T3Threads.decode(Data(fixture.utf8), now: now) ?? []
    }

    func testEachRowGetsItsState() {
        let states = Dictionary(uniqueKeysWithValues: decoded().map { ($0.id, $0.state) })
        XCTAssertEqual(states, [
            "needs": .needsYou, "auth": .running, "run": .running, "wait": .running, "fail": .failed,
            "recovered": .idle, "unread": .unread, "never-visited": .unread, "seen": .idle,
            "odd": .idle, "untitled": .idle, "snooze-over": .idle,
        ])
    }

    func testLeavesOutDeletedArchivedSettledSnoozedChildAndBadRows() {
        XCTAssertFalse(decoded().contains { $0.id.hasPrefix("x-") })
        XCTAssertEqual(decoded().count, 12, "bad rows are skipped and the rest survive")
    }

    func testRecencyIsTheLatestOfItsDates() {
        let json = """
            { "threads": [ { "id": "a", "title": "A", "status": "idle",
              "updatedAt": "2026-11-20T08:00:00.000Z", "latestRunCompletedAt": "2026-11-20T10:00:00.500Z",
              "latestUserMessageAt": "2026-11-20T09:00:00Z" },
              { "id": "b", "title": "B", "status": "idle" } ] }
            """
        let threads = T3Threads.decode(Data(json.utf8), now: now)!
        XCTAssertEqual(threads[0].recency, ISO8601DateFormatter().date(from: "2026-11-20T10:00:00Z")!.addingTimeInterval(0.5))
        XCTAssertEqual(threads[1].recency, .distantPast, "no dates at all")
        XCTAssertEqual(threads.map(\.title), ["A", "B"])
    }

    func testRecencyMatchesFoundation() throws {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let whole = ISO8601DateFormatter()
        var dates = [
            "1582-10-10T00:00:00Z", "1583-01-01T00:00:00.01+23:59", "9999-12-31T23:59:59.999-23:59",
            "1969-12-31T23:59:59.999999999Z", "1970-01-01T00:00:00.000000001Z",
            "2024-02-29T23:59:59Z", "2025-02-29T00:00:00Z", "1900-02-29T00:00:00Z",
            "2000-02-29T00:00:00.001+05:30", "1969-12-31T23:59:59.999-08:00",
            "2024-04-31T23:59:59Z", "2024-13-01T00:00:00Z", "2024-01-01T00:00:60Z",
            "2024-01-01T12:34:56+0530", "2024-01-01T12:34:56+25:00", "2024-01-01T12:34:56.Z",
            "2024-01-01T12:34:56.5-0330", "2024-01-01T12:34:56-00:45", "2024-01-01T12:34:56.123\0Z",
            "2024-01-01T12:34:56.9999999999Z", "2024-01-01T12:34:56.123456789123456789Z",
            "2024-01-01T12:34:56.123Zextra", "2024-01-01T12:34:56.éZ", "bad", "",
        ]
        var seed: UInt64 = 42
        func next(_ limit: Int) -> Int {
            seed = seed &* 6364136223846793005 &+ 1
            return Int(seed >> 32) % limit
        }
        for _ in 0..<512 {
            let civil = String(format: "%04d-%02d-%02dT%02d:%02d:%02d",
                               1600 + next(8400), 1 + next(12), 1 + next(31), next(24), next(60), next(60))
            let digits = (0..<next(10)).map { _ in String(next(10)) }.joined()
            let zone = ["Z", "+05:30", "-08:00", "+00:45", "-03:30"][next(5)]
            dates.append(civil + (digits.isEmpty ? "" : "." + digits) + zone)
        }
        let rows = dates.enumerated().map { ["id": String($0.offset), "updatedAt": $0.element] }
        let json = try JSONEncoder().encode(["threads": rows])
        let threads = try XCTUnwrap(T3Threads.decode(json, now: now))
        XCTAssertEqual(threads.count, dates.count)
        for (thread, date) in zip(threads, dates) {
            let expected = fractional.date(from: date) ?? whole.date(from: date) ?? .distantPast
            XCTAssertEqual(thread.recency, expected, date)
        }
    }

    func testSnoozeAndUnreadUseStrictMillisecondBoundaries() throws {
        let json = """
            { "threads": [
              { "id": "visible", "snoozedUntil": "2026-11-20T17:30:00.000999+05:30" },
              { "id": "hidden", "snoozedUntil": "2026-11-20T12:00:00.001Z" },
              { "id": "seen", "latestRunCompletedAt": "2026-11-20T08:30:00.0109-03:30",
                "lastVisitedAt": "2026-11-20T12:00:00.01Z" },
              { "id": "new", "latestRunCompletedAt": "2026-11-20T12:00:00.01Z",
                "lastVisitedAt": "2026-11-20T12:00:00.0099Z" }
            ] }
            """
        let threads = try XCTUnwrap(T3Threads.decode(Data(json.utf8), now: now))
        XCTAssertEqual(threads.map(\.id), ["visible", "seen", "new"])
        XCTAssertEqual(threads.map(\.state), [.idle, .idle, .unread])
        XCTAssertEqual(threads.first { $0.id == "seen" }?.recency, threads.first { $0.id == "new" }?.recency)
    }

    func testMissingTitleReadsUntitled() {
        XCTAssertEqual(decoded().first { $0.id == "untitled" }?.title, "Untitled")
    }

    func testTopLevelWithoutThreadsIsNoData() {
        for json in [#"{ "projects": [] }"#, #"[]"#, #"{ "threads": {} }"#, "not json", #"{ "threads": null }"#] {
            XCTAssertNil(T3Threads.decode(Data(json.utf8), now: now), json)
        }
        XCTAssertEqual(T3Threads.decode(Data(#"{ "threads": [] }"#.utf8), now: now), [])
    }
}

final class T3ThreadsRankingTests: XCTestCase {
    func thread(_ id: String, _ state: ThreadState, _ minutes: Double, title: String? = nil) -> T3Thread {
        T3Thread(id: id, title: title ?? id, state: state, recency: Date(timeIntervalSince1970: minutes * 60))
    }

    func testRanksByStateThenNewestThenID() {
        let threads = [
            thread("idle-new", .idle, 100), thread("run-old", .running, 1), thread("unread", .unread, 50),
            thread("run-new", .running, 9), thread("needs", .needsYou, 0), thread("fail", .failed, 5),
            thread("tie-b", .running, 9), thread("tie-a", .running, 9),
        ]
        let expected = ["needs", "run-new", "tie-a", "tie-b", "run-old", "fail", "unread", "idle-new"]
        XCTAssertEqual(T3Threads.ranked(threads).map(\.id), expected)
        XCTAssertEqual(T3Threads.ranked(threads.reversed()).map(\.id), expected, "input order doesn't matter")
        XCTAssertEqual(T3Threads.ranked(threads.shuffled()).map(\.id), expected)
    }

    func testCountsLine() {
        let slots: [T3Thread?] = [thread("a", .running, 0), thread("b", .running, 0), thread("c", .unread, 0), nil]
        XCTAssertEqual(T3Threads.summary(threads: 31, slots: slots), "31 threads, 3 tiles (2 running, 1 unread)")
        XCTAssertEqual(T3Threads.summary(threads: 0, slots: [nil]), "0 threads, 0 tiles")
    }
}

final class T3ThreadsArrangeTests: XCTestCase {
    func t(_ id: String, _ state: ThreadState = .idle, title: String? = nil) -> T3Thread {
        T3Thread(id: id, title: title ?? id, state: state, recency: .distantPast)
    }

    func ids(_ slots: [T3Thread?]) -> [String?] { slots.map { $0?.id } }

    func testDuplicateIDsUseFirstValueAndCountTowardsEvictionCutoff() {
        let first = t("a", .running)
        let ranked = [first, t("a", .failed), t("b"), t("c", .unread)]
        let slots = [t("c"), t("a"), nil]
        XCTAssertEqual(T3Threads.arrange(slots: [], ranked: ranked, mayEvict: false), [])
        XCTAssertEqual(T3Threads.arrange(slots: slots, ranked: ranked, mayEvict: true),
                       [t("b"), first, t("c", .unread)])
        XCTAssertEqual(T3Threads.arrange(slots: slots, ranked: ranked, mayEvict: false),
                       [t("c", .unread), first, t("b")])
        XCTAssertEqual(T3Threads.arrange(slots: [nil, nil], ranked: ranked, mayEvict: true), [first, t("b")])
    }

    func testEmptySlotsFillInRankOrderFirstSlotFirst() {
        let slots = T3Threads.arrange(slots: [nil, nil, nil], ranked: [t("a"), t("b"), t("c"), t("d")], mayEvict: true)
        XCTAssertEqual(ids(slots), ["a", "b", "c"])
    }

    func testFewerThreadsThanSlotsLeavesTheRestEmpty() {
        let slots = T3Threads.arrange(slots: [nil, nil, nil, nil], ranked: [t("a"), t("b")], mayEvict: true)
        XCTAssertEqual(ids(slots), ["a", "b", nil, nil])
    }

    func testAThreadKeepsItsSlotAcrossOpens() {
        let slots = T3Threads.arrange(slots: [nil, t("c"), nil], ranked: [t("a"), t("b"), t("c")], mayEvict: true)
        XCTAssertEqual(ids(slots), ["a", "c", "b"])
    }

    func testOpeningEvictsThreadsThatDroppedOutOfTheTop() {
        let before: [T3Thread?] = [t("old"), t("b")]
        let ranked = [t("a"), t("b"), t("old")]
        XCTAssertEqual(ids(T3Threads.arrange(slots: before, ranked: ranked, mayEvict: true)), ["a", "b"])
        XCTAssertEqual(ids(T3Threads.arrange(slots: before, ranked: [t("a"), t("b")], mayEvict: true)), ["a", "b"],
                       "a thread gone from the list leaves too")
    }

    func testARefreshWhileOpenEvictsNothingAndOnlyFillsEmptySlots() {
        let before: [T3Thread?] = [t("old", .running), nil, t("gone", .failed)]
        let slots = T3Threads.arrange(slots: before, ranked: [t("a"), t("b"), t("old", .unread)], mayEvict: false)
        XCTAssertEqual(ids(slots), ["old", "a", "gone"])
        XCTAssertEqual(slots[0]?.state, .unread, "takes its fresh state")
        XCTAssertEqual(slots[2]?.state, .failed, "missing from the list: stays as it was")
    }

    func testStateAndTitleUpdateInPlace() {
        let slots = T3Threads.arrange(slots: [t("x"), t("a", .running, title: "Old")],
                                      ranked: [t("a", .unread, title: "New"), t("x")], mayEvict: true)
        XCTAssertEqual(slots[1], t("a", .unread, title: "New"))
        XCTAssertEqual(ids(slots), ["x", "a"])
    }

    func testThreadsNeverMoveBetweenSlots() {
        var slots = [T3Thread?](repeating: nil, count: 4)
        let rounds: [([String], Bool)] = [
            (["a", "b", "c", "d", "e"], true), (["e", "d", "c", "b", "a"], false), (["e", "f", "a"], true),
            (["g", "h", "i", "j", "a"], false), (["j", "i", "h", "g"], true),
        ]
        for (order, evict) in rounds {
            let next = T3Threads.arrange(slots: slots, ranked: order.map { t($0) }, mayEvict: evict)
            XCTAssertEqual(next.count, 4)
            for (i, old) in slots.enumerated() {
                guard let old, let j = next.firstIndex(where: { $0?.id == old.id }) else { continue }
                XCTAssertEqual(j, i, "\(old.id) moved")
            }
            let shown = next.compactMap { $0?.id }
            XCTAssertEqual(Set(shown).count, shown.count, "a thread shows once")
            slots = next
        }
    }
}

final class T3TilePanelTests: XCTestCase {
    let pad = AppPad.parse(name: T3Pad.name, text: T3Pad.defaultText)
    let layout = DeckLayout.panelScreen(tabCount: 3)

    func rects(_ p: Panel) -> [Rect] { p.cells.map { layout.cellRect($0, in: p) } }

    func testTilesKeepTheGridWhateverTheyHold() {
        let thread = T3Thread(id: "abc-123", title: "Fix login redirect", state: .running, recency: .distantPast)
        let empty = T3Threads.panel(base: pad.panel, slots: Array(repeating: nil, count: 8), environmentID: "env-1")
        let full = T3Threads.panel(base: pad.panel, slots: Array(repeating: thread, count: 8), environmentID: "env-1")
        XCTAssertEqual(empty.cells.count, 16)
        XCTAssertEqual(full.cells.count, 16)
        XCTAssertEqual(rects(empty), rects(pad.panel))
        XCTAssertEqual(rects(full), rects(pad.panel))
        XCTAssertEqual(Array(full.cells[8...]), Array(empty.cells[8...]), "the buttons are untouched")
    }

    func testAFilledTileOpensItsThread() {
        let slots: [T3Thread?] = [nil, T3Thread(id: "abc-123", title: "Fix login redirect", state: .failed,
                                                recency: .distantPast)] + Array(repeating: nil, count: 6)
        let p = T3Threads.panel(base: pad.panel, slots: slots, environmentID: "env-1")
        XCTAssertEqual(p.cells[1].label, "Fix login redirect")
        XCTAssertEqual(p.cells[1].action, .url("t3code://threads/env-1/abc-123"))
        XCTAssertEqual(p.cells[1].threadTile, .thread(.failed))
        XCTAssertTrue(p.cells[1].action.closesDeck)
    }

    func testAnEmptyTileDoesNothingAndKeepsTheDeckOpen() {
        let p = T3Threads.panel(base: pad.panel, slots: Array(repeating: nil, count: 8), environmentID: "env-1")
        XCTAssertEqual(p.cells[0].threadTile, .empty)
        XCTAssertEqual(p.cells[0].label, "")
        XCTAssertEqual(p.cells[0].action, .sequence([]))
        XCTAssertFalse(p.cells[0].action.closesDeck)
        XCTAssertNil(p.cells[8].threadTile, "buttons are not tiles")
    }

    func testLinkEscapesOddIDs() {
        XCTAssertEqual(T3Threads.link(environmentID: "e", threadID: "a/b c"), "t3code://threads/e/a%2Fb%20c")
    }
}
