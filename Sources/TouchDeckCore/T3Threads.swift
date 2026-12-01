import Foundation

/// What a T3 Code thread wants from you, best first: the tiles rank by it.
public enum ThreadState: Int, CaseIterable, Equatable {
    /// The agent is waiting on an answer or an approval.
    case needsYou
    case running
    case failed
    /// A run finished since you last looked at the thread.
    case unread
    case idle
}

/// What a thread tile on the T3 pad holds; ordinary cells have none.
public enum ThreadTile: Equatable {
    /// No thread to show: the tile is a blank placeholder that does nothing.
    case empty
    case thread(ThreadState)
}

/// A top-level T3 Code thread, as a tile shows it.
public struct T3Thread: Equatable {
    public var id: String
    public var title: String
    public var state: ThreadState
    /// The thread's latest activity; newer threads rank first within a state.
    public var recency: Date

    public init(id: String, title: String, state: ThreadState, recency: Date) {
        self.id = id; self.title = title; self.state = state; self.recency = recency
    }
}

/// T3 Code's threads on the T3 pad: reading the server's thread list, choosing which
/// threads get a tile, and the panel that shows them.
public enum T3Threads {
    /// Run statuses that mean the agent is at work.
    static let runningStatuses: Set<String> = ["preparing", "queued", "starting", "running", "waiting"]

    /// The threads to show from the body of `GET /api/orchestration/shell`, or nil when it
    /// has no `threads` array. Leaves out deleted, archived, settled and snoozed threads,
    /// and child threads. A row that doesn't decode is skipped; the endpoint isn't a
    /// public API, so its shape may drift.
    public static func decode(_ data: Data, now: Date) -> [T3Thread]? {
        guard let shell = try? JSONDecoder().decode(Shell.self, from: data) else { return nil }
        let dates = ISODates()
        return shell.threads.compactMap { $0.value?.thread(now: now, dates: dates) }
    }

    /// Best state first, then newest first; ties by id so the order is stable.
    public static func ranked(_ threads: [T3Thread]) -> [T3Thread] {
        threads.sorted {
            if $0.state != $1.state { return $0.state.rawValue < $1.state.rawValue }
            if $0.recency != $1.recency { return $0.recency > $1.recency }
            return $0.id < $1.id
        }
    }

    /// Which thread each tile shows. A thread keeps its tile and takes its fresh state and
    /// title, so a tile never changes thread under a finger and keeps its place across
    /// opens. With `mayEvict` (the deck is opening), a thread that has dropped out of the
    /// top `slots.count` gives up its tile; without it (a refresh while the deck is up),
    /// nothing leaves and a thread missing from `ranked` stays as it was. Empty tiles then
    /// fill, first tile first, with the best-ranked threads that have none.
    public static func arrange(slots: [T3Thread?], ranked: [T3Thread], mayEvict: Bool) -> [T3Thread?] {
        let byID = Dictionary(ranked.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let top = Set(ranked.prefix(slots.count).map(\.id))
        var result = slots.map { slot -> T3Thread? in
            guard let slot, !mayEvict || top.contains(slot.id) else { return nil }
            return byID[slot.id] ?? slot
        }
        var placed = Set(result.compactMap { $0?.id })
        var candidates = ranked.filter { placed.insert($0.id).inserted }.makeIterator()
        for i in result.indices where result[i] == nil {
            guard let next = candidates.next() else { break }
            result[i] = next
        }
        return result
    }

    /// The link that opens `threadID` in the T3 Code app.
    public static func link(environmentID: String, threadID: String) -> String {
        let safe = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        func encode(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: safe) ?? s }
        return "t3code://threads/\(encode(environmentID))/\(encode(threadID))"
    }

    /// `base` (a pad whose first `slots.count` cells are thread tiles) with those tiles
    /// showing `slots`. Only the tiles' contents change, so the grid and every cell's place
    /// stay the same whatever the slots hold.
    public static func panel(base: Panel, slots: [T3Thread?], environmentID: String) -> ConfigPanel {
        var cells = base.cells
        for (i, slot) in slots.enumerated() where i < cells.count {
            cells[i].icon = nil
            cells[i].staysOpen = false
            if let slot {
                cells[i].label = slot.title
                cells[i].action = .url(link(environmentID: environmentID, threadID: slot.id))
                cells[i].threadTile = .thread(slot.state)
            } else {
                cells[i].label = ""
                cells[i].action = .sequence([])
                cells[i].threadTile = .empty
            }
        }
        return ConfigPanel(name: base.name, columns: base.columns, rows: base.rows, cells: cells)
    }

    /// "31 threads, 8 tiles (2 running, 1 unread)": counts only, never titles.
    public static func summary(threads: Int, slots: [T3Thread?]) -> String {
        let shown = slots.compactMap { $0 }
        let names: [ThreadState: String] = [.needsYou: "need you", .running: "running", .failed: "failed",
                                            .unread: "unread"]
        let parts = ThreadState.allCases.compactMap { state -> String? in
            let n = shown.filter { $0.state == state }.count
            guard n > 0, let name = names[state] else { return nil }
            return "\(n) \(name)"
        }
        let detail = parts.isEmpty ? "" : " (\(parts.joined(separator: ", ")))"
        return "\(threads) threads, \(shown.count) tiles\(detail)"
    }

    // MARK: Decoding

    private struct Shell: Decodable {
        var threads: [Lenient<Row>]
    }

    /// Decodes a row on its own, so one bad row doesn't sink the rest.
    private struct Lenient<T: Decodable>: Decodable {
        var value: T?
        init(from decoder: Decoder) { value = try? T(from: decoder) }
    }

    private struct Row: Decodable {
        var id: String
        var title: String?
        var status: String?
        var activityRunStatus: String?
        var pendingRuntimeRequest: Pending?
        var settledOverride: String?
        var archivedAt: String?
        var deletedAt: String?
        var snoozedUntil: String?
        var lastVisitedAt: String?
        var latestRunCompletedAt: String?
        var latestUserMessageAt: String?
        var updatedAt: String?
        var lineage: Lineage?

        struct Pending: Decodable { var kind: String? }
        struct Lineage: Decodable { var parentThreadId: String? }

        func thread(now: Date, dates: ISODates) -> T3Thread? {
            guard deletedAt == nil, archivedAt == nil, settledOverride != "settled",
                  lineage?.parentThreadId == nil else { return nil }
            if let until = dates.parse(snoozedUntil), until > now { return nil }
            let completed = dates.parse(latestRunCompletedAt)
            let run = activityRunStatus ?? status ?? ""
            let state: ThreadState
            if let kind = pendingRuntimeRequest?.kind, kind != "auth_refresh" {
                state = .needsYou
            } else if T3Threads.runningStatuses.contains(run) {
                state = .running
            } else if run == "failed" {
                state = .failed
            } else if let completed, dates.parse(lastVisitedAt).map({ $0 < completed }) ?? true {
                state = .unread
            } else {
                state = .idle
            }
            let recency = [dates.parse(updatedAt), completed, dates.parse(latestUserMessageAt)]
                .compactMap { $0 }.max() ?? .distantPast
            let name = title.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
            return T3Thread(id: id, title: name.isEmpty ? "Untitled" : name, state: state, recency: recency)
        }
    }

    /// ISO 8601 times, with or without fractional seconds.
    private struct ISODates {
        let fractional: ISO8601DateFormatter = {
            let f = ISO8601DateFormatter()
            f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            return f
        }()
        let whole = ISO8601DateFormatter()

        func parse(_ s: String?) -> Date? {
            guard let s else { return nil }
            return fractional.date(from: s) ?? whole.date(from: s)
        }
    }
}
