import Foundation

/// The status file: what every agent is doing. `jig status --json` writes this shape.
public struct StatusFile: Decodable, Equatable {
    public var updatedAt: Date
    public var items: [Item]
    public var agents: [Agent]
    /// The fleet runs on the Mac that wrote the file (`jig fleet json`). Nil: an older Jig.
    public var fleets: [Fleet]?
    /// The issues of each repo on the queue band, by its name there: "owner/name", or "owner/name#label".
    /// They are the numbers of `jig counts`. Nil: an older Jig.
    public var counts: [String: Counts]?
    /// What Jig decided in the last 7 days without asking. Nil: an older Jig, which takes no answers.
    public var decided: [Decided]?
    /// False: the status has sessions only, with no list of issues behind it. The screen then leaves the
    /// issue counts off. Nil reads as true.
    public var queue: Bool?
    /// The repos Jig can open a new session in, on the Mac that wrote the file: "owner/name". A click on a
    /// to-do count then starts work there (`jig start --next`). Nil: an older Jig, or no Jig.
    public var startable: [String]?
    /// Claude's plan limits, the newest reading on the Mac that wrote the file. Nil: no reading, or an older Jig.
    public var limits: PlanLimits?

    /// The status comes from a Jig that takes answers (0.47.0 or newer): the inbox can show.
    public var hasInbox: Bool { decided != nil }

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
        /// The issue's link.
        public var url: String?
        /// The question that is up on a waiting issue. Nil: none is written there, or an older Jig.
        public var ask: Ask?
        /// Why a session waits, in a few words: "needs your permission". It shows beside the project.
        public var reason: String?

        public init(id: String, title: String, kind: Kind, state: State, agent: String? = nil, issue: String? = nil,
                    startedAt: Date? = nil, waitingSince: Date? = nil, completedAt: Date? = nil, url: String? = nil, ask: Ask? = nil,
                    reason: String? = nil) {
            self.id = id
            self.title = title
            self.kind = kind
            self.state = state
            self.agent = agent
            self.issue = issue
            self.startedAt = startedAt
            self.waitingSince = waitingSince
            self.completedAt = completedAt
            self.url = url
            self.ask = ask
            self.reason = reason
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

    /// One repo's issues. A number that is missing, or is no number, reads as 0.
    public struct Counts: Decodable, Equatable {
        /// An agent can take it.
        public var ready: Int
        /// It waits on the owner.
        public var you: Int
        /// It says something is wrong now.
        public var alerts: Int

        public init(ready: Int = 0, you: Int = 0, alerts: Int = 0) {
            self.ready = ready
            self.you = you
            self.alerts = alerts
        }

        private enum Key: CodingKey { case ready, you, alerts }
        public init(from decoder: Decoder) throws {
            let box = try? decoder.container(keyedBy: Key.self)
            func number(_ key: Key) -> Int { max(0, (try? box?.decode(Int.self, forKey: key)) ?? 0) }
            self.init(ready: number(.ready), you: number(.you), alerts: number(.alerts))
        }
    }

    /// One fleet run: workers in the background, each a loop that takes the top issue and works it.
    public struct Fleet: Decodable, Equatable {
        public var run: String
        /// The repo's folder name.
        public var repo: String?
        /// The computer it runs on.
        public var host: String?
        public var workers: [FleetWorker]
        /// How many workers it has, how many are on an issue, and how many live ones have none.
        /// Nil: not written. The workers then say it.
        public var width: Int?
        public var working: Int?
        public var emptySlots: Int?
        /// It takes no new issue: each worker ends the one it has. Nil reads as false.
        public var stopping: Bool?

        public init(run: String, repo: String? = nil, host: String? = nil, workers: [FleetWorker], width: Int? = nil,
                    working: Int? = nil, emptySlots: Int? = nil, stopping: Bool? = nil) {
            self.run = run
            self.repo = repo
            self.host = host
            self.workers = workers
            self.width = width
            self.working = working
            self.emptySlots = emptySlots
            self.stopping = stopping
        }
    }

    public struct FleetWorker: Decodable, Equatable {
        public var slot: Int
        /// picking, working, waiting or stopped.
        public var state: String
        /// The issue's number in the run's repo. Nil: no issue.
        public var issue: Int?
        /// When the worker took its issue, or when it last had one.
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

    public init(updatedAt: Date, items: [Item], agents: [Agent], fleets: [Fleet]? = nil, counts: [String: Counts]? = nil,
                decided: [Decided]? = nil, queue: Bool? = nil, startable: [String]? = nil, limits: PlanLimits? = nil) {
        self.updatedAt = updatedAt
        self.items = items
        self.agents = agents
        self.fleets = fleets
        self.counts = counts
        self.decided = decided
        self.queue = queue
        self.startable = startable
        self.limits = limits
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
        copy.limits = limits?.moved(by: by)
        copy.decided = decided?.map { pick in
            var p = pick
            p.at = pick.at?.addingTimeInterval(by)
            return p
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
