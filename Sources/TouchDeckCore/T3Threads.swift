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
        guard !slots.isEmpty else { return [] }

        var needed = Set(slots.compactMap { $0?.id })
        var fresh: [String: T3Thread] = [:]
        if !needed.isEmpty {
            for thread in ranked.prefix(mayEvict ? slots.count : ranked.count) {
                if needed.remove(thread.id) != nil { fresh[thread.id] = thread }
                if needed.isEmpty { break }
            }
        }
        var result = slots.map { slot -> T3Thread? in
            guard let slot else { return nil }
            return fresh[slot.id] ?? (mayEvict ? nil : slot)
        }
        guard result.contains(nil) else { return result }

        var placed = Set(result.compactMap { $0?.id })
        var candidates = ranked.makeIterator()
        for i in result.indices where result[i] == nil {
            while let next = candidates.next() {
                if placed.insert(next.id).inserted {
                    result[i] = next
                    break
                }
            }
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

    /// Each response owns its fallback formatters. Most responses need neither.
    private final class ISODates {
        private lazy var fractional: ISO8601DateFormatter = {
            let f = ISO8601DateFormatter()
            f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            return f
        }()
        private lazy var whole = ISO8601DateFormatter()

        func parse(_ s: String?) -> Date? {
            guard var s else { return nil }
            if let date = s.withUTF8(Self.internetDate) { return date }
            return fractional.date(from: s) ?? whole.date(from: s)
        }

        /// YYYY-MM-DDTHH:MM:SS[.fraction](Z|±HH:MM). Leave normalization and
        /// uncommon forms to Foundation so they retain the same meaning.
        private static func internetDate(_ bytes: UnsafeBufferPointer<UInt8>) -> Date? {
            func pair(_ i: Int) -> Int? {
                let a = bytes[i] &- UInt8(ascii: "0"), b = bytes[i + 1] &- UInt8(ascii: "0")
                guard a < 10, b < 10 else { return nil }
                return Int(a) * 10 + Int(b)
            }
            guard (20...35).contains(bytes.count),
                  bytes[4] == UInt8(ascii: "-"), bytes[7] == UInt8(ascii: "-"), bytes[10] == UInt8(ascii: "T"),
                  bytes[13] == UInt8(ascii: ":"), bytes[16] == UInt8(ascii: ":"),
                  let century = pair(0), let suffix = pair(2),
                  let month = pair(5), (1...12).contains(month), let day = pair(8),
                  let hour = pair(11), hour < 24, let minute = pair(14), minute < 60,
                  let second = pair(17), second < 60 else { return nil }
            let year = century * 100 + suffix
            guard year > 1582 else { return nil } // Gregorian calendar cutover
            let lastDay: Int
            switch month {
            case 2:
                let leap = year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
                lastDay = leap ? 29 : 28
            case 4, 6, 9, 11: lastDay = 30
            default: lastDay = 31
            }
            guard (1...lastDay).contains(day) else { return nil }

            var offset = 0
            let zone: Int
            if bytes.last == UInt8(ascii: "Z") {
                zone = bytes.count - 1
            } else {
                zone = bytes.count - 6
                guard zone >= 19, bytes[zone] == UInt8(ascii: "+") || bytes[zone] == UInt8(ascii: "-"),
                      bytes[zone + 3] == UInt8(ascii: ":"),
                      let h = pair(zone + 1), h < 24, let m = pair(zone + 4), m < 60 else { return nil }
                offset = (h * 60 + m) * 60 * (bytes[zone] == UInt8(ascii: "+") ? 1 : -1)
            }

            var millis = 0
            if zone != 19 {
                // Foundation truncates to milliseconds. Longer than nine digits
                // can overflow its fraction parser, so let it handle those.
                guard bytes[19] == UInt8(ascii: "."), (21...29).contains(zone) else { return nil }
                var place = 100
                for i in 20..<zone {
                    let digit = bytes[i] &- UInt8(ascii: "0")
                    guard digit < 10 else { return nil }
                    millis += Int(digit) * place
                    place /= 10
                }
            }

            // Hinnant's days_from_civil, with March as the first month.
            let y = year - (month <= 2 ? 1 : 0)
            let m = month + (month <= 2 ? 9 : -3)
            let dayOfYear = (153 * m + 2) / 5 + day - 1
            let days = 365 * y + y / 4 - y / 100 + y / 400 + dayOfYear - 719468
            let seconds = days * 86400 + hour * 3600 + minute * 60 + second - offset
            return Date(timeIntervalSince1970: Double(seconds * 1000 + millis) / 1000)
        }
    }
}
