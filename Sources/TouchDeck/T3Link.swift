import AppKit
import TouchDeckCore

/// One read of T3 Code's threads from its local server.
///
/// The server's address is in ~/.t3/userdata/server-runtime.json (the port changes between
/// launches, so it's read every time). The thread list needs a bearer token, which the
/// `t3` command mints with read-only scope; it is kept in memory only and never logged.
enum T3Fetch {
    struct Result {
        var environmentID: String
        var threads: [T3Thread]
        /// The token that worked, for the next read.
        var token: String
    }

    enum Failure: Error, CustomStringConvertible {
        case noServer(String)
        case badReply(String)
        case mint(String)
        case unauthorized

        var description: String {
            switch self {
            case let .noServer(why): return "T3 Code's server isn't reachable: \(why)"
            case let .badReply(why): return "unexpected reply from T3 Code: \(why)"
            case let .mint(why): return "couldn't get a T3 token: \(why)"
            case .unauthorized: return "T3 Code refused the token"
            }
        }
    }

    static let runtimeFile = NSHomeDirectory() + "/.t3/userdata/server-runtime.json"
    static let cli = NSHomeDirectory() + "/.t3/bin/t3"

    /// Reads the threads, minting a token that lasts `ttl` when `token` is nil or refused
    /// (once). Blocks, so call it off the main thread.
    static func load(token: String?, ttl: String = "7d") throws -> Result {
        let origin = try serverOrigin()
        let environmentID = try self.environmentID(origin)
        var token = try token ?? mintToken(ttl: ttl)
        var (status, body) = try get(origin.appendingPathComponent("api/orchestration/shell"), token: token)
        if status == 401 {
            token = try mintToken(ttl: ttl)
            (status, body) = try get(origin.appendingPathComponent("api/orchestration/shell"), token: token)
        }
        if status == 401 { throw Failure.unauthorized }
        guard status == 200 else { throw Failure.badReply("thread list answered HTTP \(status)") }
        guard let threads = T3Threads.decode(body, now: Date()) else { throw Failure.badReply("no thread list") }
        return Result(environmentID: environmentID, threads: threads, token: token)
    }

    private static func serverOrigin() throws -> URL {
        guard let data = FileManager.default.contents(atPath: runtimeFile) else {
            throw Failure.noServer("no \(runtimeFile)")
        }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let origin = json["origin"] as? String, let url = URL(string: origin) else {
            throw Failure.badReply("server-runtime.json has no origin")
        }
        return url
    }

    private static func environmentID(_ origin: URL) throws -> String {
        let (status, body) = try get(origin.appendingPathComponent(".well-known/t3/environment"), token: nil)
        guard status == 200,
              let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
              let id = json["environmentId"] as? String, !id.isEmpty else {
            throw Failure.badReply("no environment id (HTTP \(status))")
        }
        return id
    }

    private static let session = URLSession(configuration: .ephemeral)

    /// One request, given 5 s.
    private static func get(_ url: URL, token: String?) throws -> (Int, Data) {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 5)
        if let token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "authorization")
            request.setValue("2", forHTTPHeaderField: "x-t3-orchestration-protocol")
        }
        var reply: (Data?, URLResponse?, Error?)
        let done = DispatchSemaphore(value: 0)
        let task = session.dataTask(with: request) { data, response, error in
            reply = (data, response, error)
            done.signal()
        }
        task.resume()
        if done.wait(timeout: .now() + 5) == .timedOut {
            task.cancel()
            throw Failure.noServer("no answer in 5 s")
        }
        if let error = reply.2 { throw Failure.noServer(error.localizedDescription) }
        return ((reply.1 as? HTTPURLResponse)?.statusCode ?? 0, reply.0 ?? Data())
    }

    /// Runs `t3 auth session issue` for a read-only token. Gives up after 10 s.
    private static func mintToken(ttl: String) throws -> String {
        guard FileManager.default.isExecutableFile(atPath: cli) else { throw Failure.mint("no \(cli)") }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: cli)
        p.arguments = ["auth", "session", "issue", "--scope", "orchestration:read", "--ttl", ttl,
                       "--label", "TouchDeck", "--token-only"]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        p.standardInput = FileHandle.nullDevice
        let exited = DispatchSemaphore(value: 0)
        p.terminationHandler = { _ in exited.signal() }
        do { try p.run() } catch { throw Failure.mint(error.localizedDescription) }
        // Read while it runs, so a full pipe can't stall it.
        var data = Data()
        let reader = DispatchQueue(label: "t3.mint")
        let read = DispatchSemaphore(value: 0)
        reader.async {
            data = out.fileHandleForReading.readDataToEndOfFile()
            read.signal()
        }
        if exited.wait(timeout: .now() + 10) == .timedOut {
            p.terminate()
            throw Failure.mint("t3 took longer than 10 s")
        }
        _ = read.wait(timeout: .now() + 1)
        guard p.terminationStatus == 0 else { throw Failure.mint("t3 exited \(p.terminationStatus)") }
        let token = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty, !token.contains(where: \.isWhitespace) else { throw Failure.mint("t3 printed no token") }
        return token
    }
}

/// Keeps T3 Code's threads for the T3 pad's tiles, refreshed when the deck opens and
/// whenever T3 Code comes to the front.
final class T3Link {
    static let bundleID = "com.t3tools.t3code"

    /// The thread each tile shows. Sized by `beginOpen`.
    private(set) var slots: [T3Thread?] = []
    private(set) var environmentID: String?
    /// The last refresh failed; the tiles show what the one before found.
    private(set) var failed = false
    /// Called on the main thread when the slots, the environment or `failed` change.
    var onChange: () -> Void = {}

    private var ranked: [T3Thread] = []
    private var token: String?
    private var refreshing = false

    func start() {
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(appActivated(_:)),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)
        if !NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID).isEmpty { refresh() }
    }

    /// The deck is opening on screens with `count` tiles: threads that are no longer among
    /// the best give up their tiles, then a refresh starts.
    func beginOpen(slotCount count: Int) {
        if slots.count != count {
            slots = Array((slots + Array(repeating: nil, count: count)).prefix(count))
        }
        slots = T3Threads.arrange(slots: slots, ranked: ranked, mayEvict: true)
        refresh()
    }

    /// Reads the threads in the background. A result fills empty tiles and updates the
    /// others in place; it never moves a thread, since the deck may be showing.
    func refresh() {
        guard !refreshing else { return }
        refreshing = true
        let token = self.token
        DispatchQueue.global(qos: .utility).async {
            let result = Swift.Result { try T3Fetch.load(token: token) }
            DispatchQueue.main.async { self.apply(result) }
        }
    }

    @objc private func appActivated(_ note: Notification) {
        let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        if app?.bundleIdentifier == Self.bundleID { refresh() }
    }

    private func apply(_ result: Swift.Result<T3Fetch.Result, Error>) {
        refreshing = false
        let before = (slots, environmentID, failed)
        switch result {
        case let .success(fetched):
            token = fetched.token
            environmentID = fetched.environmentID
            ranked = T3Threads.ranked(fetched.threads)
            slots = T3Threads.arrange(slots: slots, ranked: ranked, mayEvict: false)
            failed = false
            Log.app.notice("T3: \(T3Threads.summary(threads: self.ranked.count, slots: self.slots), privacy: .public)")
        case let .failure(error):
            if case T3Fetch.Failure.unauthorized = error { token = nil }
            failed = true
            Log.app.error("T3 threads: \(String(describing: error), privacy: .public)")
        }
        if before.0 != slots || before.1 != environmentID || before.2 != failed { onChange() }
    }
}
