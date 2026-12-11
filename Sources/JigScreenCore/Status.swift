import Foundation

/// The status file: what every agent is doing. `jig status --json` writes this shape.
public struct StatusFile: Decodable, Equatable {
    public var updatedAt: Date
    public var items: [Item]
    public var agents: [Agent]
    /// The Decision Desk's link, from `jig config desk_url`. Nil: no desk is set.
    public var deskUrl: String?
    /// The fleet runs on the Mac that wrote the file (`jig fleet json`). Nil: an older Jig.
    public var fleets: [Fleet]?

    /// The desk's link, when it is a web address the app may open: https only.
    public var desk: URL? {
        guard let text = deskUrl, let url = URL(string: text), url.scheme == "https", url.host != nil else { return nil }
        return url
    }

    public struct Item: Decodable, Equatable, Identifiable {
        public var id: String
        public var title: String
        public var kind: Kind
        public var state: State
        public var agent: String?
        /// The issue a session's own item works on: "owner/name#42". Nil: none, or the item is an issue.
        public var issue: String?
        public var startedAt: Date?
        public var waitingSince: Date?
        public var completedAt: Date?
        /// A waiting issue has a card on the Decision Desk: true or false. Nil: no Desk, an older Jig, or no waiting issue.
        public var onDesk: Bool?

        public init(id: String, title: String, kind: Kind, state: State, agent: String? = nil, issue: String? = nil,
                    startedAt: Date? = nil, waitingSince: Date? = nil, completedAt: Date? = nil, onDesk: Bool? = nil) {
            self.id = id
            self.title = title
            self.kind = kind
            self.state = state
            self.agent = agent
            self.issue = issue
            self.startedAt = startedAt
            self.waitingSince = waitingSince
            self.completedAt = completedAt
            self.onDesk = onDesk
        }
    }

    public struct Agent: Decodable, Equatable {
        public var name: String
        public var currentItemId: String?
        public var lastHeartbeat: Date?
        /// The name of the tool the agent called last: "Bash", "Edit". Empty while it thinks. Nil: not known.
        public var activity: String?
        /// How many tools the agent has called so far. The screen reads the difference between two loads.
        public var toolCalls: Int?
        /// The session's turn ended and work it started still runs. Nil reads as false.
        public var background: Bool?
        /// The session is a fleet worker's. The screen shows it once, as that worker. Nil: it is not.
        public var fleet: FleetRef?

        public init(name: String, currentItemId: String? = nil, lastHeartbeat: Date? = nil,
                    activity: String? = nil, toolCalls: Int? = nil, background: Bool? = nil, fleet: FleetRef? = nil) {
            self.name = name
            self.currentItemId = currentItemId
            self.lastHeartbeat = lastHeartbeat
            self.activity = activity
            self.toolCalls = toolCalls
            self.background = background
            self.fleet = fleet
        }
    }

    /// Which fleet worker a session belongs to.
    public struct FleetRef: Decodable, Equatable {
        public var run: String
        public var slot: Int
        public init(run: String, slot: Int) { self.run = run; self.slot = slot }
    }

    /// One fleet run: workers in the background, each a loop that takes the top issue and works it.
    public struct Fleet: Decodable, Equatable {
        public var run: String
        /// The repo's folder name.
        public var repo: String?
        /// The computer it runs on.
        public var host: String?
        public var workers: [FleetWorker]

        public init(run: String, repo: String? = nil, host: String? = nil, workers: [FleetWorker]) {
            self.run = run
            self.repo = repo
            self.host = host
            self.workers = workers
        }
    }

    public struct FleetWorker: Decodable, Equatable {
        public var slot: Int
        /// picking, working, waiting or stopped.
        public var state: String
        /// The issue's number in the run's repo. Nil: no issue.
        public var issue: Int?
        /// When the worker took its issue, or last changed state.
        public var since: Date?
        /// The tool its session called last: "Bash". Empty while it thinks. Nil: no move yet, or an older Jig.
        public var lastMove: String?
        /// When it moved last. With no move yet, when it took the issue. Nil: not known.
        public var lastMoveAt: Date?
        /// A working worker with no move for 10 minutes. Nil: an older Jig.
        public var stuck: Bool?
        /// Its session's turn ended and the session still runs: it waits on work it left running
        /// (a deploy, a build). It calls no tool, and is never stuck. Nil: an older Jig.
        public var background: Bool?
        /// The worker's own log, and the log of its Claude session: paths on the Mac that wrote the file.
        public var log: String?
        public var claudeLog: String?

        public init(slot: Int, state: String, issue: Int? = nil, since: Date? = nil, lastMove: String? = nil,
                    lastMoveAt: Date? = nil, stuck: Bool? = nil, background: Bool? = nil, log: String? = nil,
                    claudeLog: String? = nil) {
            self.slot = slot
            self.state = state
            self.issue = issue
            self.since = since
            self.lastMove = lastMove
            self.lastMoveAt = lastMoveAt
            self.stuck = stuck
            self.background = background
            self.log = log
            self.claudeLog = claudeLog
        }
    }

    public init(updatedAt: Date, items: [Item], agents: [Agent], deskUrl: String? = nil, fleets: [Fleet]? = nil) {
        self.updatedAt = updatedAt
        self.items = items
        self.agents = agents
        self.deskUrl = deskUrl
        self.fleets = fleets
    }

    /// A word this app doesn't know reads as `.other`, so a newer writer never breaks the screen.
    public enum Kind: String, Decodable {
        case question, approval, task, other
        public init(from decoder: Decoder) throws {
            self = Kind(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .other
        }
    }

    public enum State: String, Decodable {
        case queued, working, waitingUser = "waiting_user", done, failed, other
        public init(from decoder: Decoder) throws {
            self = State(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .other
        }
    }

    public enum ReadError: Error, LocalizedError {
        case badDate(String)
        public var errorDescription: String? {
            switch self { case .badDate(let s): return "not a date: \(s)" }
        }
    }

    /// Reads the JSON. A time is ISO 8601, with or without fractions of a second.
    public static func decode(_ data: Data) throws -> StatusFile {
        let decoder = JSONDecoder()
        let plain = ISO8601DateFormatter()
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        decoder.dateDecodingStrategy = .custom { d in
            let text = try d.singleValueContainer().decode(String.self)
            if let date = plain.date(from: text) ?? fractional.date(from: text) { return date }
            throw ReadError.badDate(text)
        }
        return try decoder.decode(StatusFile.self, from: data)
    }

    /// The same file with every time moved, so `updatedAt` is `now`. The sample data uses it.
    public func moved(to now: Date) -> StatusFile {
        let by = now.timeIntervalSince(updatedAt)
        var copy = self
        copy.updatedAt = now
        copy.items = items.map { item in
            var i = item
            i.startedAt = item.startedAt?.addingTimeInterval(by)
            i.waitingSince = item.waitingSince?.addingTimeInterval(by)
            i.completedAt = item.completedAt?.addingTimeInterval(by)
            return i
        }
        copy.agents = agents.map { agent in
            var a = agent
            a.lastHeartbeat = agent.lastHeartbeat?.addingTimeInterval(by)
            return a
        }
        copy.fleets = fleets?.map { fleet in
            var f = fleet
            f.workers = fleet.workers.map { worker in
                var w = worker
                w.since = worker.since?.addingTimeInterval(by)
                w.lastMoveAt = worker.lastMoveAt?.addingTimeInterval(by)
                return w
            }
            return f
        }
        return copy
    }
}
